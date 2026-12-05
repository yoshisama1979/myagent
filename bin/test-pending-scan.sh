#!/usr/bin/env bash
# 判断待ちの棚卸し（bin/pending-scan.py）の回帰テスト。
#
# 契機＝2026-08-27 社長ご指示「仕分けをするためのエージェントを作って」。
# ここで固定するのは、作っている最中に実際に踏んだ穴：
#   ・状態の列位置を「2列目」と決め打ったら yoshida が 12件中1件・rally が 11件中0件しか
#     取れず、**それでも「35件」と平然と報告できてしまった**（黙って少なく数える＝最悪の壊れ方）
#   ・台帳には取引先名・案件の実体が入る＝状態ファイルに本文を写すと漏れる面が増える
#   ・所有者が閉じた項目を「まだ open」と言い続けない／閉じ切れていない項目を gone のままにしない
# ネットワークには出ない。本番の data/ にも site/ にも書かない。
#
# 触ったら必ず流すこと：bash bin/test-pending-scan.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ -f "$PROJ/bin/pending-scan.py" ] || { echo "❌ 起動位置がおかしい: $PROJ" >&2; exit 2; }

python3 - "$PROJ" <<'PYEOF'
import importlib.util, io, json, sys, tempfile
from pathlib import Path

proj = Path(sys.argv[1])
spec = importlib.util.spec_from_file_location("ps", proj / "bin/pending-scan.py")
ps = importlib.util.module_from_spec(spec); spec.loader.exec_module(ps)
_REAL_SOURCES = ps.sources   # 以降のテストは sources を差し替えるので、本物を控える

P = N = 0
def ok(m, d=""):        # d は無視（`(ok if c else ng)(m, 詳細)` の書き方を安全にするため）
    global P; P += 1; print(f"  ✅ {m}")
def ng(m, d=""):
    global N; N += 1; print(f"  ❌ {m}")
    if d: print(f"      → {d}")

# 本番のツリーには一切書かない（testing.md §6-1）
T = Path(tempfile.mkdtemp())
ps.PROJ = T
ps.STATE_DIR = T / "state"
ps.STATE_FILE = ps.STATE_DIR / "state.json"
ps.LOCK_FILE = ps.STATE_DIR / ".scan.lock"
for p in (ps.STATE_DIR, ps.STATE_FILE, ps.LOCK_FILE):
    if not str(p).startswith(str(T)):
        print(f"❌ テストの書き先が一時ディレクトリの外: {p}", file=sys.stderr); sys.exit(2)

# 架空の取引先名（実名を git 追跡ファイルへ出さない）
CLIENT = "ゼータ商事様"

print("=== 印の列位置に依存しない（2026-08-27 の実害＝12件中1件しか取れなかった）===")
html = """<table>
<tr><th>R</th><th>内容</th><th>状態</th><th>備考</th></tr>
<tr><td>R-Y31</td><td>%s の記事名の表記</td><td>🔔 要回答</td><td>-</td></tr>
<tr><td>R-R29</td><td>配管修理</td><td>🟡</td><td>🔔 要回答（社長）</td></tr>
<tr><td>🔔 要回答</td><td>この列は凡例です</td><td>-</td><td>-</td></tr>
<tr><td>凡例</td><td>🔔 は要回答の印です（例: R-999 を参照）</td><td>-</td><td>-</td></tr>
<tr><td>R-J12</td><td>終わったもの</td><td>✅ 完了</td><td>-</td></tr>
<tr><td>R-F02</td><td>解錠済み</td><td>✅ AI即応（🔔→✅）</td><td>-</td></tr>
<tr><td>R-F09</td><td>まだ待ち</td><td>🔔 要回答（前は✅だった）</td><td>-</td></tr>
</table>""" % CLIENT
f = T / "board.html"; f.write_text(html, encoding="utf-8")
got = ps.extract(f, "html_table")
ids = sorted(g["id"] for g in got)
(ok if ids == ["R-F09", "R-R29", "R-Y31"] else ng)(f"3列目でも4列目でも印を拾う（{ids}）")
# ★台帳は「🔔→✅」と解錠の履歴を同じセルに残す。印だけを見ると解決済みを判断待ちに数える
#   （実測 2026-08-27＝R-F02 は 08-21 に解決していた）。過少計上と同じく、水増しも社長を誤らせる。
(ok if "R-F02" not in ids else ng)(f"★「🔔→✅」＝解錠済みの履歴を判断待ちに数えない（{ids}）")
(ok if "R-F09" in ids else ng)("本文に✅の語があっても、状態が🔔なら判断待ちのまま残す")
(ok if "R-J12" not in ids else ng)("印の無い行（完了）は項目にしない")
(ok if not any(g["id"].startswith("🔔") for g in got) else ng)(
    "先頭セルに ID が無い凡例行を項目にしない")
# ★掲示板は本文セルの中で他の ID を引用する（「R-999 を参照」）。
#   行全体から ID を拾うと、その引用が独立した項目に化けて件数が水増しされる。
(ok if "R-999" not in ids else ng)(
    f"★本文セルの中で引用された ID を項目に化けさせない（{ids}）")
st = next((g["status"] for g in got if g["id"] == "R-R29"), "")
(ok if "🔔" in st else ng)(f"状態として拾うのは印のあるセル（列位置が違っても）（{st[:20]}）")

