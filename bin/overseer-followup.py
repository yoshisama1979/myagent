#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""overseer-followup.py — 統括が出した指摘が「入ったか」を追う台帳の読み手（2026-11-15 社長ご承認・案A）。

契機（実測・2026-11-15）:
  統括の起票は O-112 まで到達しているのに ✅ は16件（14%）。81件は一度も ✅ が付いていない。
  掲示板は 486KB＝統括自身の閾値 80KB の607%で、器の作り替え（O-006）は 09-24 に
  着手OKを頂いてから52日 未実装。memo の誤報（O-099）は「誤報」と断定してから1ヶ月
  鳴り続けている。MF 取得の直し方（O-111）は「使えない」と判定済みの手順を今夜も表示している。

  つまり **統括は見つける力はあるが、自分の提案がどうなったかを追う仕組みを持っていない**。
  見つける頻度を上げても、この一点が変わらなければ指摘が積むだけになる。

このツールの役目（読み取り専用の判定）:
  ① 台帳（data/overseer/followups.md）を正として、期日超過・期日なし・降ろし先なしを仕分ける
  ② `check` は期日超過があれば exit 1 ＝毎日の追跡tickを起こす機械トリップワイヤ
  ③ `seed` は掲示板から O-NNN を**機械抽出**して台帳へ起こす（判断の要る欄は空＝`?` のまま。
     推測で埋めない＝埋めると「誰かが決めた期日」に見えてしまう）

設計の核:
  - **台帳が source of truth・掲示板はビュー**（rules/ledger-discipline.md と同型）。
  - **判断の要る欄を機械で埋めない**。降ろし先・期日・確認方法は人（統括か開発）が書く。
    空欄はそれ自体が仕事＝「期日なし」区分として毎日出す。
  - 書き込みは `seed`（台帳への追記のみ・既存行は触らない）だけ。他は読むだけ。
