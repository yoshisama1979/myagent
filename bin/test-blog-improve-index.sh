#!/usr/bin/env bash
# bin/blog-improve-index.py（ブログ既存記事の改善の一覧）の回帰テスト。
#
# 契機＝2026-11-28 社長ご指摘「変更された後の記事を読んだだけでは判断がしづらい」。
# ★壊れ方★ ①記録が読めないのに「0件」と出す ②記録の文字を HTML として解釈する
#   ③記録と差分ページが結び付かず、リンクの無い一覧になる ④状態を取り違える（反映済みと待ち）
# 架空の記事名だけを使う。本番の data/・site/ は読まない（--root で一時ディレクトリを見せる）。
#
# 触ったら必ず流すこと：bash bin/test-blog-improve-index.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$PROJ/bin/blog-improve-index.py"
[ -f "$SRC" ] || { echo "❌ blog-improve-index.py が無い" >&2; exit 2; }
P=0; N=0
ok() { P=$((P+1)); echo "  ✅ $1"; }
ng() { N=$((N+1)); echo "  ❌ $1"; [ $# -ge 2 ] && echo "      → $2"; }
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/data/blog-loop/demo" "$T/site/drafts/blog/demo/improve"
cat > "$T/data/blog-loop/demo/improve-log.md" <<'MD'
# 改善ログ（架空）
| 日付 | B-NNN | 元記事 | 改善版draft id | 状態 | 変更点の要点 |
|------|-------|--------|---------------|------|------------|
| 2026-06-24 | B-001 | 2082 / https://example.test/?p=2082（ロゴの話・publish） | **8315** | ✅本番反映済み（社長が手動で反映） | 題を直した **強調** と [リンク](https://example.test/x) |
| 2026-10-19 | **B-101＋B-102**（まとめて） | B-101＝1548・20／B-102＝3442（どれも2012年の記事） | **作成なし** | ✍️ローカル差分1本 完成 | 1行の追記 |
| 2026-11-16 | **B-133** | 5718 / https://example.test/?p=5718（安くの話） | **作成なし** | ✍️ローカル差分1本 完成 | <script>alert(1)</script> を含む変更点 & 記号 |
| 2026-11-20 | B-200 | 9000 / https://example.test/?p=9000（事実待ちの話） | なし | ⏳事実待ち | 確認中 |
| 2026-11-21 | B-300 | 77 / https://example.test/?p=77（作り直しの話） | なし | ✍️v2 | 版違い |
| これは壊れた行 |
MD
mk() { printf '<html><head><title>%s</title></head><body>%s</body></html>' "$2" "${3:-}" > "$T/site/drafts/blog/demo/improve/$1"; }
mk 2082-logo.html '【改善版・草案】B-001 ロゴの話（2082）｜blog-improve'
# ★題は「B-100〜B-104」★＝記録の B-101・B-102 が**範囲の途中**にしか居ない形にする。
#   題を B-101〜 にすると B-101 が字面で直接当たり、範囲を読まなくても結び付いてしまう
#   （2026-11-28 の変異テストで実際に素通りした）。
mk oldprice-ten-diff.html '【改善版ドラフト】B-100〜B-104 古い記事10本に1行｜blog-improve'
mk 5718-cheap-diff.html '【改善版ドラフト】B-133 p=5718 安く作ってもらうために｜1文を外す｜blog-improve' '<table><tr><th>狙い</th><td>買い手に見せたくない<b>1文</b>を外す</td></tr></table>'
mk 77-soft-v2.html '【改善版ドラフト v2】B-052 p=77 作成ソフト｜blog-improve'
mk 5718_body.html '本文の控え'
mk 9999-lonely.html '【改善版ドラフト】B-999 p=9999 どの記録にも無い｜blog-improve'
J="$(python3 "$SRC" demo --json --root "$T")"
H="$(python3 "$SRC" demo --root "$T")"
q() { printf '%s' "$J" | python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
row() { q "[r for r in d['rows'] if '$1' in r['bs']][0]$2"; }

echo "=== 記録を読む ==="
[ "$(q "sorted(d['counts'].items())")" = "[('all', 5), ('done', 1), ('review', 3), ('wait', 1)]" ] && ok "5件・状態ごとの件数（壊れた行は落とす）" || ng "件数が違う" "$(q "d['counts']")"
[ "$(q "[r['date'] for r in d['rows']][0]")" = "2026-11-21" ] && ok "新しい順に並べる" || ng "並びが違う"
[ "$(row B-001 "['state']")" = "done" ] && ok "★✅ は反映済み" || ng "反映済みの判定が違う"
[ "$(row B-133 "['state']")" = "review" ] && ok "★✍️ はレビュー待ち" || ng "レビュー待ちの判定が違う"
[ "$(row B-200 "['state']")" = "wait" ] && ok "⏳ は事実の確認待ち" || ng "確認待ちの判定が違う"
[ "$(row B-101 "['bs']")" = "['B-101', 'B-102']" ] && ok "「B-101＋B-102」を両方読む" || ng "複数の番号を読めない"
[ "$(row B-101 "['post_ids']")" = "['1548', '20', '3442']" ] && ok "★記事番号に括弧書きの年（2012年）を混ぜない" || ng "記事番号が違う" "$(row B-101 "['post_ids']")"
[ "$(row B-001 "['summary']")" = "題を直した 強調 と リンク" ] && ok "記録の Markdown の飾りを外す" || ng "飾りが残る" "$(row B-001 "['summary']")"

echo
echo "=== 差分ページと結び付ける ==="
[ "$(row B-133 "['pages'][0]['file']")" = "5718-cheap-diff.html" ] && ok "★B 番号で差分ページと結び付く" || ng "結び付かない"
[ "$(row B-101 "['pages'][0]['file']")" = "oldprice-ten-diff.html" ] && ok "★「B-100〜B-104」の範囲の途中の番号（B-101）も結び付く" || ng "範囲を読めない"
[ "$(row B-300 "['pages'][0]['file']")" = "77-soft-v2.html" ] && ok "B 番号で見つからなければ記事番号（ファイル名の頭）で探す" || ng "記事番号で探せない" "$(row B-300 "['pages']")"
[ "$(row B-133 "['aim']")" = "買い手に見せたくない1文を外す" ] && ok "★差分ページの「狙い」を取り出す" || ng "狙いを取れない" "$(row B-133 "['aim']")"
[ "$(row B-133 "['article']")" = "安く作ってもらうために" ] && ok "見出しは差分ページの題から記事の部分だけ取る" || ng "見出しが違う" "$(row B-133 "['article']")"
[ "$(q "any('_body' in p['file'] for r in d['rows'] for p in r['pages'])")" = "False" ] && ok "本文の控え（_body）は差分ページとして出さない" || ng "_body を出した"
[ "$(q "[o['file'] for o in d['orphans']]")" = "['9999-lonely.html']" ] && ok "★記録と結び付かない差分ページを黙って捨てず、別に並べる" || ng "孤立ページの扱いが違う" "$(q "d['orphans']")"
[ "$(row B-200 "['pages']")" = "[]" ] && ok "差分ページが無い記録も一覧には出す" || ng "ページの無い記録が消えた"

echo
echo "=== 画面（HTML）==="
case "$H" in *"<script>alert(1)</script>"*) ng "★記録の文字を HTML として出した（エスケープ漏れ）" ;; *) ok "★記録の文字はエスケープする（<script> を実行させない）" ;; esac
case "$H" in *"&lt;script&gt;alert(1)&lt;/script&gt;"*) ok "エスケープした形で内容は見える（消していない）" ;; *) ng "内容が消えた" ;; esac
case "$H" in *'href="/drafts/blog/demo/improve/5718-cheap-diff.html"'*) ok "差分ページへのリンクを出す" ;; *) ng "リンクが無い" ;; esac
case "$H" in *"レビュー待ち 3件"*"反映済み 1件"*) ok "状態ごとの件数を上に出す" ;; *) ng "件数の表示が無い" ;; esac
case "$H" in *"差分ページは見つかりません"*) ok "差分ページが無いものはそう書く（リンク無しを黙らない）" ;; *) ng "ページ無しの表示が無い" ;; esac