md = "\n".join([
    "| R | 状態 | 内容 |",
    "|---|---|---|",
    f"| R-014c | 🔔要回答 | {CLIENT} の件 |",
    "| R-036 | ✅クローズ済 | - |",
    "| 評価軸 | 高得点 | 凡例の行 |",
])
(T / "led.md").write_text(md, encoding="utf-8")
g2 = ps.extract(T / "led.md", "md_table")
ids2 = sorted(x["id"] for x in g2)
(ok if ids2 == ["R-014c"] else ng)(f"Markdown 表でも同じ判定（{ids2}）")

print("\n=== 取りこぼしを黙らせない（silent cap を作らない）===")
src = [("t", f, "html_table"), ("t", T / "led.md", "md_table")]
ps.sources = lambda: src
gap = ps.coverage_gap()
(ok if gap else ng)("表の行にならない印が残っていれば必ず報告する")
tot_left = sum(m - g for _, _, m, g in gap)
(ok if tot_left >= 1 else ng)(f"取りこぼし件数を数えている（残り {tot_left}）")

print("\n=== 状態ファイルに本文を持たない（取引先名を写さない）===")
ps.cmd_scan(quiet=True)
raw = ps.STATE_FILE.read_text(encoding="utf-8")
(ok if CLIENT not in raw else ng)("★台帳の本文（取引先名）が状態ファイルに写っていない")
recs = json.loads(raw)["items"]
extra = {k for r in recs.values() for k in r} - {
    "lane", "id", "src", "line", "first_seen", "last_seen", "status",
    "asked_at", "decided_at", "decision", "note_ref", "gone_at"}
(ok if not extra else ng)(f"状態に持つのは ID・置き場・日付だけ（余分なキー {extra or 'なし'}）")

print("\n=== 閉じたものを追い続けない／閉じ切れていないものを見失わない ===")
before = len(recs)
(ok if before == 4 else ng)(f"2ソースから4件を集める（{before}）")
# 行ごと消す＝所有モードが閉じてアーカイブへ移した状態。
# （ID を書き換えるだけでは R-Y31 が部分一致で残る＝テストとして無効になる。実際に踏んだ）
f.write_text("\n".join(l for l in html.split("\n") if "R-Y31" not in l), encoding="utf-8")
ps.cmd_scan(quiet=True)
recs = json.loads(ps.STATE_FILE.read_text(encoding="utf-8"))["items"]
(ok if recs["t|R-Y31"]["status"] == "gone" else ng)(
    f"ソースから消えたら gone（{recs['t|R-Y31']['status']}）＝所有モードが閉じたと見なす")
f.write_text(html, encoding="utf-8")
ps.cmd_scan(quiet=True)
recs = json.loads(ps.STATE_FILE.read_text(encoding="utf-8"))["items"]
(ok if recs["t|R-Y31"]["status"] == "open" else ng)(
    "★また現れたら open に戻す（閉じ切れていない項目を gone のまま見失わない）")
(ok if "gone_at" not in recs["t|R-Y31"] else ng)("open に戻したら gone の日付を消す")

print("\n=== 決定の記録 ===")
ps.cmd_decide("t|R-Y31", "president", "from-president.md へ記載")
recs = json.loads(ps.STATE_FILE.read_text(encoding="utf-8"))["items"]
(ok if recs["t|R-Y31"]["decision"] == "president" else ng)("決定の種別を記録する")
bad = 0
try:
    ps.cmd_decide("t|R-Y31", "適当な種別", None)
except SystemExit:
    bad = 1
(ok if bad else ng)("★決定の種別は決め打ちの3種類だけ（自由記述を許すと分類が崩れる）")
bad = 0
try:
    ps.cmd_decide("t|R-Y31", "president", "あ" * 200)
except SystemExit:
    bad = 1
(ok if bad else ng)("★note に本文を写せない（状態ファイルへの内容流出を止める）")
bad = 0
try:
    ps.cmd_decide("t|存在しない", "president", None)
except SystemExit:
    bad = 1
(ok if bad else ng)("無いキーには決定を書けない")

print("\n=== 壊れた状態を勝手に初期化しない ===")
ps.STATE_FILE.write_text("{壊れている", encoding="utf-8")
bad = 0
try:
    ps.load_state()
except SystemExit:
    bad = 1
(ok if bad else ng)("★壊れた state.json は非0終了（黙って作り直すと決定の履歴が消える）")
ps.STATE_FILE.write_text('{"v":1,"items":[]}', encoding="utf-8")
bad = 0
try:
    ps.load_state()
except SystemExit:
    bad = 1
(ok if bad else ng)("items が辞書でなければ止まる")

print("\n=== 在庫上限（2026-08-27 社長決定＝15件・新規起票だけ止める）===")
# 社長のお言葉＝「一定数貯まれば止める…上がった問題を対応仕分けできたら、その分新しく回していく」。
# AI は作る側の速度で走り、社長は捌く側の速度でしか走れない＝上限が無ければ差は必ず開く。
import io as _io2
def wip_rc(items):
    """items = {キー: 状態} を state.json に流し込んで wip の終了コードを取る"""
    st = {"v": 1, "items": {k: {"lane": "L", "id": k, "src": "x", "line": 1,
                                "first_seen": "2026-08-27", "last_seen": "2026-08-27",
                                "status": v} for k, v in items.items()}}
    ps.STATE_FILE.write_text(json.dumps(st, ensure_ascii=False), encoding="utf-8")
    ps.sources = lambda: []          # 走査で上書きさせない
    ps.cmd_scan = lambda quiet=True: ps.load_state()
    import contextlib
    with contextlib.redirect_stdout(_io2.StringIO()):
        return ps.cmd_wip("L")

