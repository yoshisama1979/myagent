#!/usr/bin/env python3
"""bin/blog-handoff.py — ブログ記事の反映を開発へ渡す一式を作る／反映後に答え合わせをする（2026-12-06 社長ご指示）。

運用（社長ご決定 2026-12-06）：**WordPress に触るのはすべて開発**（有人で確認して反映）。このサーバーは
  WP の認証情報を持たない＝下書きも作らない・公開記事の原文も読めない。読めるのは公開ページだけ。

なぜ要るか：
  これまで既存記事の改善版は WP に「別の下書き」として作っていた。その下書きをそのまま公開すると、元記事と
  別 URL で二重になる。中身を開発へ回す形に変えたとき、問題は **意図がどれだけ正確に伝わるか**。
  要約の文章では削れる。原文は読めないので「全文をそのまま貼り替え」もできない（公開ページの見えている文から
  作った本文を丸ごと貼ると、原文にしか無い埋め込み・部品の指定を消す）。そこで：
    1. 変更は **箇所ごとに「前→後・理由」** で渡す（開発は原文を開き、その箇所だけを直す）
    2. 改善後の本文の全文も添える（つながりの確認用。貼り替え用ではない）
    3. 「前」の文が、いまの公開ページに本当にあるかを **作る時点で機械で確かめる**（古い土台を渡さない）
    4. 「後」の文が、改善後の本文に本当にあるかを確かめる（一覧と全文の食い違いを渡さない）
    5. 反映後、公開ページを読み直し、箇所ごとに「後がある・前が消えた」を機械で確かめる（verify）

このツールは **ネットワークに出ない・WP に書かない・便も送らない**。
  読むもの＝公開ページを保存した HTML（curl の出力）・改善後の本文・変更の一覧（JSON）。
  書くもの＝`site/drafts/blog/<client>/handoff/<名前>/` の中だけ（git 外・Tailscale 経由で開発から読める）。
  便は、できた mail.txt を `bash bin/mailbox.sh local-send` に渡して送る（送るのは呼び出し側）。

使い方：
  pack-update --client ycom --b B-047 --post-id 2082 --link <公開URL> --page <公開ページの HTML>
              --body <改善後の本文> --changes <変更の一覧 JSON> [--new-title "新しい題"]
  pack-new    --client ycom --b T-003 --title "題" --body <本文> [--note "一言"]
  verify      --client ycom --b B-047 --post-id 2082 --page <いまの公開ページの HTML>

変更の一覧（JSON の配列）：1件＝{"where": 場所の説明, "before": 今の文, "after": 直した後の文, "why": 理由}
  before が空＝追加（where に「どこへ」を書く）／after が空＝削除。before と after は HTML でも文だけでもよい
  （比べるのは見えている文だけ）。

終了コード（verify）：0=全部反映／3=まだ1件も反映されていない／4=一部だけ・または食い違い／2=入力の誤り
"""
import argparse
import datetime
import hashlib
import html
import json
import os
import re
import sys
from html.parser import HTMLParser

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CLIENT_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,30}$")
TAG_RE = re.compile(r"^[BT]-\d{1,4}$")
ID_RE = re.compile(r"^[1-9]\d{0,9}$")
URL_RE = re.compile(r"^https://[^\s\"'<>]+$")
# 読者に見えてしまう作業用の印。これが残った文を渡すと、公開ページにそのまま出る。
PLACEHOLDER = "【要・"
MIN_SNIPPET = 8   # これより短い「前」「後」は、ページのどこにでも当たる＝箇所を特定できない


def die(msg, code=2):
    print("ERROR: " + msg, file=sys.stderr)
    sys.exit(code)