"""

import argparse
import datetime
import errno
import fcntl
import hashlib
import html
import io
import os
import re
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEDGER = os.path.join(ROOT, "data", "overseer", "followups.md")
BOARDS = [os.path.join(ROOT, "site", "overseer", "index.html"),
          os.path.join(ROOT, "site", "overseer", "archive.html")]
# 社長がブラウザで見る画面。**機械が毎日作り直す**＝LLM に書かせない。
# （掲示板 index.html が閾値の607%まで膨らんだ原因は、LLM が毎回ページ全体を書き足す形だったこと）
VIEW = os.path.join(ROOT, "site", "overseer", "followups.html")
LOCK = os.path.join(ROOT, "data", "overseer", ".followups.lock")

JST = datetime.timezone(datetime.timedelta(hours=9))

# 台帳の行：| O-NNN | 初出 | 件名 | 降ろし先 | 降ろした日 | 期日 | 状態 | 確認方法 | 最終確認日 | 出典 |
# ★「出典」を持つ理由：どの欄が構造化された記録から来て、どの欄が人の判断かを後から見分けられる
#   ようにする。これが無いと、機械が置いた `?` と人が調べて空にした欄の区別がつかない。
COLS = ["id", "raised", "title", "owner", "handed", "due", "state", "verify", "checked", "src"]
# ★「最終確認日」を持つ理由（Codex🔴 2026-11-15）★ 宛先が分からない行を `?` で残すと、
#   翌日もまた同じ先頭3件が選ばれ、後ろが永久に進まない。見た日を記録して
#   「見ていないものが先・同じなら古い番号が先」と機械で順番を決める。
ROW_RE = re.compile(r"^\s*\|\s*(O-\d{3,})\s*\|")
BLANK = {"", "?", "-", "—", "未定", "なし"}
TITLE_UNKNOWN = "（構造化された記録が無い＝棚卸し待ち）"

# 状態の印：✅＝入った／🟦＝様子見（判断済み・鳴らさない）／🙋＝社長のご判断待ち／それ以外は未決
# ★🟦 を未決に数えない理由★ 「様子見」は**社長が判断した結果**であって抜け漏れではない。
#   これを督促の山に入れると、決まったことを毎日つつくことになる（鳴らさない原則）。
DONE_MARKS = {"✅"}
PARK_MARKS = {"🟦"}
ASK_MARKS = {"🙋"}


def today():
    """基準日。テストから固定できるようにする（JST で見る）。"""
    v = os.environ.get("OVERSEER_FOLLOWUP_TODAY")
    if v:
        return datetime.date.fromisoformat(v)
    return datetime.datetime.now(JST).date()


def _date(s):
    """YYYY-MM-DD **だけ**の欄を日付として読む。読めないものは None（ゼロ埋めしない）。

    ★完全一致にする理由（Codex🟡 2026-11-15）★ 部分一致だと `2026-12-310` を12/31、
      `2026-11-20 → 2026-12-31` を11/20 と読む。期日は督促の根拠なので曖昧に読まない。
    """
    s = (s or "").strip()
    m = re.fullmatch(r"(20\d{2})-(\d{2})-(\d{2})", s)
    if not m:
        return None
    try:
        return datetime.date(int(m.group(1)), int(m.group(2)), int(m.group(3)))
    except ValueError:
        return None


def blank(v):
    """仕分けのための空判定（`なし`・`未定` も「埋まっていない」側に数える）。"""
    return (v or "").strip() in BLANK


# 機械が埋めてよいのはこれだけ＝人が「なし」「未定」と書いた欄は人の判断なので触らない
UNSET = {"", "?"}


def unset(v):
    return (v or "").strip() in UNSET


# ---------------------------------------------------------------- 書き込みの安全

class Busy(Exception):
    pass


def _lock(path=None):
    """台帳を書く間だけ排他する。取れなければ書かない（待たない）。

    ★理由（Codex🔴 2026-11-15）★ 毎日 8:00 の無人tickと有人セッションが同時に書くと、
      あとから os.replace した側が相手の行を丸ごと消す。待たずに諦めるのは、
      無人側が止まっても次の日に拾えるのに対し、取り違えた上書きは取り返せないため。
    """
    p = path or LOCK
    os.makedirs(os.path.dirname(p), exist_ok=True)
    f = io.open(p, "a+b")
    try:
        fcntl.flock(f.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError as e:
        f.close()
        if e.errno in (errno.EACCES, errno.EAGAIN):
            raise Busy("ほかの処理が台帳を書いています（%s）" % p)
        raise
    return f


def _fingerprint(path):
    """読み込んだときの中身の指紋。書く直前に照合して、間に入った編集を壊さない。"""
    if not os.path.exists(path):
        return None
    with io.open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def _write_atomic(path, text, fingerprint):
    """指紋が一致するときだけ置き換える。一時ファイルは一意・fsync してから replace。"""
    if _fingerprint(path) != fingerprint:
        raise Busy("読み込んだあとに台帳が変わりました（上書きを中止しました）")
    d = os.path.dirname(path) or "."
    fd, tmp = tempfile.mkstemp(prefix=".followups.", suffix=".tmp", dir=d)
    try:
        with io.open(fd, "w", encoding="utf-8") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
        tmp = None
    finally:
        if tmp and os.path.exists(tmp):
            os.unlink(tmp)
    # 親ディレクトリも同期しておく（置き換え自体を永続化する）
    try:
        dfd = os.open(d, os.O_RDONLY)
        try:
            os.fsync(dfd)
        finally:
            os.close(dfd)
    except OSError:
        pass


# ---------------------------------------------------------------- 台帳を読む

def _split_row(line):
    """台帳の1行をセルに割る → (cells, 壊れているか)。

    ★1箇所にまとめる理由★ 読み手（read_ledger）と書き手（enrich）で別々に割っていたため、
      列数の扱いが片方だけ変わる余地があった。壊れた行の判定もここで1回だけ決める。
    """
    cells = [c.strip() for c in line.strip().strip("|").split("|")]
    bad = len(cells) != len(COLS)
    if len(cells) < len(COLS):
        cells += [""] * (len(COLS) - len(cells))
    return cells, bad


def read_ledger(path=None):
    """台帳 → (rows, warning)。無ければ ([], 理由)。"""
    path = path or LEDGER
    if not os.path.exists(path):
        return [], "台帳が無い: %s（`seed` で起こす）" % path
    rows, seen = [], {}
    for lineno, line in enumerate(io.open(path, encoding="utf-8"), 1):
        if not ROW_RE.match(line):
            continue
        cells, bad = _split_row(line)   # 列数が違う＝確認方法に `|` が入った等
        r = dict(zip(COLS, cells[:len(COLS)]))
        r["lineno"] = lineno
        if bad:
            r["malformed"] = len(cells)
        if r["id"] in seen:
            # 重複は落とさず両方残す（消すと追跡対象が黙って減る）
            r["dup_of"] = seen[r["id"]]
        else:
            seen[r["id"]] = lineno
        rows.append(r)
    if not rows:
        return [], "台帳に O-NNN の行が無い: %s" % path
    return rows, None


def classify(rows, ref=None):
    """1行＝1区分（first-match-wins）。区分の合計は必ず全体と一致する。"""
    ref = ref or today()
    out = {k: [] for k in ("done", "parked", "overdue", "no-due", "no-owner",
                           "ask", "ontrack", "dup", "malformed")}
    for r in rows:
        st = r.get("state", "")
        due = _date(r.get("due"))
        r["_due"] = due
        r["_over"] = (ref - due).days if due and due < ref else 0
        if "malformed" in r:
            out["malformed"].append(r)
        elif "dup_of" in r:
            out["dup"].append(r)
        elif any(m in st for m in DONE_MARKS):
            out["done"].append(r)
        elif any(m in st for m in PARK_MARKS):
            out["parked"].append(r)
        elif any(m in st for m in ASK_MARKS):
            out["ask"].append(r)
        elif blank(r.get("owner")):
            out["no-owner"].append(r)
        elif r["_over"] > 0:
            out["overdue"].append(r)
        elif due is None:
            out["no-due"].append(r)
        else:
            out["ontrack"].append(r)
    # ★横断の数★ 区分は排他のままにして、別軸の欠落はここで数える（Codex🔴6）。
    #   宛先と未来の期日だけ揃っていても、確認方法が無ければ ✅ にできない＝仕事は残っている。
    out["_no_verify"] = [r for r in rows
                         if not any(m in r.get("state", "") for m in DONE_MARKS | PARK_MARKS)
                         and blank(r.get("verify"))]
    return out


# ---------------------------------------------------------------- 掲示板から起こす

HANDOFF = os.path.join(ROOT, "data", "triage", "handoff-dev-overseer-47-20260924.md")

HROW_RE = re.compile(r"^\s*\|\s*`?(O-\d{3,})`?\s*\|\s*(.*?)\s*\|")
# 掲示板の新しい書き方＝「印 O-NNN（🆕 日付 Cycle NNN）：本文」。日付が記録として入っている
CARD_RE = re.compile(r"(🔴|🟡|🟢|🙋|✅)\s*(O-\d{3,})\s*[（(]\s*🆕\s*(20\d{2}-\d{2}-\d{2})"
                     r"\s*Cycle\s*(\d+)\s*[）)]\s*[：:]\s*(.{0,200})")
ANY_ID_RE = re.compile(r"O-\d{3,}")
# 掲示板の古い書き方＝「O-NNN：件名 印 状態語 … 結末：…」。結末が残っているものは判断が済んでいる
OLD_CARD_RE = re.compile(r"(O-\d{3,})\s*[：:]\s*(.{0,120}?)\s*(✅|🔴|🟡|🟢|🙋|🟦)\s*(\S{0,24})")
OUTCOME_RE = re.compile(r"(O-\d{3,})\s*[：:].{0,400}?結末\s*[：:]\s*(.{0,120})")


def board_text(paths=None):
    """掲示板HTML → 素のテキスト（タグを落とす）。"""
    chunks = []
    for p in (paths or BOARDS):
        if not os.path.exists(p):
            continue
        s = io.open(p, encoding="utf-8", errors="replace").read()
        t = re.sub(r"<(script|style)[^>]*>.*?</\1>", " ", s, flags=re.S | re.I)
        t = re.sub(r"<[^>]+>", " ", t)
        chunks.append(html.unescape(t))
    return re.sub(r"\s+", " ", "\n".join(chunks))


def source_handoff(path=None):
    """triage の降ろし台帳（2026-09-24 社長ご承認）から 降ろし先・降ろした日・件名 を採る。

    ★ここが一番確かな出典★ 47件は dev へ、4件は社長に残すと**文書で決まっている**。
    見出しで2つの表を分けて読む（表の順番に依存しない）。
    """
    path = path or HANDOFF
    out = {}
    if not os.path.exists(path):
        return out, "降ろし台帳が無い: %s" % path
    owner = None
    for line in io.open(path, encoding="utf-8"):
        if line.startswith("## "):
            if "降ろす47件" in line:
                owner = "dev"
            elif "社長に残す" in line:
                owner = "社長"
            else:
                owner = None
            continue
        if owner is None:
            continue
        m = HROW_RE.match(line)
        if not m:
            continue
        oid, title = m.group(1), m.group(2).strip()
        if oid.lower() == "o-nnn" or not title:
            continue
        out[oid] = {"title": re.sub(r"[`*]", "", title)[:90],
                    "owner": owner, "handed": "2026-09-24",
                    "src": "handoff-20260924"}
    return out, None


def source_cards(paths=None):
    """掲示板の「🆕 日付」つきカードから 初出・件名・状態 を採る。"""
    t = board_text(paths)
    out = {}
    for m in CARD_RE.finditer(t):
        mark, oid, d, _cyc, body = m.groups()
        # 同じ番号が複数サイクルに出る＝一番古い記載を初出とする
        prev = out.get(oid)
        if prev and prev["raised"] <= d:
            continue
        body = re.split(r"。|推奨＝|ご判断", body)[0].strip(" ：:＝=・|")
        out[oid] = {"raised": d, "title": body[:90], "state": mark, "src": "掲示板カード"}
    return out


def source_archive(paths=None):
    """掲示板の旧カードから 件名・状態・結末 を採る（✅・🟦 はそこで判断が終わっている）。"""
    t = board_text(paths)
    out = {}
    for m in OLD_CARD_RE.finditer(t):
        oid, title, mark, word = m.groups()
        if oid in out:
            continue
        out[oid] = {"title": title.strip(" ：:＝=・|")[:90], "state": mark,
                    "src": "掲示板の旧カード"}
    for m in OUTCOME_RE.finditer(t):
        oid, outcome = m.group(1), m.group(2)
        if oid in out and out[oid].get("state") in ("✅", "🟦"):
            # 結末＝「入った」をどう確かめたかの記録。確認方法の欄に写す（推測ではない）
            out[oid]["verify"] = re.split(r"関連\s*[：:]", outcome)[0].strip()[:80] or "?"
    return out


def source_board_ids(paths=None):
    """掲示板に名前だけ出てくる O-NNN（構造化された記録が無いもの）。"""
    return set(ANY_ID_RE.findall(board_text(paths)))


def collect(boards=None, handoff=None):
    """出典の確かな順に重ねる。**空欄は埋めない**（`?` のまま残す）。"""
    rows = {}
    hand, warn = source_handoff(handoff)
    cards = source_cards(boards)
    arch = source_archive(boards)
    ids = source_board_ids(boards) | set(hand) | set(cards) | set(arch)
    for oid in ids:
        r = {"id": oid, "raised": "?", "title": "", "owner": "?", "handed": "?",
             "due": "?", "state": "?", "verify": "?", "checked": "?", "src": "掲示板のみ"}
        srcs = []
        # 後に重ねた方＝確かな出典が勝つ（旧カード → 新カード → 降ろし台帳）
        for part in (arch.get(oid), cards.get(oid), hand.get(oid)):
            if not part:
                continue
            srcs.append(part.pop("src", ""))
            r.update({k: v for k, v in part.items() if v})
        if srcs:
            r["src"] = "＋".join([s for s in srcs if s])
        if not r["title"]:
            r["title"] = TITLE_UNKNOWN
        # ★状態も推測しない★ 分からなければ `?` のまま。🔴 を既定で入れると
        #   「未解決と判定した」ように見え、あとから記録（✅・🟦）が出てきても
        #   「値が入っている欄は触らない」規律に阻まれて直らなくなる。
        rows[oid] = r
    return rows, warn


LEDGER_HEADER = """# 統括の追跡台帳（Overseer follow-ups）— O-NNN が「入ったか」を追う正本