_scan_backup, _src_backup = ps.cmd_scan, ps.sources
L = ps.WIP_LIMIT
(ok if L == 15 else ng)(f"上限は社長が決めた15件（{L}）")
(ok if wip_rc({f"k{i}": "open" for i in range(L - 1)}) == 0 else ng)(
    f"上限の1件手前では止めない（{L-1}件）")
(ok if wip_rc({f"k{i}": "open" for i in range(L)}) == 1 else ng)(
    f"★上限ちょうどで止める（{L}件）＝「以上」で判定（境界で1件すり抜けない）")
(ok if wip_rc({f"k{i}": "asked" for i in range(L)}) == 1 else ng)(
    "★社長に提示済み（asked）も在庫に数える＝提示しただけで枠が空くと上限が意味を失う")
(ok if wip_rc({f"k{i}": "decided" for i in range(L)}) == 0 else ng)(
    "★決定済みは在庫に数えない（社長の手を離れた＝所有モードの作業）")
(ok if wip_rc({f"k{i}": "gone" for i in range(L)}) == 0 else ng)(
    "閉じた項目は在庫に数えない")
ps.cmd_scan, ps.sources = _scan_backup, _src_backup

src_txt2 = (proj / "bin/pending-scan.py").read_text(encoding="utf-8")
(ok if "分析" in src_txt2.split("WIP_LIMIT")[0][-600:] else ng)(
    "★止めるのは新規起票だけで分析は止めない、と根拠が実装に書いてある"
    "（2026-07 の社長ご指示と両立させるため）")

print("\n=== 門番の視野（O-057・2026-09-01 社長承認）===")
# 契機＝門番が「✅ 8/15 起票可」と言えてしまうが、実際には表の行しか数えていない。
# 数えた分だけの安全は安全ではない＝「数の外」を判定と同じ画面に必ず出す。
_scan_backup2, _src_backup2 = ps.cmd_scan, ps.sources
blind_md = T / "coverage.md"
blind_md.write_text(
    "| ID | 状態 |\n|---|---|\n| R-B01 | 🔔 要回答 |\n\n"
    "- 🔔 箇条書きに埋まった印（表の行ではない）\n"
    "地の文にも 🔔 が1つ。\n", encoding="utf-8")
ps.sources = lambda: [("L", blind_md, "md_table")]
ps.cmd_scan = _scan_backup2
import contextlib as _ctx
_buf = _io2.StringIO()
with _ctx.redirect_stdout(_buf):
    _rc = ps.cmd_wip()
_out = _buf.getvalue()
(ok if "数の外 2件" in _out else ng)(
    "★数えた1件の横に「数の外2件」を出す（表の行だけを数えている事実を判定と同じ行に出す）", _out)
(ok if "起票可" in _out and "証拠にはなりません" in _out else ng)(
    "★「✅ 起票可」に「在庫が少ない証拠にはならない」と明記する（見かけの安全を作らない）", _out)
(ok if _rc == 0 else ng)("見える化を足しても止める/止めないの判定は変えない（挙動不変）", str(_rc))
# 死角しかないレーンを一覧から黙って落とさない
blind_only = T / "narr.md"
blind_only.write_text("- 🔔 表の外だけにある印\n", encoding="utf-8")
ps.sources = lambda: [("Z", blind_only, "md_table")]
_buf = _io2.StringIO()
with _ctx.redirect_stdout(_buf):
    ps.cmd_wip()
(ok if "Z:" in _buf.getvalue() else ng)(
    "★数えた件数が0でも死角のあるレーンは行に出す（黙って一覧から消さない）", _buf.getvalue())

# 死角の数え方＝行単位・解決済みは除く（2026-09-02 Codexレビュー 🔴2件の再発防止）
dup_md = T / "dup.md"
dup_md.write_text(
    "| ID | 状態 |\n|---|---|\n| R-D01 | 🔔 要回答 |\n\n"
    "- 🔔 ひとつの行に 🔔 が2個ある（項目としては1件）\n"
    "- 🔔→✅ 解決済みの履歴表記（在庫ではない）\n", encoding="utf-8")
ps.sources = lambda: [("D", dup_md, "md_table")]
_buf = _io2.StringIO()
with _ctx.redirect_stdout(_buf):
    ps.cmd_wip()
_o = _buf.getvalue()
(ok if "数の外 1件" in _o else ng)(
    "★死角は行単位で数える＝1行に🔔が2個でも1件（印の出現回数で数えると水増しになる）", _o)
(ok if "数の外 2件" not in _o else ng)(
    "★解決済みの「🔔→✅」を在庫に数えない（extract は除外するのに marks に残っていた）", _o)

# 地の文（NARRATIVE）も判断待ちだけを数える＝全ID数を混ぜない
narr_html = T / "board.html"
narr_html.write_text(
    "<p>O-001 は解決済みの過去記録。O-002 も昔の話。</p>\n"
    "<p>🔔 O-003 だけが判断待ち。</p>\n", encoding="utf-8")
