#!/usr/bin/env python3
"""ブログ既存記事の改善（blog-improve）の「何を・何のために・どう変えたか」を1枚の一覧にする。

なぜ要るか（2026-11-28 社長ご指摘）
  「変更された後の記事を読んだだけでは、なかなか判断がしづらい」。
  改善ごとの差分ページ（変更前→変更後・狙い）は `site/drafts/blog/<client>/improve/` に
  毎週作られているが、**一覧が無く、ファイル名を知らないと辿り着けなかった**。
  記録（`data/blog-loop/<client>/improve-log.md`）には狙いと変更点が全部書いてあるのに、
  社長が読む場所に出ていなかった＝作ったが繋いでいない。

やること
  improve-log.md の表（1行＝1回の改善）と、差分ページを **B-NNN で突き合わせて** HTML にする。
  - 読むだけ。WordPress にも hana-tools にも触れない。ファイルも書かない（標準出力へ出す）。
  - 生成物をファイルに置かない＝`site/tools/blog-improve/index.php` が開かれるたびに呼ぶ。
    週1回しか増えないものに「生成し忘れ」を作らないため（手で更新する一覧は必ず古くなる）。
  - ★人が書いた文字は必ずエスケープする★（記録の本文を HTML として解釈させない）。
  - 記録が読めないときは「0件」と出さず、読めなかったと出す。

使い方:
  python3 bin/blog-improve-index.py <client>            # HTML を標準出力へ
  python3 bin/blog-improve-index.py <client> --json     # 中身だけ（テスト用）
  テスト用: --root <プロジェクトルートの代わり>

触ったら必ず流すこと：bash bin/test-blog-improve-index.sh
"""

import datetime
import html
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

STATES = (  # (印, 区分, 画面の言い方)。上から順に最初に当たったもの
    ("✅", "done", "本番に反映済み"),
    ("🧹", "done", "片づけ済み"),
    ("⏳", "wait", "事実の確認待ち"),
    ("✍", "review", "レビュー待ち"),
    ("🔁", "review", "レビュー待ち（更新あり）"),
)


def plain(md):
    """記録の Markdown を素の文字にする（強調・リンク・コードの飾りを外す）。"""
    s = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", md)
    s = s.replace("**", "").replace("`", "").replace("<u>", "").replace("</u>", "")
    return re.sub(r"\s+", " ", s).strip()


def b_numbers(text):
    """`B-101〜B-104`・`B-096＋B-097`・`B-086①` から B 番号の集合を作る。"""
    out = set()
    for a, b in re.findall(r"B-(\d+)\s*[〜~～]\s*B-(\d+)", text):
        lo, hi = int(a), int(b)
        if 0 <= hi - lo <= 50:
            out.update("B-%03d" % n for n in range(lo, hi + 1))
    out.update("B-%03d" % int(n) for n in re.findall(r"B-(\d+)", text))
    return out


def read_log(path):
    """improve-log.md の表を読む。[{date, bs, post_ids, draft, status_raw, state, label, summary}]"""
    rows = []
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            if not re.match(r"\|\s*20\d\d-\d\d-\d\d\s*\|", line):
                continue
            cells = [c.strip() for c in line.strip().strip("|").split(" | ", 5)]
            if len(cells) < 6:
                continue                      # 列の足りない行は落とす（表全体を無効にしない）
            status_raw = plain(cells[4])
            state, label = "review", "レビュー待ち"
            for mark, st, lb in STATES:
                if mark in cells[4]:
                    state, label = st, lb
                    break
            ids = re.findall(r"[?&]p=(\d+)", cells[2])
            if not ids:
                # ★欄の頭の番号の並びだけを読む★＝括弧書きの中の年（「2012年」）を記事番号にしない
                #   「B-101＝1548・20／B-102＝3442」の形もあるので、B 番号は先に取り除く
                lead = re.split(r"[（(]|http", re.sub(r"B-\d+", "", cells[2]))[0]
                ids = re.findall(r"(?<![\d-])(\d{2,5})(?![\d年-])", lead)
            name = re.search(r"（([^（）]{2,60}?)[・）]", cells[2])
            rows.append({"date": cells[0], "bs": sorted(b_numbers(cells[1])),
                         "post_ids": list(dict.fromkeys(ids)),
                         "article": plain(name.group(1)) if name else "",
                         "draft": plain(cells[3]), "status_raw": status_raw,
                         "state": state, "label": label, "summary": plain(cells[5])})
    return rows