> **この台帳が source of truth。掲示板（site/overseer/index.html）はビュー。**
> 2026-11-15 社長ご承認（案A）＝統括は週1で見つけ、**毎日ここを見て「入ったか」を追う**。
> 読み手は `python3 bin/overseer-followup.py brief`（`check` は期日超過があれば exit 1）。
> git外（`data/overseer/` ごと gitignore）。
>
> 行の型：`| O-NNN | 初出 | 件名 | 降ろし先 | 降ろした日 | 期日 | 状態 | 確認方法 | 最終確認日 | 出典 |`
>
> - **空欄（`?`）は推測で埋めない。** 埋めると「誰かが決めた期日」に見えてしまう。
>   空欄はそれ自体が仕事＝`brief` が「降ろし先なし」「期日なし」として毎日出す。
> - **期日は相手が約束した日**を書く（こちらの願望ではない）。外部の境目があるならそれに揃える。
> - 状態：🔴 未解決 ／ 🟡 進行中 ／ 🟢 軽微 ／ 🙋 社長のご判断待ち ／ ✅ 入った（行は消さない）
> - **確認方法**＝「入った」を機械で確かめる手（コマンド・ファイル・数字）。
>   これが空のものは ✅ にしない（口頭の「やりました」で閉じない）。
> - **最終確認日**＝その行を最後に見た日。**見たら必ず入れる**（宛先が分からず `?` で残す
>   ときも入れる）＝入れないと翌日も同じ行が先頭に来て、後ろが永久に進まない。
> - **出典**＝その行の欄がどこから来たか。`掲示板のみ` は棚卸し待ち（統括が件名と宛先を入れる）。