_nar_backup = ps.NARRATIVE
ps.NARRATIVE = [("brd", narr_html, __import__("re").compile(r"O-\d{3}"))]
_got = ps.narrative_counts()
(ok if _got and _got[0][2] == 1 else ng)(
    "★地の文は🔔のある行のIDだけ数える（全ID数を『数の外』に足すと単位が混ざる）", str(_got))
ps.NARRATIVE = _nar_backup

ps.cmd_scan, ps.sources = _scan_backup2, _src_backup2

print("\n=== 他モードの台帳を横から書き換えない（所有者が閉じる）===")
src_txt = (proj / "bin/pending-scan.py").read_text(encoding="utf-8")
bad = [w for w in ("write_text(", ".unlink(", "os.remove", "shutil.")
       if w in src_txt.split("def save_state")[0] + src_txt.split("def cmd_verify")[-1]]
(ok if "from-president" in src_txt else ng)("回答の返し先が from-president.md だと明記されている")
w = [ln for ln in src_txt.split("\n") if "write_text" in ln and "STATE" not in ln and "tmp" not in ln]
(ok if not w else ng)(f"状態ファイル以外へ書き込まない（{w[:1] or 'なし'}）")

print("\n=== skill-kaizen（🔔 を使わない置き場・2026-09-12 追加）===")
K = T / "data/hp-improve"; K.mkdir(parents=True, exist_ok=True)
(K / "skill-kaizen.md").write_text(
    "# 台帳\n\n"
    "### K-001 — あ\n本文だけ（採否なし）\n\n"
    "### K-002 — い\nステータス: ✅反映済み(2026-01-01)\n\n"
    "### K-003 — う\nステータス: ❌却下\n\n"
    "### K-partner-702（partner Cycle 178）え\n本文だけ\n\n"
    "### 📦 退避分の索引\nK-900 K-901 は archive へ\n\n"
    "### K-001 — あ（同じ番号が再び使われている）\n本文だけ\n",
    encoding="utf-8")
got = ps.extract(K / "skill-kaizen.md", "kaizen_entry")
ids = [g["id"] for g in got]
(ok if ids == ["K-001", "K-partner-702", "K-001"] else ng)(
    "採否が付いていない見出しだけを拾う（反映済み・却下は除く）", ids)
(ok if "K-partner-702" in ids else ng)("接頭辞つきの ID（K-partner-702）も拾える")
(ok if not any(i.startswith("K-9") for i in ids) else ng)(
    "見出しでない行の中の ID（索引に並ぶ K-900 等）は項目にしない", ids)
(ok if all("本文" not in g["head"] for g in got) else ng)("本文を head に持ち込まない（§6 秘密の扱い）")

print("\n=== 同じ ID が複数の項目に使われていたら黙って寄せない ===")
_src3 = ps.sources
ps.sources = lambda: [("skill-kaizen", K / "skill-kaizen.md", "kaizen_entry")]
dup = ps.duplicate_ids()
(ok if dup and dup[0][2] == 3 and dup[0][3] == 2 and dup[0][4] == 1 else ng)(
    "項目3 / 異なるID2 / 重複1種 を申告する", dup)
(K / "skill-kaizen.md").write_text("### K-010 — か\n本文\n", encoding="utf-8")
(ok if not ps.duplicate_ids() else ng)("重複が無ければ何も言わない（鳴りっぱなしにしない）")
ps.sources = _src3

print("\n=== 収集対象に skill-kaizen が入っている ===")
src_txt2 = (proj / "bin/pending-scan.py").read_text(encoding="utf-8")
(ok if "skill-kaizen" in src_txt2.split("def sources")[1].split("def ")[0] else ng)(
    "sources() が skill-kaizen を含む")
(ok if "duplicate_ids" in src_txt2.split("def cmd_stats")[1] else ng)(
    "stats が重複IDを報告する（呼ばれない検査を作らない）")

print("\n=== overseer の 🔔ボックス（2026-09-13 追加・地の文から項目へ）===")
O = T / "site/overseer"; O.mkdir(parents=True, exist_ok=True)
def board(items, mark="🔔 社長の判断・対応待ち", tail='</div>'):
    lis = "\n".join(f"<li>{x}</li>" for x in items)
    return (f'<html><body><!-- ===== {mark}（未処理だけ） ===== -->\n'
            f'<div class="border-2"><h2>{mark}</h2><ul>\n{lis}\n</ul>{tail}\n'
            f'<div class="cycle"><h2>サイクルログ</h2><ul><li>O-999 これは別の節</li></ul></div>'
            '</body></html>')
(O / "index.html").write_text(board([
    "🔴 <strong>O-081</strong>（便が27日滞留／ご判断は…）：O-056 と同じ系統です",
    "🟡 <strong>O-082</strong>（レーンが止まっています）",
    "🔵 O-067 の実測更新（新規番号は起こしません）：…",
    "🔵 O-067 の実測更新（同じ番号の再掲）：…",
    "先頭に番号が無い項目です（人が読む）",
]), encoding="utf-8")
ps.PARSE_WARN.clear()
got = ps.extract(O / "index.html", "overseer_box")
ids = [g["id"] for g in got]
(ok if ids == ["O-081", "O-082", "O-067"] else ng)(
    "先頭の O番号を主題として拾い、本文中の参照（O-056）は拾わない", ids)