echo
echo "=== ★記録が読めないときに「0件」と言わない ==="
o="$(python3 "$SRC" nosuch --root "$T")"; python3 "$SRC" nosuch --root "$T" >/dev/null 2>&1; rc=$?
case "$o" in *"読めていません"*) ok "★記録が無ければ「読めていません」と出す" ;; *) ng "記録が無いのに黙る" "$o" ;; esac
[ "$rc" != "0" ] && ok "そのとき終了コードは 0 でない" || ng "記録が無いのに 0 で終わる"
python3 "$SRC" '../etc' --root "$T" >/dev/null 2>&1; [ "$?" = "2" ] && ok "client に英小文字・数字・ハイフン以外を受け付けない" || ng "不正な client が通る"
PHPF="$PROJ/site/tools/blog-improve/index.php"
if [ -f "$PHPF" ]; then
  grep -q "preg_match('/^\[a-z0-9\]\[a-z0-9-\]{0,40}\$/'" "$PHPF" && ok "受け口も client を同じ形で絞る" || ng "受け口が client を絞っていない"
  grep -q "0件ではなく" "$PHPF" && ok "受け口は作れなかったとき 0件と言わない" || ng "受け口の失敗表示が無い"
else ng "受け口（site/tools/blog-improve/index.php）が無い"; fi

echo
printf '合計: 合格 %s ／ 不合格 %s\n' "$P" "$N"
[ "$N" -eq 0 ]