| O-NNN | 初出 | 件名 | 降ろし先 | 降ろした日 | 期日 | 状態 | 確認方法 | 最終確認日 | 出典 |
|-------|------|------|---------|-----------|------|------|---------|-----------|------|
"""


def cmd_seed(a):
    """構造化された記録から台帳へ**足りない行だけ**追記する（既存行は1バイトも変えない）。

    ★dry-run は何も書かない★（Codex🟡 2026-11-15）＝以前は台帳が無いとき、dry-run でも
      見出しだけ先に作っていた。「見るだけ」と言って作る道具は信用できない。
    """
    path = a.ledger or LEDGER
    found, warn = collect(a.boards or None, a.handoff)
    if warn:
        print("⚠️ " + warn)
    if not found:
        print("O-NNN が1件も読めませんでした（掲示板・降ろし台帳の場所を確認してください）")
        return 2

    fresh = not os.path.exists(path)
    existing = set()
    if not fresh:
        rows, _ = read_ledger(path)
        existing = {r["id"] for r in rows}

    new = sorted(k for k in found if k not in existing)
    if not new:
        print("追記なし（台帳は %d 件をすべて含んでいます）" % len(found))
        return 0

    lines = []
    for oid in new:
        r = found[oid]
        cells = [str(r.get(c, "?")).replace("|", "／") for c in COLS]
        lines.append("| " + " | ".join(cells) + " |")

    by_src = {}
    for oid in new:
        by_src[found[oid]["src"]] = by_src.get(found[oid]["src"], 0) + 1
    print("【出典の内訳】" + "／".join("%s %d件" % (k, v) for k, v in sorted(by_src.items())))

    if a.dry_run:
        print("【追記案】%d 行（--dry-run のため %s）"
              % (len(lines), "台帳そのものを作りません" if fresh else "書きません"))
        for l in lines[:8]:
            print("  " + l)
        if len(lines) > 8:
            print("  …ほか %d 行" % (len(lines) - 8))
        return 0

    try:
        lk = _lock()
    except Busy as e:
        print("⚠️ %s＝今回は何もしませんでした" % e)
        return 3
    try:
        fp = _fingerprint(path)
        body = "" if fresh else io.open(path, encoding="utf-8").read()
        if fresh:
            body = LEDGER_HEADER
            print("台帳を作成: %s" % path)
        if body and not body.endswith("\n"):
            body += "\n"
        _write_atomic(path, body + "\n".join(lines) + "\n", fp)
    except Busy as e:
        print("⚠️ %s" % e)
        return 3
    finally:
        lk.close()

    # ★追記したものが実際に読み戻せるか確認する（書いたつもりで終わらせない）
    rows, _w = read_ledger(path)
    got = {r["id"] for r in rows}
    missing = [o for o in new if o not in got]
    if missing:
        print("⚠️ 追記したのに読み戻せない行があります: %s" % ", ".join(missing))
        return 1
    print("%d 行を追記しました → %s（台帳の合計 %d 件）" % (len(lines), path, len(rows)))
    print("※ 期日・確認方法は `?` のままです＝推測で埋めていません。毎日の追跡tickが埋めます。")
    return 0


def cmd_enrich(a):
    """**明示的な未入力（空か `?`）の欄だけ**を構造化記録から埋める。

    ★人が書いた値は触らない★ `なし`・`未定` は人の判断なので埋めない（Codex🔴 2026-11-15）。
    ★1回だけ読む★ 以前は行番号を取るために2回読んでいた＝その間に行が動くと別の行を加工した。
    """
    path = a.ledger or LEDGER
    if not os.path.exists(path):
        print("⚠️ 台帳が無い: %s（`seed` で起こす）" % path)
        return 2
    found, w2 = collect(a.boards or None, a.handoff)
    if w2:
        print("⚠️ " + w2)

    try:
        lk = _lock()
    except Busy as e:
        print("⚠️ %s＝今回は何もしませんでした" % e)
        return 3
    try:
        fp = _fingerprint(path)
        text = io.open(path, encoding="utf-8").read()
        lines = text.split("\n")

        changed, detail = 0, []
        for i, line in enumerate(lines):
            m = ROW_RE.match(line)
            if not m:
                continue
            oid = m.group(1)
            src = found.get(oid)
            if not src or src.get("src") == "掲示板のみ":
                continue
            cells, bad = _split_row(line)
            if bad:
                continue      # 形が壊れた行は触らない（brief が別区分で出す）
            touched = []
            for idx, col in enumerate(COLS):
                if col in ("id", "src"):
                    continue
                val = src.get(col)
                if val == TITLE_UNKNOWN:
                    val = None     # 新しい情報を持たない既定文では埋めない
                empty = unset(cells[idx]) or (col == "title" and cells[idx] == TITLE_UNKNOWN)
                if empty and val and not unset(str(val)):
                    cells[idx] = str(val).replace("|", "／")
                    touched.append(col)
            if touched:
                tag = src.get("src", "")
                si = COLS.index("src")
                if tag and tag not in cells[si]:
                    cells[si] = (cells[si] + "＋" + tag) if not unset(cells[si]) else tag
                lines[i] = "| " + " | ".join(cells) + " |"
                changed += 1
                detail.append("%s ← %s（%s）" % (oid, "・".join(touched), tag))

        if not changed:
            print("埋められる空欄はありません")
            return 0
        print("【埋める案】%d 行" % changed)
        for d in detail[:12]:
            print("  " + d)
        if len(detail) > 12:
            print("  …ほか %d 行" % (len(detail) - 12))
        if a.dry_run:
            print("（--dry-run のため書きません）")
            return 0
        before = len([l for l in text.split("\n") if ROW_RE.match(l)])
        _write_atomic(path, "\n".join(lines), fp)
    except Busy as e:
        print("⚠️ %s" % e)
        return 3
    finally:
        lk.close()

    rows2, w3 = read_ledger(path)
    if w3 or len(rows2) != before:
        print("⚠️ 書き戻し後に件数が変わりました（%d → %s）＝確認してください" % (before, len(rows2)))
        return 1
    print("%d 行を埋めました（件数は %d 件で不変）" % (changed, len(rows2)))
    return 0


# ---------------------------------------------------------------- 出力

BLOCKS = [
    ("overdue", "🔺 期日を過ぎている（名指しで督促する）"),
    ("no-owner", "❓ 降ろし先が決まっていない（誰の手か分からない＝まず宛先を決める）"),
    ("no-due", "📅 期日が無い（相手の約束を取る／外部の境目に揃える）"),
    ("ask", "🙋 社長のご判断待ち（triage へ）"),
    ("parked", "🟦 様子見（社長が判断済み＝つつかない）"),
    ("ontrack", "🟢 期日内（今日は触らない）"),
    ("dup", "⚠️ 台帳に同じ番号が2行ある（どちらが正か決める）"),
    ("malformed", "⚠️ 行の形が壊れている（列数が合わない＝`|` を使った等）"),
    # ★✅ も必ず出す★ 「やること」ではないが、達成の記録を画面から消さない（社長のご方針）。
    #   どこにも出ない区分を作ると、その行は人の目から永久に消える＝取りこぼしの温床。
    ("done", "✅ 入った（達成の記録・行は消さない）"),
]


def fmt_row(r, ref):
    bits = ["%s %s" % (r.get("state", ""), r["id"])]
    if r.get("title"):
        bits.append(r["title"][:50])
    if not blank(r.get("owner")):
        bits.append("→%s" % r["owner"])
    if r["_over"] > 0:
        bits.append("期日 %s（%d日超過）" % (r["due"], r["_over"]))
    elif r["_due"]:
        bits.append("期日 %s" % r["due"])
    if blank(r.get("verify")):
        bits.append("確認方法なし")
    return "  " + " ｜ ".join(bits)


def cmd_brief(a):
    rows, warn = read_ledger(a.ledger or None)
    if warn:
        print("⚠️ " + warn)
        return 2
    ref = today()
    g = classify(rows, ref)
    # 区分の合計が全体と一致することを毎回示す（取りこぼしを黙って作らない）
    total = sum(len(v) for k, v in g.items() if not k.startswith("_"))
    print("■ 統括の追跡（基準日 %s・台帳 %d 件）" % (ref, len(rows)))
    if total != len(rows):
        print("⚠️ 仕分けの合計 %d が台帳 %d と一致しません（区分の漏れ）" % (total, len(rows)))
    print("  入った ✅ %d ／ 未決 %d（うち期日超過 %d・降ろし先なし %d・期日なし %d）"
          % (len(g["done"]), len(rows) - len(g["done"]) - len(g["dup"]) - len(g["parked"]),
             len(g["overdue"]), len(g["no-owner"]), len(g["no-due"])))
    for key, label in BLOCKS:
        items = g[key]
        if not items:
            continue
        if key == "overdue":
            items.sort(key=lambda r: -r["_over"])
        print("\n%s ― %d件" % (label, len(items)))
        limit = a.limit if key in ("no-due", "no-owner", "ontrack", "parked", "done") else None
        for r in (items[:limit] if limit else items):
            print(fmt_row(r, ref))
        if limit and len(items) > limit:
            print("  …ほか %d件（全件は --limit 0）" % (len(items) - limit))
    return 0


def cmd_check(a):
    """毎日の機械トリップワイヤ。**やることがあれば exit 1／読めなければ 2／塞がれていれば 3**。

    ★終了コードの意味を1箇所で決める理由（Codex🔴 2026-11-15）★ 前段の followup-tick.sh は
      このコードだけで claude を起こすかを決める。Python の未捕捉例外がそのまま 1 になると
      「壊れている」を「仕事がある」と読み替えて毎朝 claude を起こしてしまう。
      そこで main() 側で例外を 2 に正規化し、シェルは **1 のときだけ**起動する。
    """
    rows, warn = read_ledger(a.ledger or None)
    if warn:
        print("⚠️ " + warn)
        return 2
    ref = today()
    g = classify(rows, ref)
    reasons = [("期日超過", g["overdue"]), ("降ろし先なし", g["no-owner"]),
               ("期日なし", g["no-due"]), ("確認方法なし", g["_no_verify"]),
               ("番号の重複", g["dup"]), ("行の形が壊れている", g["malformed"])]
    print("／".join("%s %d件" % (k, len(v)) for k, v in reasons)
          + "（基準日 %s・台帳 %d件）" % (ref, len(rows)))
    if g["overdue"]:
        worst = max(r["_over"] for r in g["overdue"])
        print("最長の超過 %d日: %s" % (worst, ", ".join(
            "%s(%d日)" % (r["id"], r["_over"])
            for r in sorted(g["overdue"], key=lambda r: -r["_over"])[:5])))
    if any(v for _k, v in reasons):
        return 1
    print("やることなし（全件に宛先・期日・確認方法があり、期日内）")
    return 0


def _stocktake_order(r):
    """棚卸しの順番。**機械で決める**＝LLM に選ばせない（楽な行から拾うのを防ぐ）。

    ①まだ一度も見ていないものが先 ②次に、最後に見た日が古いもの ③同じなら古い番号。
    ②を入れないと、宛先が分からず `?` で残した行が毎日先頭に居座り後続が進まない
    （Codex🔴 2026-11-15）。
    """
    m = re.search(r"\d+", r["id"])
    num = int(m.group()) if m else 10 ** 9
    d = _date(r.get("checked"))
    return (1 if d else 0, d.toordinal() if d else 0, num)


def cmd_today(a):
    """その日の仕事だけを出す＝①期日超過は全件 ②棚卸しは既定3件まで。

    ★1日の量を機械で区切る理由★ 61件を毎日並べても人も AI も動かない（いまの掲示板が
      まさにそれ）。3件に区切ると 20日で棚卸しが終わる。量を決めるのは意志ではなく機械。
    ★3件の内訳も機械で決める★ 宛先なし → 期日なし → 確認方法なし の順に、合計が quota に
      なるまで詰める。宛先だけ片づけて期日と確認方法が永久に残るのを防ぐ（Codex🔴）。
    """
    rows, warn = read_ledger(a.ledger or None)
    if warn:
        print("⚠️ " + warn)
        return 2
    ref = today()
    g = classify(rows, ref)
    print("■ 今日の追跡（%s）" % ref)

    for key, label in (("malformed", "⚠️ 行の形が壊れています（先に直す）"),
                       ("dup", "⚠️ 台帳に同じ番号が2行あります（先に片づける）")):
        if g[key]:
            print("\n%s ― %d件" % (label, len(g[key])))
            for r in g[key]:
                print(fmt_row(r, ref))

    print("\n🔺 期日を過ぎている（全件・名指しで督促する） ― %d件" % len(g["overdue"]))
    for r in sorted(g["overdue"], key=lambda r: -r["_over"]):
        print(fmt_row(r, ref))
    if not g["overdue"]:
        print("  なし")

    quota = a.quota
    # ★残り件数は**行の実数**で数える★ 1行が「宛先なし」かつ「確認方法なし」であることは普通で、
    #   区分の件数を足すと二重に数える（45+52+96 のように実数より多く見える）。
    need = {}
    for key, what in (("no-owner", "宛先を決める"), ("no-due", "期日の約束を取る"),
                      ("_no_verify", "確認方法を書く")):
        for r in g[key]:
            need.setdefault(r["id"], (r, what))
    picks = []
    for oid, (r, what) in sorted(need.items(), key=lambda kv: _stocktake_order(kv[1][0])):
        if len(picks) >= quota:
            break
        picks.append((r, what))
    remain = len(need) - len(picks)
    print("\n🧹 棚卸し（今日はこの %d件だけ） ― 残り %d件（行の実数）" % (len(picks), max(0, remain)))
    for r, what in picks:
        print(fmt_row(r, ref) + " ｜ やること: " + what)
    if not picks:
        print("  なし（宛先・期日・確認方法はすべて埋まっています）")
    print("\n  ※ 見た行は**最終確認日に今日の日付を入れる**（入れないと翌日も同じ行が先頭に来ます）")

    if g["ask"]:
        print("\n🙋 社長のご判断待ち（triage へ渡す） ― %d件" % len(g["ask"]))
        for r in g["ask"]:
            print(fmt_row(r, ref))
    return 0


HTML_HEAD = """<!DOCTYPE html>
<html lang="ja"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>統括の追跡（O-NNN が入ったか）｜株式会社はなさか</title>
<script src="https://cdn.tailwindcss.com"></script>
</head><body class="bg-gray-50 text-gray-900">
<div class="max-w-5xl mx-auto p-6 md:p-10">
<p class="text-sm text-gray-500 mb-4"><a href="/" class="text-blue-600 hover:underline">トップ</a>
 / <a href="/overseer/" class="text-blue-600 hover:underline">統括レポート</a> / 追跡</p>