(ok if "O-999" not in ids else ng)("🔔ボックスの外（サイクルログ）を混ぜない", ids)
(ok if len(ids) == len(set(ids)) else ng)("同じ番号の再掲（実測更新）は1件にする", ids)
(ok if any("先頭に O番号が無い項目が 1 件" in w for w in ps.PARSE_WARN) else ng)(
    "先頭に番号が無い項目を黙って捨てず申告する", ps.PARSE_WARN)

ps.PARSE_WARN.clear()
(O / "index.html").write_text(board(["🔴 O-001（あ）", "🔴 O-002（い）"], mark="別の見出し"), encoding="utf-8")
(ok if ps.extract(O / "index.html", "overseer_box") == [] and ps.PARSE_WARN else ng)(
    "ボックスが見つからないときは 0件と読まずに申告する", ps.PARSE_WARN)

ps.PARSE_WARN.clear()
# ★入れ子の div があっても最後の項目まで届く（最初の </div> で切ると静かに少なく数える）
nested = ('<html><body><!-- ===== 🔔 社長の判断・対応待ち（未処理だけ） ===== -->\n'
          '<div class="box"><h2>🔔 社長の判断・対応待ち</h2><ul>\n'
          '<li>🔴 O-001（あ）<div class="note">補足</div></li>\n'
          '<li>🔴 O-002（い）</li>\n<li>🔴 O-003（う）</li>\n</ul></div></body></html>')
(O / "index.html").write_text(nested, encoding="utf-8")
got2 = [g["id"] for g in ps.extract(O / "index.html", "overseer_box")]
(ok if got2 == ["O-001", "O-002", "O-003"] else ng)(
    "項目の中に <div> があっても最後まで読む（深さで閉じる）", got2)

print("\n=== ★統括レーンは 🙋 の付いたものだけを社長の山に積む（2026-09-24 社長ご承認・便 aca6d1）===")
# なぜ：レーンによって同じ印の意味が違う。統括の 🔴🟡🟢＝**緊急度**／カイゼンの 🙋＝**社長判断の要否**。
# 道具が1つの意味だと思って数えた結果、統括が自分で「🟢 判断不要・報告のみ」と書いたカードまで
# 社長の山に積まれていた（実測 2026-09-24＝未決52件のうち47件）。
# ★この絞り込みは「統括が 🙋 を付けること」に依存している★＝付け忘れた日に黙って消えると
#   二度と上がってこない。だから件数と 🔴 の名指しを**出力に出すこと**も固定する。
(O / "index.html").write_text(board([
    "🙋要・社長判断 🟡 <strong>O-201</strong>（文面を1箇所にまとめてよいか）",
    "🟢 <strong>O-202</strong>（🆕判断不要・報告のみ）",
    "🔴 <strong>O-203</strong>（ご判断は「直すか」だけ）",
    "🟡 <strong>O-204</strong>（" + "あ" * 200 + "／🙋要・社長判断＝印が後ろに付いた形）",
]), encoding="utf-8")
ps.PARSE_WARN.clear()
got5 = {g["id"]: g.get("hand") for g in ps.extract(O / "index.html", "overseer_box")}
(ok if got5.get("O-201") is True else ng)("★🙋 付きは社長の判断待ちに入る", got5)
(ok if got5.get("O-202") is False else ng)("★🟢 判断不要のカードは入らない", got5)
(ok if got5.get("O-203") is False else ng)("★🔴 でも 🙋 が無ければ入らない（🔴 は緊急度＝別の軸）", got5)
(ok if got5.get("O-204") is True else ng)(
    "🙋 が本文の後ろ（160字より後）にあっても拾う＝頭だけ見て落とさない", got5)

# ---- 走査に通したときの出入り（open ↔ noted）。他レーンの数え方は変えない
ps.sources = lambda: [("overseer", O / "index.html", "overseer_box"),
                      ("t", T / "led.md", "md_table")]
ps._KIND_CACHE = None
if ps.STATE_FILE.exists():
    ps.STATE_FILE.unlink()
_b5 = _io2.StringIO()
with _ctx.redirect_stdout(_b5):
    ps.cmd_scan()
out5 = _b5.getvalue()
recs5 = json.loads(ps.STATE_FILE.read_text(encoding="utf-8"))["items"]
(ok if recs5["overseer|O-201"]["status"] == "open" else ng)(
    "🙋 付きは open", recs5["overseer|O-201"]["status"])
(ok if recs5["overseer|O-202"]["status"] == "noted" else ng)(
    "★🙋 なしは noted＝状態には残す（社長の山に積まないのと、見失うのは違う）",
    recs5["overseer|O-202"]["status"])
(ok if recs5["overseer|O-203"]["status"] == "noted" else ng)(
    "★🔴 でも 🙋 なしは noted", recs5["overseer|O-203"]["status"])
_ov_open = [k for k, r in recs5.items() if r["lane"] == "overseer" and r["status"] == "open"]
(ok if sorted(_ov_open) == ["overseer|O-201", "overseer|O-204"] else ng)(
    "統括レーンの社長の判断待ちは 🙋 付き2件だけ（🔔ボックスの4件と数えない）", _ov_open)
