#!/usr/bin/env bash
# bin/test-blog-handoff.sh — blog-handoff.py（ブログ記事の反映を開発へ渡す一式／反映の答え合わせ）の回帰テスト。
# 守るもの：古い土台を渡さない・一覧と全文の食い違いを渡さない・読者に見える印を渡さない・
#           渡すファイルが1文字も変わらない・反映／未反映／一部だけ を機械で言い分ける。
# ネットワークには出ない（架空のデータだけ）。
set -u
PROJ="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
P=0; N=0
say_ok(){ P=$((P+1)); printf '  ✅ %s\n' "$1"; }
say_ng(){ N=$((N+1)); printf '  ❌ %s\n' "$1"; if [ -n "${2:-}" ]; then printf '      → %s\n' "$2"; fi; }
want_in(){ case "$2" in *"$1"*) say_ok "$3" ;; *) say_ng "$3" "[$1] が無い: ${2:0:200}" ;; esac; }
want_rc(){ if [ "$RC" -eq "$1" ]; then say_ok "$2"; else say_ng "$2" "rc=$RC 期待=$1 out=${OUT:0:240}"; fi; }
H(){ OUT="$(python3 "$PROJ/bin/blog-handoff.py" "$@" --out-root "$T/out" 2>&1)"; RC=$?; }

page(){ # $1=ファイル 以降=本文の段落（公開ページらしく、前後に飾りと script を付ける）
  local f="$1"; shift
  { echo '<html><head><title>x</title><style>p{color:red}</style></head><body><nav>メニュー 会社案内</nav><article>'
    printf '%s\n' "$@"
    echo '</article><script>var a="古い説明がそのまま残っている段落です。";</script><footer>フッター</footer></body></html>'; } > "$f"; }
OLD1='<p>古い説明がそのまま残っている段落です。</p>'
KEEP='<p>この段落は変わらずに残ります。</p>'
OLD2='<p>消してよい古いお知らせの段落です。</p>'
NEW1='<p>新しい説明に書き直した段落です。</p>'
ADD='<table><tr><td>料金の目安を表で足しました</td></tr></table>'
page "$T/page.html" '<h2>見出し</h2>' "$OLD1" "$KEEP" "$OLD2"
printf '%s\n' '<h2>見出し</h2>' "$NEW1" "$KEEP" "$ADD" > "$T/body.html"
cat > "$T/changes.json" <<J
[{"where":"見出しの直下の段落","before":"$OLD1","after":"$NEW1","why":"説明が古いため"},
 {"where":"2段落目のあと","before":"","after":"料金の目安を表で足しました","why":"比べやすくするため"},
 {"where":"末尾のお知らせ","before":"$OLD2","after":"","why":"期限が過ぎたため"}]
J
D="$T/out/acme/handoff/4242-B-001"
PU(){ H pack-update --client acme --b B-001 --post-id 4242 --link "https://example.test/?p=4242" --page "${PAGE:-$T/page.html}" --body "${BODY:-$T/body.html}" --changes "${CH:-$T/changes.json}" "$@"; }

echo "== pack-update：引き渡し一式 =="
PU; want_rc 0 "一式を作れる"
for f in body.html.txt changes.txt mail.txt handoff.json; do
  if [ -s "$D/$f" ]; then say_ok "$f ができる"; else say_ng "$f ができる"; fi
done
if cmp -s "$D/body.html.txt" "$T/body.html"; then say_ok "★渡す本文は改善後の本文と1文字も違わない"; else say_ng "★渡す本文は改善後の本文と1文字も違わない"; fi
M="$(cat "$D/mail.txt")"; C="$(cat "$D/changes.txt")"
want_in "記事の番号：4242" "$M" "便に記事の番号"
want_in "https://example.test/?p=4242" "$M" "便に公開URL"
want_in "/drafts/blog/acme/handoff/4242-B-001/changes.txt" "$M" "便に変更の一覧の置き場"
want_in "$(sha256sum < "$D/changes.txt" | cut -d' ' -f1)" "$M" "★便の照合値＝変更の一覧に sha256sum をかけた値"
want_in "$(sha256sum < "$D/body.html.txt" | cut -d' ' -f1)" "$M" "★便の照合値＝本文に sha256sum をかけた値"
want_in "丸ごと貼り替えないでください" "$M" "★便に「全文を丸ごと貼り替えない」"
want_in "見つからない箇所があれば、反映しないで差し戻し" "$M" "★便に「今の文が無ければ差し戻す」"
want_in "新しい記事・下書きは作らない" "$M" "★便に「新しい記事・下書きは作らない」"
want_in "題　　　　：変えない" "$M" "題を変えないときは「変えない」"
want_in "変更 1／3（置き換え）" "$C" "一覧：置き換え"
want_in "変更 2／3（追加）" "$C" "一覧：追加"
want_in "変更 3／3（削除）" "$C" "一覧：削除"
want_in "理由：説明が古いため" "$C" "一覧に箇所ごとの理由"
want_in "$OLD1" "$C" "★一覧の「今」は渡された文のまま（タグも落とさない）"
PU --new-title "新しい題"; want_in '"rev": 2' "$OUT" "★作り直すと版が上がる"
want_in "変える → 「新しい題」" "$(cat "$D/mail.txt")" "題を変えるときは新しい題を書く"