<h1 class="text-2xl font-bold mb-1">🧭 統括の追跡 — 出した指摘が入ったか</h1>
<p class="text-sm text-gray-600 mb-6">このページは <code>bin/overseer-followup.py html</code> が
<b>機械で作り直しています</b>（AI が書き足すページではないので膨らみません）。
正は台帳 <code>data/overseer/followups.md</code>。</p>
"""

HTML_FOOT = """<p class="text-xs text-gray-400 mt-10">生成: %s ／ 読み手: python3 bin/overseer-followup.py brief</p>
</div></body></html>
"""

VIEW_BLOCKS = [
    ("overdue", "🔺 期日を過ぎている", "bg-red-50 border-red-300"),
    ("no-owner", "❓ 降ろし先が決まっていない", "bg-amber-50 border-amber-300"),
    ("no-due", "📅 期日が無い", "bg-yellow-50 border-yellow-300"),
    ("ask", "🙋 社長のご判断待ち", "bg-blue-50 border-blue-300"),
    ("dup", "⚠️ 同じ番号が2行", "bg-orange-50 border-orange-300"),
    ("parked", "🟦 様子見（判断済み）", "bg-slate-50 border-slate-300"),
    ("ontrack", "🟢 期日内", "bg-green-50 border-green-300"),
    ("done", "✅ 入った（消さない＝達成の記録）", "bg-gray-50 border-gray-300"),
]


def cmd_html(a):
    """台帳 → 社長が見る1枚（決定的・LLM 不使用）。"""
    rows, warn = read_ledger(a.ledger or None)
    if warn:
        print("⚠️ " + warn)
        return 2
    ref = today()
    g = classify(rows, ref)
    e = html.escape
    out = [HTML_HEAD]
    done, dup = len(g["done"]), len(g["dup"])
    out.append('<div class="grid grid-cols-2 md:grid-cols-4 gap-3 mb-8">')
    for label, n in (("台帳の件数", len(rows)), ("入った ✅", done),
                     ("期日超過", len(g["overdue"])), ("宛先・期日が未定",
                                                   len(g["no-owner"]) + len(g["no-due"]))):
        out.append('<div class="bg-white rounded-lg border p-4"><div class="text-xs text-gray-500">%s</div>'
                   '<div class="text-2xl font-bold">%d</div></div>' % (e(label), n))
    out.append('</div>')
    for key, label, cls in VIEW_BLOCKS:
        items = g[key]
        if not items:
            continue
        if key == "overdue":
            items = sorted(items, key=lambda r: -r["_over"])
        else:
            items = sorted(items, key=_stocktake_order)
        out.append('<h2 class="text-lg font-bold mt-8 mb-2">%s ― %d件</h2>' % (e(label), len(items)))
        out.append('<div class="overflow-x-auto"><table class="w-full text-sm bg-white border rounded-lg">'
                   '<thead class="bg-gray-100 text-left"><tr>'
                   '<th class="p-2">O-NNN</th><th class="p-2">件名</th><th class="p-2">降ろし先</th>'
                   '<th class="p-2">期日</th><th class="p-2">確認方法</th>'
                   '<th class="p-2">最終確認</th><th class="p-2">出典</th>'
                   '</tr></thead><tbody>')
        for r in items:
            due = e(r.get("due", ""))
            if r["_over"] > 0:
                due = '<span class="text-red-700 font-bold">%s（%d日超過）</span>' % (due, r["_over"])
            out.append('<tr class="border-t %s"><td class="p-2 font-mono whitespace-nowrap">%s %s</td>'
                       '<td class="p-2">%s</td><td class="p-2 whitespace-nowrap">%s</td>'
                       '<td class="p-2 whitespace-nowrap">%s</td><td class="p-2">%s</td>'
                       '<td class="p-2 text-xs text-gray-500 whitespace-nowrap">%s</td></tr>'
                       % (cls if key == "overdue" else "", e(r.get("state", "")), e(r["id"]),
                          e(r.get("title", "")), e(r.get("owner", "")), due,
                          e(r.get("verify", "")), e(r.get("src", ""))))
        out.append('</tbody></table></div>')
    out.append(HTML_FOOT % e(datetime.datetime.now(JST).strftime("%Y-%m-%d %H:%M JST")))
    path = a.out or VIEW
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    io.open(tmp, "w", encoding="utf-8").write("\n".join(out))
    os.replace(tmp, path)
    size = os.path.getsize(path)
    print("書き出しました: %s（%.0fKB・%d件）" % (path, size / 1024.0, len(rows)))
    if size > 80 * 1024:
        print("⚠️ 80KB を超えました（器の規律）＝✅ 行を別ページへ移す頃です")
        return 1
    return 0


def main(argv=None):
    p = argparse.ArgumentParser(description="統括の指摘が入ったかを追う")
    p.add_argument("--ledger", default=None, help="台帳のパス（既定 data/overseer/followups.md）")
    sub = p.add_subparsers(dest="cmd")

    s = sub.add_parser("seed", help="掲示板から足りない O-NNN を台帳へ追記（冪等）")
    s.add_argument("--boards", nargs="*", default=None)
    s.add_argument("--handoff", default=None, help="triage の降ろし台帳のパス")
    s.add_argument("--dry-run", action="store_true")
    s.set_defaults(func=cmd_seed)

    e_ = sub.add_parser("enrich", help="空欄（?）だけを構造化記録から埋める（既存の値は触らない）")
    e_.add_argument("--boards", nargs="*", default=None)
    e_.add_argument("--handoff", default=None)
    e_.add_argument("--dry-run", action="store_true")
    e_.set_defaults(func=cmd_enrich)

    b = sub.add_parser("brief", help="仕分けを人が読む形で出す")
    b.add_argument("--limit", type=int, default=10, help="長い区分の表示件数（0＝全件）")
    b.set_defaults(func=cmd_brief)

    c = sub.add_parser("check", help="やることがあれば exit 1（毎日のトリップワイヤ）")
    c.set_defaults(func=cmd_check)

    h = sub.add_parser("html", help="社長が見る1枚を機械で作り直す（LLM 不使用）")
    h.add_argument("--out", default=None)
    h.set_defaults(func=cmd_html)

    d = sub.add_parser("today", help="その日の仕事だけ（期日超過は全件・棚卸しは既定3件）")
    d.add_argument("--quota", type=int, default=3, help="1日に棚卸しする件数（既定3）")
    d.set_defaults(func=cmd_today)

    a = p.parse_args(argv)
    if not getattr(a, "func", None):
        p.print_help()
        return 2
    if getattr(a, "limit", None) == 0:
        a.limit = None
    return a.func(a)


if __name__ == "__main__":
    # ★未捕捉の例外を 1 にしない★ 1 は「やることがある」の意味で、前段が claude を起こす合図。
    #   壊れているときは 2（読めない）として起こさない（Codex🔴 2026-11-15）。
    try:
        sys.exit(main())
    except Busy as e:
        sys.stderr.write("⚠️ %s\n" % e)
        sys.exit(3)
    except Exception as e:                                  # noqa: BLE001
        sys.stderr.write("⚠️ 想定外のエラー: %s: %s\n" % (type(e).__name__, e))
        sys.exit(2)