(ok if "🙋なし 2件" in out5 else ng)("★🙋なし の件数を必ず出す（黙って絞らない）", out5.strip()[:240])
(ok if "O-203" in out5 else ng)(
    "★🔴 なのに 🙋 が無いものは ID で名指しする（付け忘れを見えるようにする）", out5.strip()[:320])
(ok if recs5["t|R-014c"]["status"] == "open" else ng)(
    "★🙋 を持たないレーンは従来どおり open（統括以外の数え方を変えない）",
    recs5["t|R-014c"]["status"])
(ok if "hand" not in recs5["overseer|O-201"] else ng)(
    "🙋 の有無は状態ファイルに持たない（毎回ソースから読み直す＝§6 の方針）",
    list(recs5["overseer|O-201"]))

# ---- 後から 🙋 が付いたら戻る／社長にお出しした件・決めた件は 🙋 で動かさない
ps.cmd_ask(["overseer|O-202"])
ps.cmd_decide("overseer|O-203", "ai-close", "dev が直す")
ps.cmd_scan(quiet=True)
recs5 = json.loads(ps.STATE_FILE.read_text(encoding="utf-8"))["items"]
(ok if recs5["overseer|O-202"]["status"] == "asked" else ng)(
    "★社長へお出しした件（asked）は 🙋 が無くても降ろさない（お答えの行き先を消さない）",
    recs5["overseer|O-202"]["status"])
(ok if recs5["overseer|O-203"]["status"] == "decided" else ng)(
    "★決めた件（decided）も 🙋 の有無で動かさない", recs5["overseer|O-203"]["status"])
(O / "index.html").write_text(board([
    "🙋要・社長判断 🟡 <strong>O-201</strong>（据え置き）",
    "🙋要・社長判断 🟢 <strong>O-205</strong>（最初は 🙋 なしだったが後から付けた）",
]), encoding="utf-8")
ps.cmd_scan(quiet=True)
recs5 = json.loads(ps.STATE_FILE.read_text(encoding="utf-8"))["items"]
(ok if recs5["overseer|O-205"]["status"] == "open" else ng)(
    "後から 🙋 が付いたカードは open になる", recs5["overseer|O-205"]["status"])
# ★この文面に 🙋 の字を入れてはいけない★＝判定は本文のどこにある 🙋 も拾う（下の項目で固定）。
# 「🙋 を外した」と書いたら外れていないのと同じで、2026-11-23 に実際にこれで1項目が落ちた。
(O / "index.html").write_text(board(["🟢 <strong>O-205</strong>（印を外した）"]), encoding="utf-8")
ps.cmd_scan(quiet=True)
recs5 = json.loads(ps.STATE_FILE.read_text(encoding="utf-8"))["items"]
(ok if recs5["overseer|O-205"]["status"] == "noted" else ng)(
    "🙋 を外したら noted に戻る（open ↔ noted は往復する）", recs5["overseer|O-205"]["status"])
# ★ここで必ず「noted の状態から 🙋 を付け直す」順序を通す★
#   直前の「後から 🙋 が付いた」は O-205 が**新規**だったので、作成時に open になる経路しか
#   通っていなかった＝`noted → open` の復帰を壊す変異が素通りした（2026-11-23 の変異テストで実測）。
(O / "index.html").write_text(board([
    "🙋要・社長判断 🟢 <strong>O-205</strong>（noted だったものに印を付け直した）",
]), encoding="utf-8")
ps.cmd_scan(quiet=True)
recs5 = json.loads(ps.STATE_FILE.read_text(encoding="utf-8"))["items"]
(ok if recs5["overseer|O-205"]["status"] == "open" else ng)(
    "★noted のカードに 🙋 を付け直したら open に戻る（統括の付け忘れが直ったら山へ戻す）",
    recs5["overseer|O-205"]["status"])

# ---- 件数の表に列として出す（隠れ列にしない）
_b6 = _io2.StringIO()
with _ctx.redirect_stdout(_b6):
    ps.cmd_stats()
out6 = _b6.getvalue()
(ok if "🙋なし" in out6 and "AI仕分け待ち" in out6 else ng)("stats に AI仕分け待ち（🙋なし）の列が出る（黙って見えない箱に溜めない）", out6[:200])

# ★🙋 は本文のどこにあっても拾う（狭く取って取りこぼす方が危ない）★
#   実際の掲示板は行頭にも文中にも置いていて書き方が揺れている。取りこぼすと社長の山から
#   静かに消える／余計に積む誤りは社長の目に付く＝誤りを安全な向きへ倒す。
(O / "index.html").write_text(board([
    "🟢 <strong>O-206</strong>（文中で 🙋要・社長判断 に触れている）",
    "🟢 <strong>O-207</strong>（印に一切触れていない）",
]), encoding="utf-8")
got7 = {g["id"]: g.get("hand") for g in ps.extract(O / "index.html", "overseer_box")}
(ok if got7.get("O-206") is True else ng)(
    "★本文の途中にある 🙋 も拾う（行頭だけ見ない＝実際の掲示板は両方の書き方がある）", got7)
(ok if got7.get("O-207") is False else ng)("印に触れていないカードは拾わない", got7)
ps.sources = _REAL_SOURCES; ps._KIND_CACHE = None