def headline(title):
    """差分ページの題から「どの記事の何を」の部分だけ取り出す。
    `【改善版ドラフト】B-133 p=5718 安く作ってもらうために｜1文を外す…｜blog-improve` → `安く作ってもらうために`
    """
    t = re.sub(r"【[^】]*】", "", title)
    t = re.sub(r"[｜|—]\s*blog-improve.*$", "", t).strip()
    t = re.sub(r"B-\d+[①-⑳]?", "", t)
    t = re.sub(r"p=[\d／・/]+", "", t)
    t = re.sub(r"[（(]\s*[）)]", "", t)                       # 番号を抜いて空になった括弧
    t = re.sub(r"\s*[—-]\s*/?\s*blog-improve.*$", "", t)      # 古い書式の末尾
    t = re.sub(r"^[\s＋+〜~・/／]+", "", t).strip()
    return re.sub(r"\s*[—/／]\s*$", "", t.split("｜")[0]).strip() or title


def read_pages(dirpath):
    """差分ページ（*_body*.html は本文の控えなので除く）。[{file, title, bs, aim, mtime}]"""
    pages = []
    if not os.path.isdir(dirpath):
        return pages
    for fn in sorted(os.listdir(dirpath)):
        if not fn.endswith(".html") or "_body" in fn or fn == "index.html":
            continue
        p = os.path.join(dirpath, fn)
        try:
            with open(p, encoding="utf-8", errors="replace") as fh:
                s = fh.read(400000)
        except OSError:
            continue
        t = re.search(r"<title>(.*?)</title>", s, re.S)
        title = html.unescape(re.sub(r"\s+", " ", t.group(1))).strip() if t else fn
        a = re.search(r"狙い\s*</t[hd]>\s*<td[^>]*>(.*?)</td>", s, re.S)
        aim = re.sub(r"\s+", " ", html.unescape(re.sub(r"<.*?>", "", a.group(1)))).strip() if a else ""
        pages.append({"file": fn, "title": title, "bs": sorted(b_numbers(title)), "aim": aim,
                      "mtime": os.path.getmtime(p)})
    return pages


def build(client, root=ROOT):
    log_path = os.path.join(root, "data", "blog-loop", client, "improve-log.md")
    page_dir = os.path.join(root, "site", "drafts", "blog", client, "improve")
    if not os.path.isfile(log_path):
        return {"ok": False, "client": client,
                "error": "改善の記録（data/blog-loop/" + client + "/improve-log.md）が読めません"}
    rows = read_log(log_path)
    pages = read_pages(page_dir)
    used = set()
    for r in rows:
        hit = [p for p in pages if set(p["bs"]) & set(r["bs"])]
        if not hit and r["post_ids"]:
            # B 番号で結び付かないとき（作り直しの版など）は、ファイル名の先頭の記事番号で探す
            hit = [p for p in pages if r["post_ids"][0] in re.split(r"[-_]", p["file"])[:12]]
        hit.sort(key=lambda p: -p["mtime"])           # 作り直し（v2）があれば新しい方を先に
        used.update(p["file"] for p in hit)
        r["pages"] = [{"file": p["file"], "title": p["title"]} for p in hit]
        r["aim"] = next((p["aim"] for p in hit if p["aim"]), "")
        # ★見出しは差分ページの題を優先★＝記録の括弧書きは「どれも代表」のような注記のことがある
        if hit:
            r["article"] = headline(hit[0]["title"]) or r["article"]
    rows.sort(key=lambda r: r["date"], reverse=True)
    counts = {"all": len(rows)}
    for r in rows:
        counts[r["state"]] = counts.get(r["state"], 0) + 1
    return {"ok": True, "client": client, "rows": rows, "counts": counts,
            "orphans": [{"file": p["file"], "title": p["title"]} for p in pages if p["file"] not in used]}