echo "== pack-update：渡してはいけないものを止める =="
drop(){ local want="$1" label="$2"; shift 2; rm -rf "$T/out"; "$@"
  if [ "$RC" -ne 0 ] && [ ! -e "$T/out" ]; then say_ok "$label"; else say_ng "$label" "rc=$RC"; fi
  want_in "$want" "$OUT" "$label（理由を言う）"; }
page "$T/page-new.html" '<h2>見出し</h2>' '<p>すでに誰かが直した別の段落です。</p>' "$KEEP" "$OLD2"
PAGE="$T/page-new.html" drop "いまの公開ページに見つかりません" "★「今」の文が公開ページに無ければ渡さない（古い土台）" PU
printf '%s\n' '<h2>見出し</h2>' "$NEW1" "$KEEP" > "$T/body-noadd.html"
BODY="$T/body-noadd.html" drop "改善後の本文に見つかりません" "★「直した後」の文が全文に無ければ渡さない（一覧と全文の食い違い）" PU
printf '%s\n' '<h2>見出し</h2>' "$NEW1" "$KEEP" "$ADD" "$OLD2" > "$T/body-left.html"
BODY="$T/body-left.html" drop "改善後の本文に残っています" "★消したはずの文が全文に残っていれば渡さない" PU
printf '%s\n' '<h2>見出し</h2>' "$NEW1" "$KEEP" "$ADD" '<p>【要・社長確認】料金</p>' > "$T/body-ph.html"
BODY="$T/body-ph.html" drop "印が 1 か所残っています" "★読者に見える印が残る本文は渡さない" PU
echo '[{"where":"x","before":"","after":"【要・社長確認】の金額を入れた段落です","why":"y"}]' > "$T/ch-ph.json"
CH="$T/ch-ph.json" drop "印が残っています" "★「直した後」に印が残っていれば渡さない" PU
echo '[{"where":"x","before":"'"$OLD1"'","after":"'"$NEW1"'","why":""}]' > "$T/ch-nowhy.json"
CH="$T/ch-nowhy.json" drop "理由（why）がありません" "★理由の無い変更は渡さない" PU
echo '[{"where":"","before":"","after":"料金の目安を表で足しました","why":"y"}]' > "$T/ch-nowhere.json"
CH="$T/ch-nowhere.json" drop "場所（where）がありません" "場所の無い変更は渡さない" PU
echo '[{"where":"x","before":"段落","after":"'"$NEW1"'","why":"y"}]' > "$T/ch-short.json"
CH="$T/ch-short.json" drop "短すぎます" "★短すぎる「今」は渡さない（どこにでも当たる）" PU
echo '[]' > "$T/ch-empty.json"
CH="$T/ch-empty.json" drop "変更の一覧が空です" "変更が1件も無ければ渡さない" PU
echo 'not json' > "$T/ch-bad.json"
CH="$T/ch-bad.json" drop "JSON として読めません" "一覧が壊れていれば渡さない" PU
: > "$T/empty.html"
PAGE="$T/empty.html" drop "公開ページから文を読み取れません" "★空の公開ページ（取得失敗）を土台にしない" PU
# script の中にしか無い文は「公開ページにある」と数えない（見えている文だけで比べる）
page "$T/page-script.html" '<h2>見出し</h2>' "$KEEP" "$OLD2"
PAGE="$T/page-script.html" drop "いまの公開ページに見つかりません" "★script の中の文を「ページにある」と数えない" PU
drop "--client" "client に / は使えない（置き場の外へ出ない）" H pack-update --client "../x" --b B-001 --post-id 4242 --link "https://example.test/" --page "$T/page.html" --body "$T/body.html" --changes "$T/changes.json"
drop "--b は" "番号の形が違えば止まる" H pack-update --client acme --b "B-1/../x" --post-id 4242 --link "https://example.test/" --page "$T/page.html" --body "$T/body.html" --changes "$T/changes.json"
drop "--post-id" "記事の番号が数字でなければ止まる" H pack-update --client acme --b B-001 --post-id "42/.." --link "https://example.test/" --page "$T/page.html" --body "$T/body.html" --changes "$T/changes.json"
drop "--link" "公開URLが https でなければ止まる" H pack-update --client acme --b B-001 --post-id 4242 --link "javascript:alert(1)" --page "$T/page.html" --body "$T/body.html" --changes "$T/changes.json"