print("\n=== 収集対象に overseer が入り、NARRATIVE から外れている ===")
src3 = (proj / "bin/pending-scan.py").read_text(encoding="utf-8")
(ok if "overseer_box" in src3.split("def sources")[1].split("def ")[0] else ng)(
    "sources() が overseer を含む")
(ok if "PARSE_WARN" in src3.split("def cmd_stats")[1] else ng)(
    "stats が読み切れなかった置き場を報告する（呼ばれない検査を作らない）")

# ★置き場の読み方（kind）は sources() が正。呼ぶ側が拡張子から導き直すと、書式の違う置き場を
#   「拡張子が同じ別の書式」で読んで 0件を返し、生きている項目が「閉じられた可能性」に化ける。
#   実測 2026-09-23＝`list --lane overseer` が 60件中 55件を「ソースから読めませんでした」と出した
#   （掲示板の kind は overseer_box なのに、拡張子だけ見て html_table で読んでいた）。
#   ＝検知は動いているのに届かない型。bin/kaizen.py の sources_in と同じ直し方。
_stub_sources = ps.sources
ps.sources = _REAL_SOURCES   # ★この節は「kind は sources() が決める」契約を見る＝差し替えた偽物では見えない
ps._KIND_CACHE = None        # 置き場は試験の途中で増える＝作る前に引いた写しを持ち越さない
(ok if ps.kind_of(O / "index.html") == "overseer_box" else ng)(
    "統括掲示板の読み方は sources() から引く（拡張子から導き直さない）", ps.kind_of(O / "index.html"))
(ok if ps.kind_of(T / "site/hp-analysis/ycom/index.html") == "html_table" else ng)(
    "表形式の掲示板はこれまでどおり html_table")
(ok if ps.kind_of(T / "data/どこにも無い.md") == "md_table" else ng)(
    "sources() に無い置き場は従来どおり拡張子で決める（後方互換）")
ps._KIND_CACHE = None
# `list` が本文を出せる（0件を「閉じられた可能性」と言わない）ことを端から端まで見る
(O / "index.html").write_text(
    '<h2>🔔 社長の判断・対応待ち</h2><div class="box"><ul>'
    '<li><strong>🔴 O-777（生きている項目）</strong>：本文が読めること</li>'
    '</ul></div>', encoding="utf-8")
ps._KIND_CACHE = None
ps.save_state({"items": {"overseer|O-777": {"lane": "overseer", "id": "O-777", "status": "open",
               "src": "site/overseer/index.html", "line": 1, "first_seen": ps.today()}}})
buf = io.StringIO(); _so = sys.stdout; sys.stdout = buf
try:
    ps.cmd_list(lane="overseer")
finally:
    sys.stdout = _so
out_l = buf.getvalue()
(ok if "読めませんでした" not in out_l else ng)(
    "生きている項目を「閉じられた可能性」と言わない", out_l.strip()[:120])
(ok if "本文が読めること" in out_l else ng)("list が掲示板の本文を出す", out_l.strip()[:120])
ps.sources = _stub_sources; ps._KIND_CACHE = None

print("\n=== skill-kaizen の見出しは ## も ### も1項目（2026-09-14 triage 依頼・O-035 と同型の3回目）===")
(K / "skill-kaizen.md").write_text(
    "# 台帳\n\n## エントリ形式\n\n```\n### K-NNN — 見本（数えない）\n```\n\n"
    "### 📦 退避分の索引（K番号で grep）\n\n"
    "### K-101 — あ\n本文\n\n"
    "## K-102 — い（9月以降の書式ずれ）\n本文\n\n"
    "### K-103 — う\n本文\n", encoding="utf-8")
got4 = [g["id"] for g in ps.extract(K / "skill-kaizen.md", "kaizen_entry")]
(ok if got4 == ["K-101", "K-102", "K-103"] else ng)("## K-NNN も1項目として数える（直前の ### に飲み込ませない）", got4)
(ok if "K-NNN" not in got4 else ng)("コードブロック内の見本（K-NNN）は項目にしない", got4)
src4 = (proj / "bin/pending-scan.py").read_text(encoding="utf-8")
(ok if "kaizen.py" in src4 else ng)("skill-kaizen の見出し解釈は bin/kaizen.py に1本化（パーサを2つ持たない）")

print("\n=== skill-kaizen も 2つの山に分ける＝社長の判断待ち（印つき）／AI仕分け待ち（2026-12-05 社長ご回答・便 834464／353ade）===")
# ★説明文に判定対象の絵文字を書かない★（2026-11-23 の学び＝文面の字で「付けた」ことになってしまう）
HM = ps.HAND_MARK
def kz_write(*blocks):
    (K / "skill-kaizen.md").write_text("# 台帳\n\n" + "\n\n".join(blocks) + "\n", encoding="utf-8")
kz_write("### K-301 — 見出しに印 " + HM + "要・社長判断\n本文",
         "### K-302 — 本文に印\n- 経緯\n- " + HM + "要・社長判断｜理由",
         "### K-303 — 印なし\n本文だけ",
         "### K-304 — 印つきだが採否済み " + HM + "\nステータス: ✅反映済み(2026-01-01)",
         "### K-305 — 印なし（次の項目に印がある）\n本文だけ",
         "### K-306 — 印あり\n" + HM + " 本文")