class _Text(HTMLParser):
    SKIP = {"script", "style", "noscript", "template"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.out = []
        self.depth = 0

    def handle_starttag(self, tag, attrs):
        if tag in self.SKIP:
            self.depth += 1

    def handle_endtag(self, tag):
        if tag in self.SKIP and self.depth:
            self.depth -= 1

    def handle_data(self, data):
        if not self.depth:
            self.out.append(data)


def visible(text):
    """見えている文だけを取り出し、空白をすべて落とす（WP は保存時に改行・空白を変えるため、空白では比べない）。"""
    p = _Text()
    p.feed(text)
    p.close()
    return re.sub(r"\s+", "", html.unescape("".join(p.out)).replace(" ", ""))


def keep(text):
    """渡すファイル用。改行コードと行末の空白、前後の空行だけを落とす（中身は1文字も変えない）。"""
    lines = [ln.rstrip() for ln in text.replace("\r\n", "\n").replace("\r", "\n").split("\n")]
    while lines and not lines[0]:
        lines.pop(0)
    while lines and not lines[-1]:
        lines.pop()
    return "\n".join(lines)


def sha(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def read(path, what):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except OSError as e:
        die(f"{what}を読めません: {path}（{e.strerror}）")
    except UnicodeDecodeError:
        die(f"{what}が UTF-8 ではありません: {path}")


def check_ids(client, tag):
    if not CLIENT_RE.match(client or ""):
        die("--client は英小文字・数字・ハイフンで指定してください")
    if not TAG_RE.match(tag or ""):
        die("--b は B-NNN か T-NNN の形で指定してください")


def read_body(path):
    body = read(path, "本文")
    if not visible(body):
        die("本文が空です")
    if PLACEHOLDER in body:
        die(f"本文に「{PLACEHOLDER}…】」の印が {body.count(PLACEHOLDER)} か所残っています＝"
            "そのまま反映すると公開ページに出ます。印を消してから渡してください")
    return body


def read_changes(path):
    try:
        raw = json.loads(read(path, "変更の一覧"))
    except ValueError as e:
        die(f"変更の一覧が JSON として読めません: {e}")
    if not isinstance(raw, list) or not raw:
        die("変更の一覧が空です（1件＝where・before・after・why の配列で書いてください）")
    out = []
    for n, c in enumerate(raw, 1):
        if not isinstance(c, dict):
            die(f"変更 {n} が {{…}} の形ではありません")
        g = {k: (c.get(k) or "").strip() if isinstance(c.get(k) or "", str) else None
             for k in ("where", "before", "after", "why")}
        if None in g.values():
            die(f"変更 {n}：where・before・after・why は文字列で書いてください")
        if not g["why"]:
            die(f"変更 {n}：理由（why）がありません＝確認する人が判断できません")
        if not g["where"]:
            die(f"変更 {n}：場所（where）がありません")
        if not g["before"] and not g["after"]:
            die(f"変更 {n}：before と after が両方とも空です")
        if PLACEHOLDER in g["after"]:
            die(f"変更 {n}：after に「{PLACEHOLDER}…】」の印が残っています")
        g["vb"], g["va"] = visible(g["before"]), visible(g["after"])
        for key, label in (("vb", "before"), ("va", "after")):
            if g[label] and len(g[key]) < MIN_SNIPPET:
                die(f"変更 {n}：{label} の見えている文が短すぎます（{len(g[key])}文字）＝"
                    f"ページのどこにでも当たり、箇所を特定できません。前後を含めて {MIN_SNIPPET}文字以上にしてください")
        out.append(g)
    return out


def gone_expected(c):
    """「前」が消えたことを確かめられるか＝前の文が後の文に含まれていない変更だけ（追記は前が残る）。"""
    return bool(c["vb"]) and c["vb"] not in c["va"]


def out_dir(out_root, client, name):
    return os.path.join(out_root, client, "handoff", name)


def write_atomic(path, text):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def next_rev(d):
    old = os.path.join(d, "handoff.json")
    if not os.path.exists(old):
        return 1
    try:
        with open(old, encoding="utf-8") as f:
            return int(json.load(f).get("rev", 0)) + 1
    except (ValueError, OSError):
        die(f"前の版の handoff.json を読めません: {old}（壊れたまま上書きしません）")


def finish(d, meta, body, mail, extra=None):
    os.makedirs(d, exist_ok=True)
    # 本文は .txt で置く＝ブラウザや取得側が HTML として描画・整形しない（1文字も変えずに渡すため）。
    write_atomic(os.path.join(d, "body.html.txt"), keep(body) + "\n")
    for name, text in (extra or {}).items():
        write_atomic(os.path.join(d, name), text)
    write_atomic(os.path.join(d, "mail.txt"), mail)
    write_atomic(os.path.join(d, "handoff.json"), json.dumps(meta, ensure_ascii=False, indent=1) + "\n")
    print(json.dumps({"ok": True, "dir": d, "rev": meta["rev"], "mail": os.path.join(d, "mail.txt"),
                      "subject": meta["subject"]}, ensure_ascii=False))


def changes_text(changes):
    blocks = []
    for i, c in enumerate(changes, 1):
        kind = "追加" if not c["before"] else ("削除" if not c["after"] else "置き換え")
        b = [f"━━ 変更 {i}／{len(changes)}（{kind}）━━", f"場所：{c['where']}", f"理由：{c['why']}"]
        if c["before"]:
            b += ["▼ 今（これを探す）", c["before"]]
        if c["after"]:
            b += ["▼ 直した後（これにする）" if c["before"] else "▼ 足すもの", c["after"]]
        else:
            b += ["▼ 直した後：（消す）"]
        blocks.append("\n".join(b))
    return "\n\n".join(blocks) + "\n"


def cmd_pack_update(a):
    check_ids(a.client, a.b)
    if not ID_RE.match(a.post_id or ""):
        die("--post-id は正の整数で指定してください")
    if not URL_RE.match(a.link or ""):
        die("--link は https:// で始まる公開URLを指定してください")
    page = visible(read(a.page, "公開ページ"))
    if not page:
        die("公開ページから文を読み取れません（取得に失敗した HTML ではありませんか）")
    body = read_body(a.body)
    vbody = visible(body)
    changes = read_changes(a.changes)
    for n, c in enumerate(changes, 1):
        if c["vb"] and c["vb"] not in page:
            die(f"変更 {n}：before の文が、いまの公開ページに見つかりません＝土台が古いか、写し間違いです"
                f"（{c['vb'][:40]}…）")
        if c["va"] and c["va"] not in vbody:
            die(f"変更 {n}：after の文が、改善後の本文に見つかりません＝一覧と全文が食い違っています"
                f"（{c['va'][:40]}…）")
        if gone_expected(c) and c["vb"] in vbody:
            die(f"変更 {n}：before の文が、改善後の本文に残っています＝直したはずの箇所が全文では直っていません"
                f"（{c['vb'][:40]}…）")
        c["page_hits"] = page.count(c["vb"]) if c["vb"] else 0
    new_title = (a.new_title or "").strip()
    if PLACEHOLDER in new_title:
        die("新しい題に作業用の印が残っています")

    d = out_dir(a.out_root, a.client, f"{a.post_id}-{a.b}")
    rev = next_rev(d)
    url = f"{a.base_url.rstrip('/')}/drafts/blog/{a.client}/handoff/{a.post_id}-{a.b}"
    ctext = changes_text(changes)
    meta = {
        "kind": "update", "client": a.client, "tag": a.b, "post_id": a.post_id, "link": a.link, "rev": rev,
        "made_at": datetime.datetime.now().strftime("%Y-%m-%d %H:%M"), "title_new": new_title,
        "subject": f"【記事の更新のお願い】{a.b}／記事 {a.post_id}（第{rev}版・変更 {len(changes)}か所）",
        "body_sha256": sha(keep(body) + "\n"), "changes_sha256": sha(ctext),
        "urls": {"changes": url + "/changes.txt", "body": url + "/body.html.txt"},
        "changes": [{k: c[k] for k in ("where", "before", "after", "why", "vb", "va", "page_hits")} for c in changes],
    }
    multi = [str(i) for i, c in enumerate(changes, 1) if c["page_hits"] > 1]
    warn = (f"\n  ⚠️ 変更 {'・'.join(multi)} の「今」の文は、公開ページに2か所以上あります。「場所」の説明で特定してください。"
            if multi else "")
    title = f"変える → 「{new_title}」" if new_title else "変えない"
    mail = f"""{meta['subject']}

開発の方へ。公開中の記事を、下の一覧のとおり直してください。**人が内容を確認してから**更新をお願いします。

■ 対象
  記事の番号：{a.post_id}
  公開URL　：{a.link}
  題　　　　：{title}

■ 渡すもの（Tailscale 経由で読めます）
  1. 変更の一覧（{len(changes)}か所・箇所ごとに 今→直した後・理由）：{meta['urls']['changes']}
       照合値 sha256：{meta['changes_sha256']}
  2. 改善後の本文の全文（つながりの確認用）：{meta['urls']['body']}
       照合値 sha256：{meta['body_sha256']}
  照合値はファイルそのままの sha256 です（取得したファイルに sha256sum をかけた値と一致します）。{warn}

■ 大事な点
  ・こちらは WordPress の原文を読めません。1 と 2 は**公開ページの見えている文**から作っています。
    → **2 を丸ごと貼り替えないでください**（原文にしか無い埋め込み・部品の指定が消えます）。
    → 原文を開き、**1 の箇所だけ**を直してください。1 に無い箇所は変えないでください。
  ・変えないもの＝URL（スラッグ）・公開日・カテゴリ・タグ・アイキャッチ。新しい記事・下書きは作らない。
  ・1 の「今」の文は、{meta['made_at']} 時点の公開ページにあることを機械で確かめています。

■ 手順
  1. 原文に、1 の「今」の文がそれぞれ有るかを見る。**見つからない箇所があれば、反映しないで差し戻してください**
     （その後に記事が直されています＝こちらの土台が古い）。
  2. 人が 1 を読んで、直してよいか確認する。
  3. 原文の該当箇所だけを直して更新する（公開のまま）。
  4. この便に返事をください：「反映しました（日付）」か「差し戻します（理由）」。一部だけ反映したときは、その番号を。

反映のあと、こちらで公開ページを読み直し、箇所ごとに「直した後の文がある・今の文が消えた」を確かめます。
"""
    finish(d, meta, body, mail, {"changes.txt": ctext})


def cmd_pack_new(a):
    check_ids(a.client, a.b)
    title = (a.title or "").strip()
    if not title:
        die("--title がありません")
    if PLACEHOLDER in title:
        die("題に作業用の印が残っています")
    body = read_body(a.body)
    d = out_dir(a.out_root, a.client, f"new-{a.b}")
    rev = next_rev(d)
    url = f"{a.base_url.rstrip('/')}/drafts/blog/{a.client}/handoff/new-{a.b}"
    meta = {
        "kind": "new", "client": a.client, "tag": a.b, "rev": rev, "title": title,
        "made_at": datetime.datetime.now().strftime("%Y-%m-%d %H:%M"),
        "subject": f"【新しい記事の下書きのお願い】{a.b}（第{rev}版）",
        "body_sha256": sha(keep(body) + "\n"), "urls": {"body": url + "/body.html.txt"},
    }
    note = f"\n■ 一言\n  {a.note.strip()}\n" if (a.note or "").strip() else ""
    again = ("\n  ⚠️ 第2版以降です。前の版で下書きを作っていれば、**新しく作らず、その下書きを更新**してください。"
             if rev > 1 else "")
    mail = f"""{meta['subject']}

開発の方へ。新しい記事を、WordPress に**下書き**として入れてください。公開はしないでください（公開は社長が判断します）。

■ 記事
  題　：{title}
  本文：{meta['urls']['body']}
        照合値 sha256：{meta['body_sha256']}（取得したファイルに sha256sum をかけた値と一致します）
  本文は全文をそのまま本文欄に入れてください（新しい記事なので、貼り付けて差し支えありません）。{again}
{note}
■ 手順
  1. 人が本文を読んで、下書きに入れてよいか確認する。
  2. 下書き（非公開）として保存する。**同じ題の下書き・記事がすでにあれば、作らずに知らせてください**（二重になります）。
  3. この便に返事をください：「下書きにしました（記事の番号・日付）」か「見送ります（理由）」。
"""
    finish(d, meta, body, mail)


def cmd_verify(a):
    check_ids(a.client, a.b)
    if not ID_RE.match(a.post_id or ""):
        die("--post-id は正の整数で指定してください")
    d = out_dir(a.out_root, a.client, f"{a.post_id}-{a.b}")
    try:
        with open(os.path.join(d, "handoff.json"), encoding="utf-8") as f:
            meta = json.load(f)
    except (OSError, ValueError):
        die(f"引き渡しの控えがありません: {d}")
    if meta.get("kind") != "update" or str(meta.get("post_id")) != a.post_id:
        die("控えが、この記事の更新の引き渡しではありません")
    page = visible(read(a.page, "公開ページ"))
    if not page:
        die("公開ページから文を読み取れません（取得に失敗した HTML ではありませんか）＝答え合わせしません")
    rows, done = [], 0
    for i, c in enumerate(meta["changes"], 1):
        after_ok = (c["va"] in page) if c["va"] else None
        gone = (c["vb"] not in page) if (c["vb"] and c["vb"] not in c["va"]) else None
        ok = (after_ok is not False) and (gone is not False)
        done += ok
        rows.append({"n": i, "where": c["where"], "reflected": ok,
                     "after_found": after_ok, "before_gone": gone})
    total = len(rows)
    untouched = all(r["after_found"] is not True and r["before_gone"] is not True for r in rows)
    if done == total:
        state, code, note = "reflected", 0, f"{total}か所すべて反映されています"
    elif untouched:
        state, code, note = "unchanged", 3, "まだ1か所も反映されていません"
    else:
        state, code, note = "partial", 4, f"{total}か所のうち {done}か所だけ反映されています"
    print(json.dumps({"tag": meta["tag"], "post_id": meta["post_id"], "rev": meta["rev"],
                      "state": state, "note": note, "changes": rows}, ensure_ascii=False, indent=1))
    sys.exit(code)


def main():
    p = argparse.ArgumentParser(description="ブログ記事の反映を開発へ渡す一式を作る／反映の答え合わせをする")
    sub = p.add_subparsers(dest="cmd", required=True)
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--client", required=True)
    common.add_argument("--b", required=True, help="B-NNN か T-NNN")
    common.add_argument("--out-root", default=os.path.join(ROOT, "site", "drafts", "blog"))
    common.add_argument("--base-url", default="http://100.123.104.87")
    s = sub.add_parser("pack-update", parents=[common])
    s.add_argument("--post-id", required=True)
    s.add_argument("--link", required=True)
    s.add_argument("--page", required=True, help="公開ページを保存した HTML")
    s.add_argument("--body", required=True, help="改善後の本文（全文）")
    s.add_argument("--changes", required=True, help="変更の一覧（JSON）")
    s.add_argument("--new-title", default="")
    s.set_defaults(fn=cmd_pack_update)
    s = sub.add_parser("pack-new", parents=[common])
    s.add_argument("--title", required=True)
    s.add_argument("--body", required=True)
    s.add_argument("--note", default="")
    s.set_defaults(fn=cmd_pack_new)
    s = sub.add_parser("verify", parents=[common])
    s.add_argument("--post-id", required=True)
    s.add_argument("--page", required=True, help="いまの公開ページを保存した HTML")
    s.set_defaults(fn=cmd_verify)
    a = p.parse_args()
    a.fn(a)


if __name__ == "__main__":
    main()