E = html.escape
CSS = """
:root{--bg:#f6f7f9;--card:#fff;--line:#e3e6ea;--text:#1b1f24;--dim:#5c6670;--accent:#0b63ce;
--rv:#b45309;--rvbg:#fff4e0;--ok:#1a7f37;--okbg:#e6f6ea;--wt:#6b4fbb;--wtbg:#f1edfb}
@media (prefers-color-scheme:dark){:root{--bg:#0f1318;--card:#171c23;--line:#2a313a;--text:#e6edf3;--dim:#9aa6b2;
--accent:#6cb0ff;--rv:#f2b25c;--rvbg:#33260f;--ok:#56d364;--okbg:#12301c;--wt:#b39bf5;--wtbg:#261f3d}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--text);line-height:1.7;
font-family:"Noto Sans JP","Hiragino Kaku Gothic ProN","Yu Gothic",Meiryo,system-ui,sans-serif}
main{max-width:980px;margin:0 auto;padding:28px 16px 80px}
h1{font-size:1.5rem;margin:0 0 6px}.lead{color:var(--dim);margin:0 0 18px}
.how{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:14px 18px;margin:0 0 18px}
.how p{margin:.2em 0}.sum{display:flex;flex-wrap:wrap;gap:8px;margin:0 0 18px}
.sum button{font:inherit;border:1px solid var(--line);background:var(--card);color:var(--text);
border-radius:999px;padding:6px 14px;cursor:pointer}
.sum button[aria-pressed=true]{border-color:var(--accent);color:var(--accent);font-weight:700}
.item{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:16px 18px;margin:0 0 12px}
.top{display:flex;flex-wrap:wrap;align-items:baseline;gap:6px 12px}
.date{color:var(--dim);font-variant-numeric:tabular-nums}.bn{color:var(--dim);font-size:.9rem}
.st{font-size:.82rem;font-weight:700;border-radius:999px;padding:2px 10px}
.st.review{color:var(--rv);background:var(--rvbg)}.st.done{color:var(--ok);background:var(--okbg)}
.st.wait{color:var(--wt);background:var(--wtbg)}
h2{font-size:1.12rem;margin:8px 0 6px;overflow-wrap:anywhere}
dl{margin:0;display:grid;grid-template-columns:5.5em 1fr;gap:4px 10px}dt{color:var(--dim)}
dd{margin:0;overflow-wrap:anywhere}.links{margin-top:10px;display:flex;flex-wrap:wrap;gap:8px 16px}
a{color:var(--accent)}.main-link{font-weight:700}
details{margin-top:8px}summary{cursor:pointer;color:var(--dim)}
.err{border:1px solid #d1242f;color:#d1242f;border-radius:10px;padding:14px 18px;background:var(--card)}
@media (max-width:560px){dl{grid-template-columns:1fr}dt{margin-top:6px}}
"""