gk = {g["id"]: g for g in ps.extract(K / "skill-kaizen.md", "kaizen_entry")}
(ok if gk["K-301"]["hand"] is True else ng)("見出しに印があれば社長の判断待ち", gk["K-301"])
(ok if gk["K-302"]["hand"] is True else ng)("★本文にしか印が無くても社長の判断待ち（見出しだけ見ると大半を落とす）", gk["K-302"])
(ok if gk["K-303"]["hand"] is False else ng)("印が無ければ AI仕分け待ち", gk["K-303"])
(ok if "K-304" not in gk else ng)("採否済みは印があっても判断待ちに数えない", list(gk))
(ok if gk["K-305"]["hand"] is False else ng)("★次の項目の印を自分のものにしない（範囲は次の見出しの手前まで）", gk["K-305"])

ps.sources = lambda: [("skill-kaizen", K / "skill-kaizen.md", "kaizen_entry")]
_bk = _io2.StringIO()
with _ctx.redirect_stdout(_bk):
    ps.cmd_scan()
outk = _bk.getvalue()
rk = json.loads(ps.STATE_FILE.read_text(encoding="utf-8"))["items"]
(ok if rk["skill-kaizen|K-301"]["status"] == "open" and rk["skill-kaizen|K-302"]["status"] == "open" else ng)(
    "印つきは open（社長の山）", [rk["skill-kaizen|K-301"]["status"], rk["skill-kaizen|K-302"]["status"]])
(ok if rk["skill-kaizen|K-303"]["status"] == "noted" else ng)(
    "★印なしは noted で状態に残る（消さない＝triage が仕分ける）", rk["skill-kaizen|K-303"]["status"])
(ok if "skill-kaizen 2件" in outk else ng)("★走査のたびに、積まなかった件数をレーン名つきで言う", outk[-300:])
(ok if "消えていません" in outk else ng)("積まなかった分が残っていることを言う", outk[-300:])

_bk2 = _io2.StringIO()
with _ctx.redirect_stdout(_bk2):
    ps.cmd_stats()
outk2 = _bk2.getvalue()
rowk = [l for l in outk2.split("\n") if l.strip().startswith("skill-kaizen")]
(ok if rowk and rowk[0].split()[1] == "3" and rowk[0].split()[4] == "2" else ng)(
    "★stats の skill-kaizen の行＝社長の判断待ち3・AI仕分け待ち2 を別々の列に出す", rowk)
(ok if "AI仕分け待ち" in outk2 and "社長の判断待ち" in outk2 else ng)("stats が2つの山の名前を言う", outk2[:200])

_bk3 = _io2.StringIO()
with _ctx.redirect_stdout(_bk3):
    ps.cmd_list(lane="skill-kaizen", status="noted")
(ok if "K-303" in _bk3.getvalue() and "K-301" not in _bk3.getvalue() else ng)(
    "★AI仕分け待ちは list --status noted で1件ずつ取り出せる", _bk3.getvalue()[:200])

# 往復：印を足したら山へ戻る／外したら降りる（新規作成の経路ではなく、既にある記録を動かす）
kz_write("### K-301 — 印を外した\n本文",
         "### K-303 — 後から印が付いた\n" + HM + " 本文")
ps.cmd_scan(quiet=True)
rk2 = json.loads(ps.STATE_FILE.read_text(encoding="utf-8"))["items"]
(ok if rk2["skill-kaizen|K-303"]["status"] == "open" else ng)("★noted に後から印が付いたら open へ戻る", rk2["skill-kaizen|K-303"]["status"])
(ok if rk2["skill-kaizen|K-301"]["status"] == "noted" else ng)("open から印が外れたら noted へ降りる", rk2["skill-kaizen|K-301"]["status"])
(ok if rk2["skill-kaizen|K-302"]["status"] == "gone" else ng)("台帳から消えた項目は gone（従来どおり）", rk2["skill-kaizen|K-302"]["status"])

# 提示済みは印の付け外しで動かさない
kz_write("### K-310 — 提示する\n" + HM + " 本文")
ps.cmd_scan(quiet=True); ps.cmd_ask(["skill-kaizen|K-310"])
kz_write("### K-310 — 提示後に印が外れた\n本文")
ps.cmd_scan(quiet=True)
rk3 = json.loads(ps.STATE_FILE.read_text(encoding="utf-8"))["items"]
(ok if rk3["skill-kaizen|K-310"]["status"] == "asked" else ng)("★社長にお出しした件は印が外れても asked のまま", rk3["skill-kaizen|K-310"]["status"])

# 同じ ID が2回＝どちらかに印があれば社長の山（後勝ちで静かに降ろさない）
kz_write("### K-320 — 1回目\n" + HM + " 本文", "### K-320 — 2回目（同じ番号）\n本文だけ")
g320 = ps.extract(K / "skill-kaizen.md", "kaizen_entry")
(ok if len(g320) == 2 and all(g["hand"] for g in g320) else ng)("★同じ ID のどちらかに印があれば両方 社長の判断待ち", g320)
ps.cmd_scan(quiet=True)
rk4 = json.loads(ps.STATE_FILE.read_text(encoding="utf-8"))["items"]
(ok if rk4["skill-kaizen|K-320"]["status"] == "open" else ng)("重複 ID でも open に残る", rk4["skill-kaizen|K-320"]["status"])

print(f"\n合計: 合格 {P} ／ 不合格 {N}")
sys.exit(1 if N else 0)
PYEOF