echo "== 空白・改行・実体参照の違いで食い違いにしない =="
rm -rf "$T/out"
page "$T/page-ws.html" '<h2>見出し</h2>' '<p>古い説明が<br>
   そのまま残っている&nbsp;段落です。</p>' "$KEEP" "$OLD2"
PAGE="$T/page-ws.html" PU; want_rc 0 "★WP が入れた改行・空白・&nbsp; の違いでは止まらない"
page "$T/page-dup.html" '<h2>見出し</h2>' "$OLD1" "$KEEP" "$OLD1" "$OLD2"
rm -rf "$T/out"; PAGE="$T/page-dup.html" PU; want_rc 0 "同じ文が2か所あっても作れる"
want_in "2か所以上あります" "$(cat "$D/mail.txt")" "★同じ文が2か所あるときは便で知らせる"

echo "== verify：反映の答え合わせ =="
rm -rf "$T/out"; PU
V(){ H verify --client acme --b B-001 --post-id 4242 --page "$1"; }
V "$T/page.html"; want_rc 3 "★まだ元のまま＝未反映（3）"; want_in '"unchanged"' "$OUT" "未反映と言う"
page "$T/done.html" '<h2>見出し</h2>' "$NEW1" "$KEEP" "$ADD"
V "$T/done.html"; want_rc 0 "★3か所とも反映＝反映済み（0）"; want_in '"reflected"' "$OUT" "反映済みと言う"
page "$T/part.html" '<h2>見出し</h2>' "$NEW1" "$KEEP" "$OLD2"
V "$T/part.html"; want_rc 4 "★一部だけ反映＝（4）"; want_in "3か所のうち 1か所だけ" "$OUT" "何か所反映されたかを言う"
want_in '"n": 3' "$OUT" "箇所ごとの結果を出す"
page "$T/both.html" '<h2>見出し</h2>' "$NEW1" "$OLD1" "$KEEP" "$ADD"
V "$T/both.html"; want_rc 4 "★直した後の文はあるが今の文も残っている＝反映済みと言わない"
V "$T/empty.html"; want_rc 2 "★空のページ（取得失敗）を「未反映」や「反映済み」と読まない"
H verify --client acme --b B-009 --post-id 4242 --page "$T/done.html"; want_rc 2 "控えの無い番号は答え合わせしない"
H verify --client acme --b B-001 --post-id 9999 --page "$T/done.html"; want_rc 2 "別の記事の番号では答え合わせしない"

echo "== pack-new：新しい記事 =="
rm -rf "$T/out"
printf '%s\n' '<h2>新しい記事</h2>' '<pre>' '    字下げつきの行' '</pre>' > "$T/new.html"
H pack-new --client acme --b T-003 --title "新しい記事の題" --body "$T/new.html" --note "画像は後で足します"
want_rc 0 "新しい記事の一式を作れる"
DN="$T/out/acme/handoff/new-T-003"
if cmp -s "$DN/body.html.txt" "$T/new.html"; then say_ok "★本文は1文字も違わない（行頭の字下げも落とさない）"; else say_ng "★本文は1文字も違わない（行頭の字下げも落とさない）"; fi
MN="$(cat "$DN/mail.txt")"
want_in "下書き" "$MN" "便に「下書きとして」"
want_in "公開はしないでください" "$MN" "★便に「公開はしない」"
want_in "同じ題の下書き・記事がすでにあれば、作らずに知らせて" "$MN" "★便に「同じ題があれば作らない」（二重を作らない）"
want_in "$(sha256sum < "$DN/body.html.txt" | cut -d' ' -f1)" "$MN" "便の照合値＝本文に sha256sum をかけた値"
want_in "画像は後で足します" "$MN" "一言が入る"
H pack-new --client acme --b T-003 --title "新しい記事の題" --body "$T/new.html"
want_in "新しく作らず、その下書きを更新" "$(cat "$DN/mail.txt")" "★第2版は「新しく作らず更新」と書く（二重を作らない）"
rm -rf "$T/out"; H pack-new --client acme --b T-004 --title "題" --body "$T/body-ph.html"
if [ "$RC" -ne 0 ] && [ ! -e "$T/out" ]; then say_ok "★印が残る新しい記事は渡さない"; else say_ng "★印が残る新しい記事は渡さない"; fi
H pack-new --client acme --b T-004 --title "  " --body "$T/new.html"; want_rc 2 "題が空なら止まる"

echo "== ソース：外へ出ない・書かない =="
if grep -nE "^\s*(import|from)\s+(urllib|requests|http\b|socket|subprocess)" "$PROJ/bin/blog-handoff.py" >/dev/null; then say_ng "★ネットワーク・外部コマンドを使わない"; else say_ok "★ネットワーク・外部コマンドを使わない"; fi

echo
printf '合計: 合格 %s ／ 不合格 %s\n' "$P" "$N"
[ "$N" -eq 0 ] || exit 1