def render(d):
    client = E(d["client"])
    head = ("<!doctype html><html lang=\"ja\"><head><meta charset=\"utf-8\">"
            "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
            "<meta name=\"robots\" content=\"noindex,nofollow\">"
            "<title>ブログ改善の一覧（" + client + "）</title><style>" + CSS + "</style></head><body><main>")
    if not d["ok"]:
        return (head + "<h1>ブログ改善の一覧（" + client + "）</h1><p class=\"err\">⚠️ " + E(d["error"])
                + "。0件ではなく、読めていません。</p></main></body></html>")
    c = d["counts"]
    out = [head, "<h1>ブログ改善の一覧（" + client + "）</h1>",
           "<p class=\"lead\">既存の記事に対して、何を・何のために・どう変える案を作ったか。新しい順。</p>",
           "<div class=\"how\"><p><b>見方</b>：各項目の「変更前 → 変更後を見る」を開くと、"
           "どの文をどう直すかが並んでいます。記事全体を読み比べる必要はありません。</p>"
           "<p>元の公開記事は書き換えていません。<b>本番に反映されるのは、人が WordPress で直したときだけ</b>です。"
           "「レビュー待ち」は、案ができていて反映がまだのものです。</p></div>",
           "<div class=\"sum\" role=\"group\" aria-label=\"状態で絞る\">"]
    for key, label in (("all", "すべて"), ("review", "レビュー待ち"), ("wait", "事実の確認待ち"), ("done", "反映済み")):
        n = c.get(key, 0)
        if key != "all" and not n:
            continue
        out.append("<button type=\"button\" data-f=\"" + key + "\" aria-pressed=\""
                   + ("true" if key == "all" else "false") + "\">" + label + " " + str(n) + "件</button>")
    out.append("</div>")
    for r in d["rows"]:
        title = r["article"] or (r["pages"][0]["title"] if r["pages"] else "（記事名の記録なし）")
        out.append("<article class=\"item\" data-s=\"" + r["state"] + "\"><div class=\"top\">"
                   "<span class=\"date\">" + E(r["date"]) + "</span>"
                   "<span class=\"st " + r["state"] + "\">" + E(r["label"]) + "</span>"
                   "<span class=\"bn\">" + E("・".join(r["bs"]) or "番号なし") + "</span></div>"
                   "<h2>" + E(title) + "</h2><dl>")
        if r["aim"]:
            out.append("<dt>狙い</dt><dd>" + E(r["aim"]) + "</dd>")
        short = r["summary"][:150] + ("…" if len(r["summary"]) > 150 else "")
        out.append("<dt>変えた点</dt><dd>" + E(short) + "</dd>")
        out.append("<dt>状態</dt><dd>" + E(r["status_raw"][:160]) + "</dd></dl>")
        if len(r["summary"]) > 150:
            out.append("<details><summary>記録の全文を読む</summary><p>" + E(r["summary"]) + "</p></details>")
        out.append("<div class=\"links\">")
        for i, p in enumerate(r["pages"]):
            out.append("<a class=\"main-link\" href=\"/drafts/blog/" + client
                       + "/improve/" + E(p["file"], quote=True) + "\">変更前 → 変更後を見る"
                       + ("（" + E(headline(p["title"])[:40]) + "）" if len(r["pages"]) > 1 else "") + "</a>")
        if not r["pages"]:
            out.append("<span class=\"bn\">差分ページは見つかりません（記録だけあります）</span>")
        for pid in r["post_ids"][:10]:
            out.append("<a href=\"https://y-com.info/contents/?p=" + E(pid, quote=True)
                       + "\" rel=\"noopener\">いまの公開記事（" + E(pid) + "）</a>"
                       if client == "ycom" else "")
        out.append("</div></article>")
    if d["orphans"]:
        out.append("<div class=\"how\"><p><b>記録と結び付かなかった差分ページ（" + str(len(d["orphans"])) + "）</b></p>")
        for p in d["orphans"]:
            out.append("<p><a href=\"/drafts/blog/" + client + "/improve/" + E(p["file"], quote=True) + "\">"
                       + E(p["title"]) + "</a></p>")
        out.append("</div>")
    out.append("<p class=\"lead\">出どころ：data/blog-loop/" + client + "/improve-log.md と差分ページ。"
               "開くたびに作り直しています（" + datetime.datetime.now().strftime("%Y-%m-%d %H:%M") + "）。</p>")
    out.append("<script>document.querySelectorAll('.sum button').forEach(function(b){b.addEventListener('click',function(){"
               "var f=b.dataset.f;document.querySelectorAll('.sum button').forEach(function(x){x.setAttribute('aria-pressed',x===b?'true':'false')});"
               "document.querySelectorAll('.item').forEach(function(i){i.hidden=!(f==='all'||i.dataset.s===f)})})});</script>")
    out.append("</main></body></html>")
    return "".join(out)


def main(argv):
    args = [a for a in argv if not a.startswith("--")]
    root = argv[argv.index("--root") + 1] if "--root" in argv else ROOT
    if "--root" in argv:
        args = [a for a in args if a != root]
    client = args[0] if args else ""
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,40}", client):
        print("使い方: blog-improve-index.py <client>（英小文字・数字・ハイフン）", file=sys.stderr)
        return 2
    d = build(client, root)
    if "--json" in argv:
        print(json.dumps(d, ensure_ascii=False))
    else:
        print(render(d))
    return 0 if d["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
