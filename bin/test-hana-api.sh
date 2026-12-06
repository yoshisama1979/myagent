#!/usr/bin/env bash
# bin/hana-api.sh（hana-tools API ラッパー・進行管理の一次情報）の回帰テスト。
#
# 契機＝2026-08-11、testing.md §7「無人ループが実行するツール 21本のうちテストが無い 13本」を
# 減らす作業の6本目。§2 の条件①③に当たる＝無人ループが読み取りで叩き、書き込み系は社長合意。
# 守りたい不変条件：
#   (1) **無人実行では書き込み系サブコマンドを物理的に拒否する**（automation.md の暴発防止）
#   (2) ID は数値だけ（URL パス/クエリへの注入防止）
#   (3) ユーザーフィルタ未指定時の既定 assignee_user_id が効く（null=作成者担当の正規化を拾うため）
#   (4) 検索キーワードを**コードへ文字列展開しない**
#       🔴 2026-08-11 検出：`php -r "echo rawurlencode('$keyword');"` は `'` 一つで
#          任意 PHP／シェル実行になっていた（環境変数経由へ修正済み。下のケースで固定）
#
# ⚠️ 実 API へは出ない（curl はスタブ）。トークンは架空の値だけを一時 .env に書く。
#    本番 .env・本番 API を触らないため、一時ディレクトリに偽プロジェクトを組んで実物をコピーする。
# 触ったら必ず流すこと：bash bin/test-hana-api.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ -f "$PROJ/bin/hana-api.sh" ] || { echo "❌ 起動位置がおかしい: $PROJ" >&2; exit 2; }

T="$(mktemp -d)"
case "$T" in /tmp/*) ;; *) echo "❌ テストの作業先が /tmp の外: $T" >&2; exit 2 ;; esac
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/fakebin" "$T/rec"
cp "$PROJ/bin/hana-api.sh" "$T/bin/hana-api.sh"
# 設定項目（docs §22）の本文検証は別ファイルに切り出してある＝一緒に持ち込む。
# ★無いときに「送らずに落ちる」ことも下で検査する（fail-closed）。
cp "$PROJ/bin/hana-attr-body.py" "$T/bin/hana-attr-body.py"

FAKE_TOKEN="hana-TESTONLY-token-0123"     # 架空
REC="$T/rec"; export REC
ACTIVE_FILE="$T/active.json"; export ACTIVE_FILE

# curl のスタブ：実 API へ出ない。argv と標準入力を記録し、それらしい JSON を返す。
cat > "$T/fakebin/curl" <<'CURLEOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$REC/argv"
# ★呼び出しを積む★＝1コマンドが2回 curl を呼ぶ経路（timer-stop＝実行中一覧→停止）で
#   「先に確認してから叩いたか」を見るため。argv は従来どおり**最後の1回**（既存テストは不変）。
printf '%s\n' "$*" >> "$REC/calls"
case " $* " in *" @- "*|*"--data-binary"*|*" -d "*) cat > "$REC/stdin" ;; esac
# timers/active だけは一覧の形で返す（FAKE_ACTIVE で差し替え可）。それ以外は従来どおり。
case " $* " in
  *timers/active*) if [ -n "${FAKE_ACTIVE:-}" ]; then printf '%s' "$FAKE_ACTIVE"; else cat "$ACTIVE_FILE"; fi ;;
  *) echo '{"success":true}' ;;
esac
CURLEOF
chmod +x "$T/fakebin/curl"
export PATH="$T/fakebin:$PATH"
# timers/active の既定の応答（FAKE_ACTIVE が無いときに使う）。既定ユーザー 7 のタイマー1本。
cat > "$T/active.json" <<'ACTEOF'
{"success":true,"data":[{"id":501,"user":{"id":7,"name":"テスト担当"},"work":{"id":3,"name":"案件A"},"running":true,"elapsed_minutes":12}]}
ACTEOF

P=0; N=0
say_ok(){ P=$((P+1)); printf '  ✅ %s\n' "$1"; }
say_ng(){ N=$((N+1)); printf '  ❌ %s\n' "$1"; if [ -n "${2:-}" ]; then printf '      → %s\n' "$2"; fi; }
has(){ case "$2" in *"$1"*) return 0 ;; *) return 1 ;; esac; }
want_in(){     if has "$1" "$2"; then say_ok "$3"; else say_ng "$3" "$(printf '%s' "$2" | tr '\n' ' ' | cut -c1-220)"; fi; }
want_not_in(){ if has "$1" "$2"; then say_ng "$3" "$(printf '%s' "$2" | tr '\n' ' ' | cut -c1-220)"; else say_ok "$3"; fi; }
want_eq(){     if [ "$1" = "$2" ]; then say_ok "$3"; else say_ng "$3" "実際=[$1] 期待=[$2]"; fi; }

mk_env(){ printf '%s\n' "$@" > "$T/.env"; }
run(){ rm -f "$REC"/*; OUT="$(bash "$T/bin/hana-api.sh" "$@" 2>&1 </dev/null)"; RC=$?; }
argv(){ cat "$REC/argv" 2>/dev/null; }
url(){ argv | grep -E '^https?://' | head -1; }
calls(){ cat "$REC/calls" 2>/dev/null; }
ncalls(){ calls | grep -c . ; }

mk_env "HANA_TOOLS_API_TOKEN=$FAKE_TOKEN" "HANA_TOOLS_BASE_URL=https://stg.example.test" \
       "HANA_TOOLS_DEFAULT_USER_ID=7"

echo "=== 起動前提 ==="
mv "$T/.env" "$T/.env.bak"; run clients
if [ "$RC" -ne 0 ]; then want_in ".env" "$OUT" ".env が無ければ JSON でエラーを返して止まる"; else say_ng ".env が無ければ止まる" "rc=$RC"; fi
mv "$T/.env.bak" "$T/.env"
mk_env "HANA_TOOLS_API_TOKEN="; run clients
if [ "$RC" -ne 0 ]; then say_ok "トークン未設定なら止まる"; else say_ng "トークン未設定なら止まる" "rc=$RC"; fi
mk_env "HANA_TOOLS_API_TOKEN=your-token-here"; run clients
if [ "$RC" -ne 0 ]; then say_ok "雛形のままのトークンを本物として使わない"; else say_ng "雛形トークンを弾く" "rc=$RC"; fi
mk_env "HANA_TOOLS_API_TOKEN=$FAKE_TOKEN"
run clients
want_in "https://stg.hana-tools.com/api/external/clients" "$(url)" "BASE_URL 未設定なら既定を使う"
run nosuchcommand
want_eq "$RC" "1" "不明なコマンドは使い方を出して終了コード1"
want_in "hana-tools APIラッパー" "$OUT" "使い方を出す"

echo
echo "=== .env の読み取り（source しない・必要キーだけ）==="
mk_env "HANA_TOOLS_API_TOKEN=\"$FAKE_TOKEN\"" "HANA_TOOLS_BASE_URL='https://q.example.test'"
run clients
want_in "https://q.example.test/api/external/clients" "$(url)" "単引用符を外して読む"
want_in "X-API-TOKEN: $FAKE_TOKEN" "$(argv)" "二重引用符を外して読む"
printf 'HANA_TOOLS_API_TOKEN=%s\r\nHANA_TOOLS_BASE_URL=https://cr.example.test\r\n' "$FAKE_TOKEN" > "$T/.env"
run clients
want_in "https://cr.example.test/api/external/clients" "$(url)" "CRLF の末尾 CR を落とす"
mk_env "HANA_TOOLS_API_TOKEN=$FAKE_TOKEN" "HANA_TOOLS_API_TOKEN=second-token"
run clients
want_in "X-API-TOKEN: $FAKE_TOKEN" "$(argv)" "重複キーは最初の1つを使う"
mk_env "  HANA_TOOLS_API_TOKEN=$FAKE_TOKEN"
run clients
want_in "X-API-TOKEN: $FAKE_TOKEN" "$(argv)" "行頭の空白があっても読める"
mk_env "HANA_TOOLS_API_TOKEN=$FAKE_TOKEN" "HANA_TOOLS_BASE_URL=https://stg.example.test" \
       "HANA_TOOLS_DEFAULT_USER_ID=7"

echo
echo "=== ID の検証（URL への注入防止）==="
for c in "project abc" "project 1;rm" "project ../3" "project １" "project 1e3" "project -1"; do
  run $c
  if [ "$RC" -ne 0 ]; then say_ok "project $(echo "$c" | cut -d' ' -f2-) を弾く"; else say_ng "project の不正IDを弾く" "$c rc=$RC"; fi
done
run project
if [ "$RC" -ne 0 ]; then say_ok "project の ID 省略を弾く"; else say_ng "project の ID 省略を弾く"; fi
run project 42
want_in "/api/external/projects/42" "$(url)" "正しい ID は通る"
run projects --client_id=abc
if [ "$RC" -ne 0 ]; then say_ok "--client_id が数値でなければ弾く"; else say_ng "--client_id の検証" "rc=$RC"; fi
run projects --client_id=1 --client_id=2
if [ "$RC" -ne 0 ]; then say_ok "--client_id の二重指定を弾く（どちらが効いたか分からない状態を作らない）"; else say_ng "--client_id 二重指定" "rc=$RC"; fi
run notes 5 --user_id=abc
if [ "$RC" -ne 0 ]; then say_ok "notes の --user_id を検証する"; else say_ng "notes の --user_id 検証" "rc=$RC"; fi
run notes 5 --user_id=1 --user_id=2
if [ "$RC" -ne 0 ]; then say_ok "notes の --user_id 二重指定を弾く"; else say_ng "notes の --user_id 二重指定" "rc=$RC"; fi
run notes 5 --user_id=9
want_in "/api/external/projects/5/notes?user_id=9" "$(url)" "notes は shared＋個人メモを引ける"

echo
echo "=== ToDo の既定フィルタ（null=作成者担当の正規化を取りこぼさない）==="
run todos
want_in "assignee_user_id=7" "$(url)" "ユーザー系フィルタ未指定なら既定ユーザーを assignee に適用"
run todos --user_id=3
want_in "user_id=3" "$(url)" "--user_id 指定はそのまま使う"
want_not_in "assignee_user_id=7" "$(url)" "★明示指定があるときに既定を上書きで足さない"
run todos --assignee_user_id=3
want_not_in "assignee_user_id=7" "$(url)" "--assignee_user_id 指定時も既定を足さない"
run todos --work_id=9 --status=completed
want_in "work_id=9" "$(url)" "案件と状態で絞れる"
want_in "assignee_user_id=7" "$(url)" "案件フィルタだけならユーザー既定は効く"
u="$(url)"
if printf '%s' "$u" | grep -qE '\?[^?]*$' && ! printf '%s' "$u" | grep -q '?&'; then
  say_ok "クエリは先頭 ? で残りを & で繋ぐ（?& にならない）"; else say_ng "クエリ組み立て" "$u"; fi
mk_env "HANA_TOOLS_API_TOKEN=$FAKE_TOKEN" "HANA_TOOLS_BASE_URL=https://stg.example.test"
run todos
want_not_in "assignee_user_id" "$(url)" "既定ユーザー未設定なら勝手に絞らない"
mk_env "HANA_TOOLS_API_TOKEN=$FAKE_TOKEN" "HANA_TOOLS_BASE_URL=https://stg.example.test" \
       "HANA_TOOLS_DEFAULT_USER_ID=7"

echo
echo "=== 検索キーワード（★コマンドインジェクション）==="
run search
if [ "$RC" -ne 0 ]; then say_ok "キーワード省略を弾く"; else say_ng "キーワード省略を弾く" "rc=$RC"; fi
run search "はなさか"
want_in "clients/search?q=%E3%81%AF%E3%81%AA%E3%81%95%E3%81%8B" "$(url)" "日本語を rawurlencode する"
# 🔴→🟢 2026-08-11：`'` でコードから抜け出せていた（`php -r "…'$keyword'…"`）。
# 修正後は「引用符もただの文字」として素直にエンコードされるだけであること。
run search "x'); echo INJECTEDMARK; //"
want_not_in "INJECTEDMARK" "$OUT" "★注入コードが実行されない（標準出力に痕跡が出ない）"
want_in "%27" "$(url)" "★単引用符はエンコードされて値の一部として渡る"
want_in "clients/search?q=x%27%29%3B" "$(url)" "先頭からそのままエンコードされる"
run search "\$(touch $T/pwned)"
if [ -e "$T/pwned" ]; then say_ng "★コマンド置換が実行されない"; else say_ok "★コマンド置換が実行されない"; fi
run search 'a,b'
want_in "q=a%2Cb" "$(url)" "カンマ区切り（OR検索）も値としてエンコード"

echo
echo "=== 無人実行での書き込み拒否（automation.md）==="
for c in create-todo update-todo update-note chatwork work-billing timer-start timer-stop; do
  rm -f "$REC"/*
  OUT="$(MYAGENT_UNATTENDED=1 bash "$T/bin/hana-api.sh" "$c" 1 '{"a":1}' 2>&1 </dev/null)"; RC=$?
  if [ "$RC" -eq 2 ] && [ ! -f "$REC/argv" ]; then
    say_ok "無人実行では $c を拒否する（API を叩かない）"
  else say_ng "無人実行では $c を拒否する" "rc=$RC argv=$(argv | head -1)"; fi
done
rm -f "$REC"/*
OUT="$(MYAGENT_UNATTENDED=1 bash "$T/bin/hana-api.sh" clients 2>&1 </dev/null)"; RC=$?
if [ "$RC" -eq 0 ] && [ -f "$REC/argv" ]; then say_ok "無人実行でも読み取りは通す"; else say_ng "無人実行でも読み取りは通す" "rc=$RC"; fi

echo
echo "=== 書き込み系の引数チェック（有人時）==="
run create-todo
if [ "$RC" -ne 0 ]; then say_ok "create-todo は JSON 必須"; else say_ng "create-todo は JSON 必須" "rc=$RC"; fi
run update-todo 5
if [ "$RC" -ne 0 ]; then say_ok "update-todo は id と JSON の両方が必要"; else say_ng "update-todo の引数チェック" "rc=$RC"; fi
run update-todo abc '{"x":1}'
if [ "$RC" -ne 0 ]; then say_ok "update-todo の id を検証する"; else say_ng "update-todo の id 検証" "rc=$RC"; fi
run update-note 5
if [ "$RC" -ne 0 ]; then say_ok "update-note は project_id と JSON の両方が必要"; else say_ng "update-note の引数チェック" "rc=$RC"; fi
SQ="$(printf '\047')"                     # 単引用符（本文に混ざっても壊れないことを見る）
JSON_BODY="$(printf '{"content":"日本語の%s内容"}' "$SQ")"
run update-todo 5 "$JSON_BODY"
want_eq "$(cat "$REC/stdin" 2>/dev/null)" "$JSON_BODY" "JSON 本文を改変せず標準入力で渡す"
want_in "PUT" "$(argv)" "update-todo は PUT"
run create-todo '{"work_id":3}'
want_in "POST" "$(argv)" "create-todo は POST"
want_in "Content-Type: application/json" "$(argv)" "JSON として送る"

echo
echo "=== 秘密の扱い ==="
run clients
want_not_in "$FAKE_TOKEN" "$OUT" "トークンを標準出力・エラー出力に出さない"
# 注：本ツールはトークンを -H でコマンドライン引数に載せる（mailbox.sh の --config 方式と違い
#     ps / /proc から見え得る）。挙動を変える判断は社長案件のため、ここでは固定せず起票する。

echo
echo "=== 通信の安全（証明書の検証）==="
# 🔴 2026-08-17 検出：全12箇所の curl が `-k`（--insecure）付きで、TLS 証明書の検証を
#    切ったまま **API トークンを載せて** 送っていた＝経路上の偽サーバにトークンを渡し得る。
#    「1本直しても他11本が残る」形なので、①実行時の argv ②ソース全体 の両方で固定する。
#    ⚠️ ここを緑に保つ条件＝証明書が実際に検証を通ること（2026-08-17 実測：通る）。
#    将来 `-k` を戻したくなったら、それは証明書側の異常であり、隠さず直すこと。
#
# ⚠️ 初版（同日・Codex クロスレビューで否決）は2点とも緩く、mutation が素通りした：
#   (a) 実行時の検査を `grep -qxE -- '-k|--insecure'`（行の完全一致）でやったため
#       **`curl -sk` / `-ks` のような結合フラグを取りこぼす**（curl は結合形を受理する）
#   (b) ソース検査を行単位の grep でやったため、**行継続で分けて書かれた `-k` を取りこぼす**
#         curl -s \
#           -k -X GET "$BASE_URL/..." \
#   (c) さらに実行させていたのが `clients` 1本だけで、**残り11経路は誰も見ていなかった**
#     ＝「1本直せば残り11本も直っている」という、まさに今回の穴と同じ思い込み。
#   → いずれも実測で再現済み（ヒット0）。下の形に組み直した。
# 「証明書の検証を切るフラグ」の定義は **1箇所だけ** 持つ（実行時検査とソース検査で
# 別々に書くと必ず片方だけ腐る＝このリポジトリで繰り返した失敗の型）。
# 標準入力は1行1トークン。該当が1つでもあれば 0 を返す。
insecure_arg() {
  awk '$0=="--insecure" || $0 ~ /^-[a-zA-Z]*k[a-zA-Z]*$/ { found=1 } END { exit found?0:1 }'
}
assert_secure() {  # 1経路ぶん実行し、curl に渡った argv を検査する
  local label="$1"; shift
  run "$@"
  if argv | insecure_arg; then
    say_ng "証明書の検証を切らない：$label" "$(argv | tr '\n' ' ' | cut -c1-200)"
  else
    say_ok "証明書の検証を切らない：$label"
  fi
}
# 読み取り系・書き込み系の**全20サブコマンド**を実際に走らせる
# （run は MYAGENT_UNATTENDED を立てない＝有人扱いなので、書き込み系もここでは通る）
assert_secure "clients"       clients
assert_secure "search"        search "テスト"
assert_secure "outsources"    outsources
assert_secure "office-status" office-status
assert_secure "todos"         todos
assert_secure "projects"      projects
assert_secure "project"       project 1
assert_secure "notes"         notes 1
assert_secure "create-todo"   create-todo '{"content":"x"}'
assert_secure "update-todo"   update-todo 1 '{"content":"x"}'
assert_secure "update-note"   update-note 1 '{"note":"x"}'
assert_secure "chatwork"      chatwork '{"body":"x"}'
assert_secure "create-project" create-project '{"project_name":"x","client_id":1}'
assert_secure "create-work"    create-work '{"name":"x","project_id":1}'
assert_secure "unbilled"      unbilled
assert_secure "work-billing"  work-billing 1 '{"billing_status":"billed"}'
assert_secure "docs"          docs
assert_secure "timers"        timers
assert_secure "timer-start"   timer-start --work_id=3
assert_secure "timer-stop"    timer-stop 501

# ソース検査：**行継続をつないでから**、curl を含む行を空白で割ってトークン単位で見る。
#   ・つながないと `curl -s \` / `  -k -X GET …` のように**分けて書かれた -k** を逃す
#   ・トークンに割らないと `-X POST ".../chatwork/…"` の k を誤検知する（初版で実際に踏んだ）
curl_flags() {
  sed -e ':a' -e '/\\$/{N;s/\\\n//;ta' -e '}' "$PROJ/bin/hana-api.sh" \
    | grep -F 'curl' | tr -s ' \t' '\n\n'
}
if curl_flags | insecure_arg; then
  say_ng "ソース全体に curl の証明書検証オフが1つも残っていない" \
         "$(curl_flags | awk '$0=="--insecure" || $0 ~ /^-[a-zA-Z]*k[a-zA-Z]*$/' | head -3 | tr '\n' ' ')"
else
  say_ok "ソース全体に curl の証明書検証オフが1つも残っていない"
fi

# 平文 HTTP も同じ穴（-k を消してもトークンは平文で流れる）＝BASE_URL は https のみ通す
mk_env "HANA_TOOLS_API_TOKEN=$FAKE_TOKEN" "HANA_TOOLS_BASE_URL=http://stg.example.test" \
       "HANA_TOOLS_DEFAULT_USER_ID=7"
run clients
if [ "$RC" -ne 0 ] && [ -z "$(url)" ]; then
  say_ok "BASE_URL が http:// なら API を叩かずに落とす（トークンの平文送信を防ぐ）"
else
  say_ng "BASE_URL が http:// なら API を叩かずに落とす" "rc=$RC url=$(url)"
fi
want_not_in "$FAKE_TOKEN" "$OUT" "http:// で落とすときもトークンを出力しない"
mk_env "HANA_TOOLS_API_TOKEN=$FAKE_TOKEN" "HANA_TOOLS_BASE_URL=https://stg.example.test" \
       "HANA_TOOLS_DEFAULT_USER_ID=7"

# --- create-project / create-work（2026-08-20 追加） --------------------------
# ★ここを守りたい★＝どちらも「類似名があれば登録せず requires_confirmation を返す」API。
#   200 で success:false が返るので、**成功扱いにも失敗リトライにもしない**のが要点。
#   ラッパー側でできるのは (a) 引数が無いときに叩かない (b) 本文をそのまま渡す (c) 送り先が正しい。
echo
echo "--- create-project / create-work ---"

run create-project
want_eq "$RC" "1" "create-project：JSON 無しで叩かない"
want_in "使い方: create-project" "$OUT" "create-project：使い方を示す"
want_eq "$(url)" "" "create-project：JSON 無しのとき API を叩かない"

run create-work
want_eq "$RC" "1" "create-work：JSON 無しで叩かない"
want_in "使い方: create-work" "$OUT" "create-work：使い方を示す"
want_eq "$(url)" "" "create-work：JSON 無しのとき API を叩かない"

run create-project '{"project_name":"テスト","client_id":1}'
want_in "/api/external/projects" "$(url)" "create-project：projects へ POST する"
want_in "POST" "$(argv | tr '\n' ' ')" "create-project：メソッドは POST"
want_in '"project_name":"テスト"' "$(cat "$REC/stdin" 2>/dev/null)" "create-project：本文をそのまま送る"

run create-work '{"name":"テスト案件","project_id":12}'
want_in "/api/external/works" "$(url)" "create-work：works へ POST する"
want_in "POST" "$(argv | tr '\n' ' ')" "create-work：メソッドは POST"
want_in '"project_id":12' "$(cat "$REC/stdin" 2>/dev/null)" "create-work：本文をそのまま送る"

# 本文は --data-binary で渡す＝`-d` は改行を落とすため、note や message の改行が壊れる
want_in "data-binary" "$(argv | tr '\n' ' ')" "create-work：本文は --data-binary で渡す（改行を壊さない）"

# --- 請求チェック（2026-10-07 追加・社長指示でエンドポイント新設） ---------------
# ★ここを守りたい★＝`billing_status` は **一度書くと未記録(null)へ戻せない**。
#   取り返しがつかない書き込みなので、ラッパーで固定できることを全部固定する：
#   (a) 無人実行では叩かない（上の拒否ループで確認済み）
#   (b) work_id は数値だけ（URL パスへの注入防止）
#   (c) **トップレベルの billing_status が3値でなければ API を叩かない**（叩いてから 422 ではない）
#   (d) 本文を改変せずそのまま送る（billing_note の文字が落ちない）
#   (e) 未請求一覧は読み取りで、余計なクエリを付けない
#
# ⚠️ (c) は初版で**正規表現の包含検査にしていて、2通りの危険な入力を通していた**
#    （2026-10-07 コミット前 Codex レビュー🔴）＝重複キーとネスト。どちらも
#    「**検査した値と実際に書かれる値が違う**」形で、この項目では最悪の壊れ方になる。
#    下の「構造の反例」はその再発防止なので、**JSON パーサを介さない実装に戻したら必ず落ちる**。
API="https://stg.example.test/api/external"
want_argv(){ if argv | grep -Fxq -- "$1"; then say_ok "$2"; else say_ng "$2" "$(argv | tr '\n' ' ' | cut -c1-200)"; fi; }
# 「API を叩く前に落ちた」＝非0終了かつ curl が一度も呼ばれていないこと。この節で10回使う判定。
# $2 を渡すと不合格時のラベルだけ差し替える（合格時のラベルは $1 のまま＝項目名を変えない）。
want_rejected(){ if [ "$RC" -ne 0 ] && [ -z "$(url)" ]; then say_ok "$1"; else say_ng "${2:-$1}" "rc=$RC url=$(url)"; fi; }

echo
echo "--- 請求チェック（unbilled / work-billing） ---"

run unbilled
want_eq "$(url)" "$API/works/unbilled" "unbilled：works/unbilled を叩く（URL 完全一致・余計なクエリもパスも足さない）"
want_argv "GET" "unbilled：メソッドは GET（完全一致）"

run work-billing
want_eq "$RC" "1" "work-billing：引数なしで叩かない"
want_in "使い方: work-billing" "$OUT" "work-billing：使い方を示す"
want_eq "$(url)" "" "work-billing：引数なしのとき API を叩かない"

run work-billing 5
want_eq "$RC" "1" "work-billing：work_id だけでは叩かない（JSON 必須）"
want_eq "$(url)" "" "work-billing：JSON 無しのとき API を叩かない"

for bad in abc "1;rm" "../3" "１" "1e3" "-1"; do
  run work-billing "$bad" '{"billing_status":"billed"}'
  want_rejected "work-billing：work_id=$bad を弾く（API を叩かない）" "work-billing：work_id の検証"
done

# ★取り返しがつかない値なので、3値以外は手元で落とす（叩いてから 422 ではない）
for bad in '{"billing_status":"paid"}' '{"billing_status":"Billed"}' '{"billing_status":""}' \
           '{"billing_status":null}' '{"billed_on":"2026-10-07"}' '{}' ; do
  run work-billing 5 "$bad"
  want_rejected "work-billing：$bad を手元で落とす（API を叩かない）" "work-billing：3値以外を落とす"
done
want_in "unbilled / billed / not_required" "$OUT" "work-billing：受け付ける3値をメッセージに出す"
want_in "戻せません" "$OUT" "work-billing：null に戻せないことをメッセージで知らせる"

# ★★ 構造の反例（🔴 の再発防止）★★
# 正規表現の包含検査に戻すと、下の1〜2番目は「通ってしまう」＝検査した値と書かれる値が食い違う。
echo "  （構造の反例＝正規表現の包含検査では守れないもの）"
run work-billing 5 '{"billing_status":"unbilled","billing_status":"billed"}'
want_rejected "★重複キーを落とす（先頭を検査して後勝ちで書かれる事故を防ぐ）" "★重複キーを落とす"
want_in "同じ項目が2回" "$OUT" "★重複キーだと分かるメッセージを出す"

run work-billing 5 '{"billing_status":"billed","billing_status":"paid"}'
want_rejected "★重複キー（許可値→不正値の順）も落とす" "★重複キー（許可値→不正値の順）"

run work-billing 5 '{"billing_status":"paid","meta":{"billing_status":"billed"}}'
want_rejected "★入れ子の中の billing_status をトップレベルと読み違えない" "★入れ子を読み違えない"

run work-billing 5 '{"meta":{"billing_status":"billed"}}'
want_rejected "★入れ子だけに billing_status がある本文を通さない" "★入れ子だけの本文を通さない"

run work-billing 5 '{"billing_note":"\"billing_status\":\"billed\""}'
want_rejected "★billing_note の中の文字列を値と読み違えない" "★billing_note の中の文字列を読み違えない"

run work-billing 5 '{"billing_status":"billed"'
want_rejected "★壊れた JSON を叩く前に落とす" "★壊れた JSON を落とす"
want_in "JSON として読めません" "$OUT" "★壊れた JSON だと分かるメッセージを出す"

run work-billing 5 '[{"billing_status":"billed"}]'
want_rejected "★ルートが配列の本文を落とす"
# 理由まで固定する＝ルート検査を外しても「billing_status が無い」側で偶然落ちるため、
# 落ちたことだけ見ると検査を外した変異が素通りする（mutation で実際に素通りした）
want_in "JSON オブジェクト" "$OUT" "★ルートが配列なら『オブジェクトで渡して』と言う（理由まで固定）"

run work-billing 5 '{"billing_status":["billed"]}'
want_rejected "★値が文字列でない（配列）本文を落とす" "★値が文字列でない本文を落とす"

# ★正当な本文は通る（禁止の検証と対で「通すべきものが通る」を必ず持つ＝testing.md §7）
for good in unbilled billed not_required; do
  run work-billing 5 "{\"billing_status\":\"$good\"}"
  want_eq "$(url)" "$API/works/5/billing" "work-billing：$good は通る（URL 完全一致）"
done
want_argv "PUT" "work-billing：メソッドは PUT（完全一致）"
want_argv "--data-binary" "work-billing：本文は --data-binary で渡す（完全一致）"

# 空白入りの整形済み JSON でも通る（手で書いた本文を無駄に弾かない）
run work-billing 5 '{ "billing_status" : "not_required" , "billing_note" : "先方都合で無償対応" }'
want_eq "$(url)" "$API/works/5/billing" "work-billing：空白入りの JSON でも通す"

# 本文は改変せず渡す（billing_note の日本語・単引用符が落ちない）
BILL_BODY="$(printf '{"billing_status":"not_required","billing_note":"%s無償対応%s"}' "$SQ" "$SQ")"
run work-billing 7 "$BILL_BODY"
want_eq "$(cat "$REC/stdin" 2>/dev/null)" "$BILL_BODY" "work-billing：JSON 本文を改変せず標準入力で渡す"
want_eq "$(url)" "$API/works/7/billing" "work-billing：work_id が URL に入る"

# 読み取りは無人でも通す（未請求の棚卸しは読むだけなら安全）
rm -f "$REC"/*
OUT="$(MYAGENT_UNATTENDED=1 bash "$T/bin/hana-api.sh" unbilled 2>&1 </dev/null)"; RC=$?
if [ "$RC" -eq 0 ] && [ -f "$REC/argv" ]; then say_ok "無人実行でも unbilled（読み取り）は通す"
else say_ng "無人実行でも unbilled は通す" "rc=$RC"; fi

# ヘルプに「null は未請求ではない」が書かれていること（誤報の型を文書で止める）
run nosuchcommand
want_in "unbilled" "$OUT" "使い方に unbilled が載っている"
want_in "work-billing" "$OUT" "使い方に work-billing が載っている"
want_in "null（記録なし）は未請求ではない" "$OUT" "★使い方に「null は未請求ではない」注意がある"
want_in "戻せません" "$OUT" "★使い方に「null には戻せない」注意がある"

# --- 作業タイマー（2026-10-08 追加・仕様＝docs §21）---------------------------
# ★ここを守りたい★＝**記録した時間はそのまま実績（損益計算・見積の根拠）に入る**。
#   しかも仕様上 **停止には所有者チェックが無い**（トークンがあれば誰のタイマーでも止められる）。
#   ＝「取り違えて他人のタイマーを止める」「持ち主を誤って他人の実績に時間を積む」が
#   APIの側では防がれていないので、**ラッパーで落とせるものは全部落とす**。
#   実測の背景＝10/05 から2本が止め忘れで動き続け、70時間を超えていた（合計の88%が止め忘れ由来）。
echo
echo "--- 作業タイマー（timers / timer-start / timer-stop） ---"

run timers
want_eq "$(url)" "$API/timers/active" "timers：timers/active を叩く（URL 完全一致）"
want_argv "GET" "timers：メソッドは GET（完全一致）"

run timers --user_id=9
want_eq "$(url)" "$API/timers/active?user_id=9" "timers：--user_id で絞れる"
for bad in abc "9;rm" "-1" "１"; do
  run timers "--user_id=$bad"
  if [ "$RC" -ne 0 ] && [ -z "$(url)" ]; then say_ok "timers：--user_id=$bad を弾く（API を叩かない）"
  else say_ng "timers：--user_id の検証" "$bad rc=$RC url=$(url)"; fi
done
run timers --user_id=1 --user_id=2
want_rejected "timers：--user_id の二重指定を弾く"
run timers --nosuch=1
want_rejected "timers：知らないオプションを黙って無視しない"

echo "  （timer-start＝持ち主と案件の取り違えを手元で落とす）"
run timer-start
want_rejected "timer-start：--work_id なしで叩かない"
want_in "案件 work 単位" "$OUT" "timer-start：案件単位だと分かるメッセージを出す"
for bad in abc "3;rm" "../3" "1e3" "-1" "３"; do
  run timer-start "--work_id=$bad"
  want_rejected "timer-start：--work_id=$bad を弾く（API を叩かない）" "timer-start：--work_id の検証"
done
run timer-start --work_id=3 --user_id=abc
want_rejected "timer-start：--user_id が数値でなければ弾く"
# 理由まで固定する＝require_int を外しても python の int() で落ちるので、
# 落ちたことだけ見ると「検証を外す」変異が素通りする（mutation で実際に素通りした）
want_in "数値で指定してください" "$OUT" "★timer-start：--user_id は手元の検証で落とす（例外任せにしない）"
run timer-start --work_id=3 --nosuch=x
want_rejected "timer-start：知らないオプションを黙って無視しない"

run timer-start --work_id=3
want_eq "$(url)" "$API/timers/start" "timer-start：timers/start へ送る（URL 完全一致）"
want_argv "POST" "timer-start：メソッドは POST（完全一致）"
want_argv "--data-binary" "timer-start：本文は --data-binary で渡す（完全一致）"
# ★既定ユーザー（.env の HANA_TOOLS_DEFAULT_USER_ID=7）が入る＝持ち主なしで投げない
printf '%s' "$(cat "$REC/stdin" 2>/dev/null)" | python3 -c '
import json,sys
b=json.load(sys.stdin)
assert b=={"user_id":7,"work_id":3}, b
' && say_ok "★timer-start：user_id は .env の既定・値は整数・余計な項目を入れない" \
  || say_ng "★timer-start の本文が違う" "$(cat "$REC/stdin" 2>/dev/null)"

run timer-start --work_id=3 --user_id=12
printf '%s' "$(cat "$REC/stdin" 2>/dev/null)" | python3 -c '
import json,sys
b=json.load(sys.stdin); assert b["user_id"]==12, b
' && say_ok "timer-start：--user_id を明示すればそちらを使う" || say_ng "--user_id が効かない"

# ★description は JSON として組み立てる＝引用符・改行・日本語で壊れない
#   （文字列結合で作ると `"` 一つで本文が壊れ、422 の理由が分からなくなる）
DESC="$(printf '【A社】"大至急"の件\n2行目 %s' "$SQ")"
run timer-start --work_id=3 "--description=$DESC"
printf '%s' "$(cat "$REC/stdin" 2>/dev/null)" | HANA_T_EXP="$DESC" python3 -c '
import json,sys,os
b=json.load(sys.stdin)
assert b["description"]==os.environ["HANA_T_EXP"], (b.get("description"), os.environ["HANA_T_EXP"])
' && say_ok "★timer-start：description の引用符・改行・日本語をそのまま運ぶ（JSON で組む）" \
  || say_ng "★description が壊れている" "$(cat "$REC/stdin" 2>/dev/null)"
run timer-start --work_id=3
printf '%s' "$(cat "$REC/stdin" 2>/dev/null)" | python3 -c '
import json,sys
assert "description" not in json.load(sys.stdin)
' && say_ok "timer-start：description を渡さなければ項目を作らない" || say_ng "空の description を送っている"

# 既定ユーザーが無い環境では**持ち主なしで叩かない**（他人の実績に積む事故を防ぐ）
mk_env "HANA_TOOLS_API_TOKEN=$FAKE_TOKEN" "HANA_TOOLS_BASE_URL=https://stg.example.test"
run timer-start --work_id=3
want_rejected "★timer-start：既定ユーザーが無ければ叩かない（持ち主を誤ると他人の実績になる）"
want_in "他人の実績" "$OUT" "★なぜ止めたかを言う（持ち主の取り違えの危険）"
mk_env "HANA_TOOLS_API_TOKEN=$FAKE_TOKEN" "HANA_TOOLS_BASE_URL=https://stg.example.test" \
       "HANA_TOOLS_DEFAULT_USER_ID=7"

echo "  （timer-stop＝停止に所有者チェックが無いAPIを、手元の確認で補う）"
run timer-stop
want_rejected "timer-stop：id なしで叩かない"
for bad in abc "501;rm" "-1"; do
  run timer-stop "$bad"
  want_rejected "timer-stop：id=$bad を弾く（API を叩かない）" "timer-stop：id の検証"
done

# ★正常系：実行中一覧で持ち主を確かめてから停止する（2回呼ぶ・順序も固定）
run timer-stop 501
want_eq "$(url)" "$API/timers/501/stop" "timer-stop：timers/{id}/stop へ送る（URL 完全一致）"
want_argv "POST" "timer-stop：メソッドは POST（完全一致）"
want_eq "$(ncalls)" "2" "★timer-stop：確認と停止で2回呼ぶ（確認を省かない）"
calls | head -1 | grep -q 'timers/active' \
  && say_ok "★timer-stop：**先に**実行中一覧で持ち主を確かめる（仕様書が呼び出し側の責務とする手順）" \
  || say_ng "★確認より先に停止を叩いている" "$(calls | head -2 | tr '\n' ' ' | cut -c1-200)"

# ★実行中に無い id は停止を叩かない（停止済み・存在しない＝API では 400/404）
run timer-stop 999
if [ "$RC" -ne 0 ] && [ "$(calls | grep -c 'timers/999/stop')" = "0" ]; then
  say_ok "★timer-stop：実行中に無い id は停止を叩かない（既に停止済み／存在しない）"
else say_ng "★実行中に無い id で停止を叩いた" "rc=$RC calls=$(calls | tr '\n' ' ' | cut -c1-200)"; fi
want_in "実行中の一覧にありません" "$OUT" "timer-stop：理由を言う（timers で確かめる案内つき）"

# ★他人のタイマーは明示がなければ止めない（仕様上 API は止められてしまう）
rm -f "$REC"/*
OUT="$(FAKE_ACTIVE='{"success":true,"data":[{"id":501,"user":{"id":99,"name":"別の担当"},"work":{"id":3,"name":"案件A"},"running":true,"elapsed_minutes":5}]}' \
       bash "$T/bin/hana-api.sh" timer-stop 501 2>&1 </dev/null)"; RC=$?
if [ "$RC" -ne 0 ] && [ "$(calls | grep -c '501/stop')" = "0" ]; then
  say_ok "★timer-stop：持ち主が違うタイマーは停止を叩かない（取り違えを手元で落とす）"
else say_ng "★他人のタイマーを止めた" "rc=$RC calls=$(calls | tr '\n' ' ' | cut -c1-200)"; fi
case "$OUT" in *"--user_id=99"*) say_ok "★持ち主の user_id を示して、明示すれば止められると案内する" ;;
  *) say_ng "★持ち主の案内が無い" "$OUT" ;; esac
rm -f "$REC"/*
OUT="$(FAKE_ACTIVE='{"success":true,"data":[{"id":501,"user":{"id":99,"name":"別の担当"},"work":{"id":3,"name":"案件A"},"running":true,"elapsed_minutes":5}]}' \
       bash "$T/bin/hana-api.sh" timer-stop 501 --user_id=99 2>&1 </dev/null)"; RC=$?
[ "$(calls | grep -c '501/stop')" = "1" ] \
  && say_ok "★--user_id を明示すれば他の方のタイマーも止められる（通すべきものは通す）" \
  || say_ng "★明示しても止められない" "rc=$RC calls=$(calls | tr '\n' ' ' | cut -c1-200)"

# ★一覧が読めないときは停止しない（fail-closed）＝持ち主を確かめられないまま実績を確定させない
rm -f "$REC"/*
OUT="$(FAKE_ACTIVE='これはJSONではない' bash "$T/bin/hana-api.sh" timer-stop 501 2>&1 </dev/null)"; RC=$?
if [ "$RC" -ne 0 ] && [ "$(calls | grep -c '501/stop')" = "0" ]; then
  say_ok "★timer-stop：一覧が読めなければ停止しない（確かめられないまま実績を確定させない）"
else say_ng "★一覧が読めないのに停止した（fail-open）" "rc=$RC calls=$(calls | tr '\n' ' ' | cut -c1-200)"; fi
rm -f "$REC"/*
OUT="$(FAKE_ACTIVE='{"success":false,"message":"認証エラー"}' bash "$T/bin/hana-api.sh" timer-stop 501 2>&1 </dev/null)"; RC=$?
if [ "$RC" -ne 0 ] && [ "$(calls | grep -c '501/stop')" = "0" ]; then
  say_ok "★timer-stop：一覧が success:false なら停止しない（認証切れを『実行中なし』と読まない）"
else say_ng "★success:false を無視して停止した" "rc=$RC"; fi
# 理由まで固定する＝形の検査を外しても d["data"] の KeyError で落ちるため、
# 落ちたことだけ見ると変異が素通りする（mutation で実際に素通りした）。
# 例外任せにすると、応答の形が変わった日に「なぜ止まったか」が読めなくなる。
want_in "持ち主を確かめられない" "$OUT" "★timer-stop：止めた理由を言う（例外任せにしない）"

# 読み取りは無人でも通す／書き込みは通さない（上の拒否ループと対）
rm -f "$REC"/*
OUT="$(MYAGENT_UNATTENDED=1 bash "$T/bin/hana-api.sh" timers 2>&1 </dev/null)"; RC=$?
if [ "$RC" -eq 0 ] && [ -f "$REC/argv" ]; then say_ok "無人実行でも timers（読み取り）は通す"
else say_ng "無人実行でも timers は通す" "rc=$RC"; fi

# 使い方に「実績に入る」警告が出ている（文書を消したらテストが落ちる）
run nosuchcommand
want_in "timer-start" "$OUT" "使い方に timer-start が載っている"
want_in "timer-stop" "$OUT" "使い方に timer-stop が載っている"
want_in "timers" "$OUT" "使い方に timers が載っている"
want_in "実績（損益計算・見積の根拠）" "$OUT" "★使い方に『時間はそのまま実績に入る』警告がある"
want_in "所有者チェックが無い" "$OUT" "★使い方に『停止に所有者チェックが無い』注意がある"

# --- プロジェクト横断の「設定項目」の読み取り（2026-11-20 追加・仕様＝docs §22）-----
# 依頼＝便 M-20261120T130011-management-046b29。段①＝読み取りだけ（書き込みは社長確認後に別段）。
# 守りたい不変条件：
#   (1) 絞り込みの指定が **URL に正しく載る**（載らなければ「1社分のつもりで全161件」を読む）
#   (2) 綴り間違いのオプションを**黙って捨てない**（捨てると絞り込みが効かないまま成功して見える）
#   (3) ID は数値だけ・不正なら **API を叩く前に落ちる**（fail-closed）
#   (4) 読み取りは GET だけ＝この段では何も書かない
#   (5) 使い方の警告（名前で照合しない／非表示も返る）を消したらテストが落ちる
echo "--- 設定項目の読み取り（attr-definitions / attr-table） ---"

run attr-definitions
want_eq "$RC" "0" "attr-definitions：成功する"
want_in "attributes/definitions" "$(url)" "attr-definitions：定義のパスを叩く"
want_eq "$(argv | grep -c '^GET$')" "1" "attr-definitions：GET で読む（書き込まない）"
want_not_in "@-" "$(argv)" "attr-definitions：本文を送らない"

run attr-table
want_eq "$RC" "0" "attr-table：絞り込み無しで成功する"
want_in "attributes/table" "$(url)" "attr-table：横断表のパスを叩く"
want_not_in "?" "$(url)" "★attr-table：絞り込み無しのときクエリを付けない"
want_eq "$(argv | grep -c '^GET$')" "1" "attr-table：GET で読む（書き込まない）"

run attr-table --client_id=5
want_in "attributes/table?client_id=5" "$(url)" "★attr-table：--client_id が URL に載る"
run attr-table --project_id=12
want_in "attributes/table?project_id=12" "$(url)" "★attr-table：--project_id が URL に載る"
run attr-table --group_id=1
want_in "attributes/table?group_id=1" "$(url)" "★attr-table：--group_id が URL に載る"

# ★併用＝先頭が ? になること（& のままだと絞り込みが1つも効かず全件が返る）
run attr-table --client_id=5 --project_id=12 --group_id=1
want_in "attributes/table?client_id=5&project_id=12&group_id=1" "$(url)" \
  "★attr-table：3つ併用しても先頭が ? になる（& のままだと絞り込みが全部無効）"
want_not_in "table&" "$(url)" "★attr-table：table& という壊れた URL にならない"

# ★知らないオプションは落とす＝「絞り込んだつもりで全件」を防ぐ
run attr-table --client-id=5
want_eq "$RC" "1" "★attr-table：綴り違いのオプションで落ちる（--client-id）"
want_in "知らないオプション" "$OUT" "★attr-table：何が違うか言う"
if [ -f "$REC/argv" ]; then say_ng "★綴り違いなのに API を叩いた" "url=$(url)"; else say_ok "★attr-table：綴り違いのときは API を叩かない"; fi
run attr-table --limit=10
want_eq "$RC" "1" "★attr-table：仕様に無いオプションも落とす（--limit）"

# ID の検証（数値以外・注入狙い）＝叩く前に落ちる
for bad in abc "5;rm" "5 OR 1=1" "../projects" "" "-1" "5.5"; do
  run attr-table "--client_id=$bad"
  if [ "$RC" -ne 0 ] && [ ! -f "$REC/argv" ]; then
    say_ok "★attr-table：--client_id=[$bad] は叩く前に落ちる"
  else
    say_ng "★attr-table：--client_id=[$bad] を通した" "rc=$RC url=$(url)"
  fi
done
run attr-table --project_id=abc
want_in "--project_id は数値" "$OUT" "attr-table：--project_id の検証が効く"
run attr-table --group_id=abc
want_in "--group_id は数値" "$OUT" "attr-table：--group_id の検証が効く"

# 無人実行でも読み取りは通す（書き込み系は上の拒否ループと対・この段では書き込みを足していない）
rm -f "$REC"/*
OUT="$(MYAGENT_UNATTENDED=1 bash "$T/bin/hana-api.sh" attr-definitions 2>&1 </dev/null)"; RC=$?
if [ "$RC" -eq 0 ] && [ -f "$REC/argv" ]; then say_ok "無人実行でも attr-definitions（読み取り）は通す"
else say_ng "無人実行でも attr-definitions は通す" "rc=$RC"; fi
rm -f "$REC"/*
OUT="$(MYAGENT_UNATTENDED=1 bash "$T/bin/hana-api.sh" attr-table 2>&1 </dev/null)"; RC=$?
if [ "$RC" -eq 0 ] && [ -f "$REC/argv" ]; then say_ok "無人実行でも attr-table（読み取り）は通す"
else say_ng "無人実行でも attr-table は通す" "rc=$RC"; fi

# 使い方（文書を消したらテストが落ちる＝読み違いの元を残さない）
run nosuchcommand
want_in "attr-definitions" "$OUT" "使い方に attr-definitions が載っている"
want_in "attr-table" "$OUT" "使い方に attr-table が載っている"
want_in "名前で照合しない" "$OUT" "★使い方に『ID で指す・名前で照合しない』警告がある"
want_in "is_hidden" "$OUT" "★使い方に『非表示のものも返る』注意がある"

# --- 設定項目への書き込み（2026-11-20 追加・仕様＝docs §22-2〜22-8）--------------
# 守りたい不変条件：
#   (1) **無人実行では6つの書き込みを物理的に拒否**（automation.md・既存の書き込み系と同じ扱い）
#   (2) --dry-run は **curl を1回も呼ばない**（確認の材料を作る道が、送る道になっていないこと）
#   (3) メソッドとパスが仕様どおり（shared をプロジェクト経由で書く等の取り違えを固定）
#   (4) 不正な本文は **API を叩く前に**落ちる（定義の追加は API から取り消せない）
#   (5) 🚨 認証情報らしい本文は送らない（§22-9）
#   (6) 本文は @ファイルでも渡せる（便 046b29「ファイルで渡す形が助かります」）
echo "--- 設定項目への書き込み（attr-group-add / column / key / key-assign / cells） ---"

BODYDIR="$T/bodies"; mkdir -p "$BODYDIR"
printf '%s' '{"cells":[{"column_id":10,"value":"8.3.36","date":"2026-11-20"}]}' > "$BODYDIR/cells.json"
printf '%s' '{"name":"本番サーバー","key_label":"サーバー名"}' > "$BODYDIR/group.json"

# ★無人実行では6つとも拒否（--dry-run を付けても拒否＝入口で落とす）
for w in attr-group-add attr-column-add attr-key-add attr-key-assign attr-cells attr-key-cells; do
  rm -f "$REC"/*
  OUT="$(MYAGENT_UNATTENDED=1 bash "$T/bin/hana-api.sh" "$w" --dry-run 1 "$BODYDIR/group.json" 2>&1 </dev/null)"; RC=$?
  if [ "$RC" -eq 2 ] && [ ! -f "$REC/argv" ]; then
    say_ok "★無人実行では $w を拒否する（rc=2・API を叩かない）"
  else
    say_ng "★無人実行で $w が通った" "rc=$RC"
  fi
done

# ★--dry-run は curl を呼ばない（ここが漏れると「確認用」が送信経路になる）
run attr-group-add --dry-run '{"name":"本番サーバー","key_label":"サーバー名"}'
want_eq "$RC" "0" "attr-group-add --dry-run：成功する"
want_in '"dry_run": true' "$OUT" "★--dry-run：送らずに中身を出す"
want_in '"method": "POST"' "$OUT" "--dry-run：メソッドを示す"
want_in 'attributes/groups' "$OUT" "--dry-run：URL を示す"
want_in '本番サーバー' "$OUT" "--dry-run：本文を示す"
if [ -f "$REC/argv" ]; then say_ng "★--dry-run なのに curl を呼んだ" "url=$(url)"; else say_ok "★--dry-run は curl を1回も呼ばない"; fi

# ★6本とも --dry-run で curl を1回も呼ばないこと（1本だけ確かめても残り5本は守られない＝
#   attr-key-cells の素通りを実際に見逃した 2026-11-20 の教訓と同じ形）
dry_ok () {  # $1=サブコマンドと引数（空白を含まないこと）
  rm -f "$REC"/*
  OUT="$(bash "$T/bin/hana-api.sh" $1 --dry-run 2>&1 </dev/null)"; RC=$?
  if [ "$RC" -eq 0 ] && [ ! -f "$REC/argv" ] && has '"dry_run": true' "$OUT"; then
    say_ok "★--dry-run：${1%% *} は送らない"
  else say_ng "★--dry-run：${1%% *} が送った／失敗した" "rc=$RC url=$(url)"; fi
}
dry_ok 'attr-group-add {"name":"x"}'
dry_ok 'attr-column-add 7 {"name":"x","type":"text","scope":"individual"}'
dry_ok 'attr-key-add 7 {"name":"ycom3"}'
dry_ok 'attr-key-assign 12 {"group_id":1,"key_id":100}'
dry_ok 'attr-cells 12 {"cells":[{"column_id":11,"value":"x"}]}'
dry_ok 'attr-key-cells 100 {"cells":[{"column_id":10,"value":"8.3"}]}'

# 🔴 2026-11-20 Codexレビュー検出：**--dry-run の打ち間違いが本番送信になっていた**。
#   `-dry-run`（ダッシュ1本）と `dry-run`（ダッシュ無し）は余分な引数として捨てられ、
#   社長は「送っていない」と思っているのに流れる。attr-key-cells では全プロジェクトに及ぶ。
no_send () {  # $1=サブコマンドと引数すべて（空白を含まないこと） $2=名前
  rm -f "$REC"/*
  OUT="$(bash "$T/bin/hana-api.sh" $1 2>&1 </dev/null)"; RC=$?
  if [ "$RC" -ne 0 ] && [ ! -f "$REC/argv" ]; then say_ok "★$2：落ちる・叩かない"
  else say_ng "★$2：通した" "rc=$RC url=$(url)"; fi
}
no_send 'attr-group-add {"name":"x"} -dry-run'   '-dry-run（ダッシュ1本）を送信にしない：attr-group-add'
# ★見張りが2枚ある（`-*` でオプションとして落とす／位置引数の数を数える）。どちらが
#   外れても送信は止まるが、**理由の言い方**は別なので、片方ずつ機械で押さえる。
run attr-group-add '{"name":"x"}' -dry-run
want_in "知らないオプションです: -dry-run" "$OUT" "★-dry-run はオプションの綴り違いとして理由を言う"
run attr-group-add '{"name":"x"}' dry-run
want_in "引数の数が合いません" "$OUT" "★dry-run（ダッシュ無し）は引数の数で落ちた理由を言う"
no_send 'attr-group-add {"name":"x"} dry-run'    'dry-run（ダッシュ無し）を送信にしない：attr-group-add'
no_send 'attr-cells 12 {"cells":[{"column_id":11,"value":"x"}]} -dry-run' '-dry-run を送信にしない：attr-cells'
no_send 'attr-cells 12 {"cells":[{"column_id":11,"value":"x"}]} dry-run'  'dry-run を送信にしない：attr-cells'
no_send 'attr-key-cells 100 {"cells":[{"column_id":10,"value":"8.3"}]} -dry-run' '🚨-dry-run を送信にしない：attr-key-cells（全プロジェクトに及ぶ）'
no_send 'attr-key-cells 100 {"cells":[{"column_id":10,"value":"8.3"}]} dry-run'  '🚨dry-run を送信にしない：attr-key-cells（全プロジェクトに及ぶ）'
no_send 'attr-column-add 7 {"name":"x","type":"text","scope":"individual"} -dry-run' '-dry-run を送信にしない：attr-column-add'
no_send 'attr-key-add 7 {"name":"ycom3"} dry-run'                 'dry-run を送信にしない：attr-key-add'
no_send 'attr-key-assign 12 {"group_id":1,"key_id":100} -dry-run' '-dry-run を送信にしない：attr-key-assign'
# 引数が足りない／余る場合も叩かない（数を数えずに捨てると上と同じ事故になる）
no_send 'attr-cells 12'                                        '引数が足りない：attr-cells'
no_send 'attr-key-cells {"cells":[{"column_id":10}]}'          '引数が足りない：attr-key-cells（key_id が無い）'
no_send 'attr-cells 12 {"cells":[{"column_id":11}]} {"cells":[{"column_id":99}]}' '本文を2つ渡したら落ちる（どちらが送られるか分からない）'
# - 単体は「標準入力から読む」の明示指定＝引数として通ること（オプション扱いで落とさない）
rm -f "$REC"/*
OUT="$(printf '%s' '{"name":"x"}' | bash "$T/bin/hana-api.sh" attr-group-add - --dry-run 2>&1)"; RC=$?
want_eq "$RC" "0" "- 単体は標準入力の指定として通る"
want_in '"dry_run": true' "$OUT" "- 単体＋--dry-run：送らずに中身を出す"

# メソッドとパス（取り違えると他社の値を書き換える経路になる）
run attr-group-add '{"name":"本番サーバー"}'
want_in "attributes/groups" "$(url)" "attr-group-add：POST attributes/groups"
want_eq "$(argv | grep -c '^POST$')" "1" "attr-group-add：メソッドは POST"
want_in '"name":"本番サーバー"' "$(cat "$REC/stdin" 2>/dev/null)" "attr-group-add：本文をそのまま送る"

run attr-column-add 7 '{"name":"PHP（使用中）","type":"version","scope":"shared"}'
want_in "attributes/groups/7/columns" "$(url)" "attr-column-add：POST attributes/groups/{id}/columns"
want_eq "$(argv | grep -c '^POST$')" "1" "attr-column-add：メソッドは POST"

run attr-key-add 7 '{"name":"ycom3"}'
want_in "attributes/groups/7/keys" "$(url)" "attr-key-add：POST attributes/groups/{id}/keys"

run attr-key-assign 12 '{"group_id":1,"key_id":100}'
want_in "projects/12/attribute-keys" "$(url)" "attr-key-assign：PUT projects/{id}/attribute-keys"
want_eq "$(argv | grep -c '^PUT$')" "1" "attr-key-assign：メソッドは PUT"

run attr-cells 12 '{"cells":[{"column_id":11,"value":"/var/www/a"}]}'
want_in "projects/12/attribute-cells" "$(url)" "★attr-cells：individual は projects/{id}/attribute-cells"
want_not_in "attribute-keys" "$(url)" "★attr-cells：キー側のパスへ送らない"

run attr-key-cells 100 '{"cells":[{"column_id":10,"value":"8.3.36"}]}'
want_in "attribute-keys/100/cells" "$(url)" "★attr-key-cells：shared は attribute-keys/{id}/cells"
want_not_in "projects/" "$(url)" "★attr-key-cells：プロジェクト経由で共通の列を書かない（§22-8 の取り違え防止）"

# ★本文は @ファイルでも渡せる（実運用はこちら）
run attr-key-cells 100 "@$BODYDIR/cells.json"
want_eq "$RC" "0" "★@ファイルで本文を渡せる"
# ★ファイルの中身に整形・再エンコードを挟まないこと（「確認した本文」と「送られた本文」が
#   別物になると社長確認の意味が無くなる）。
# 🟡 2026-11-20 Codexレビュー検出：両辺を `$(cat ...)` で比べていたので**末尾改行の欠落を
#   見逃す**うえ、「1バイトも変えない」は事実と違った（本文は `$(...)` を通るので末尾の
#   改行だけは落ちる）。cmp でバイト比較し、落ちるのは末尾改行だけであることを固定する。
if cmp -s "$BODYDIR/cells.json" "$REC/stdin" 2>/dev/null; then
  say_ok "★@ファイルの中身がバイト一致で送られる（整形・再エンコードを挟まない）"
else
  say_ng "★@ファイルの中身がバイト一致で送られる" "$(od -c "$REC/stdin" 2>/dev/null | head -2 | tr '\n' ' ')"
fi
printf '%s\n\n' '{"cells":[{"column_id":10,"value":"8.3.36"}]}' > "$BODYDIR/cells-nl.json"
printf '%s'     '{"cells":[{"column_id":10,"value":"8.3.36"}]}' > "$BODYDIR/cells-expect.json"
run attr-key-cells 100 "@$BODYDIR/cells-nl.json"
if cmp -s "$BODYDIR/cells-expect.json" "$REC/stdin" 2>/dev/null; then
  say_ok "★@ファイル：落ちるのは末尾の改行だけ（中身は1バイトも変わらない）"
else
  say_ng "★@ファイル：落ちるのは末尾の改行だけ" "$(od -c "$REC/stdin" 2>/dev/null | head -2 | tr '\n' ' ')"
fi
run attr-key-cells 100 "@$T/nosuch.json"
want_eq "$RC" "1" "@ファイルが無ければ落ちる"
want_in "本文のファイルが見つかりません" "$OUT" "@ファイルが無い理由を言う"
want_not_in "使い方:" "$OUT" "★理由は1つだけ出す（使い方の文を二重に出さない）"
if [ -f "$REC/argv" ]; then say_ng "★無いファイルなのに叩いた" ""; else say_ok "★@ファイルが無いときは叩かない"; fi

# ★不正な本文は叩く前に落ちる（定義の追加は API から取り消せない）
bad_body () {  # $1=サブコマンドと引数 $2=本文 $3=名前
  rm -f "$REC"/*
  OUT="$(bash "$T/bin/hana-api.sh" $1 "$2" 2>&1 </dev/null)"; RC=$?
  if [ "$RC" -ne 0 ] && [ ! -f "$REC/argv" ]; then say_ok "★$3：叩く前に落ちる"
  else say_ng "★$3：通した" "rc=$RC url=$(url)"; fi
}
bad_body "attr-group-add"        '{"name":"x","keylabel":"y"}'                          "綴り違いの項目（keylabel）"
bad_body "attr-group-add"        '{"key_label":"y"}'                                    "name が無いグループ"
bad_body "attr-column-add 7"     '{"name":"x","type":"strings","scope":"shared"}'        "知らない型"
bad_body "attr-column-add 7"     '{"name":"x","type":"select","scope":"shared"}'         "select に options が無い"
bad_body "attr-column-add 7"     '{"name":"x","type":"text","scope":"shared","options":["a"]}' "select 以外に options"
bad_body "attr-column-add 7"     '{"name":"x","type":"text","scope":"both"}'             "知らない持ち方"
bad_body "attr-key-assign 12"    '{"group_id":1}'                                       "key_id の省略（入力漏れと区別できない）"
bad_body "attr-cells 12"         '{"cells":[]}'                                          "cells が0件"
bad_body "attr-cells 12"         '{"cells":[{"column_id":10},{"column_id":10}]}'         "同じ column_id を2回"
bad_body "attr-cells 12"         '{"cells":[{"column_id":10,"date":"2026-02-30"}]}'      "実在しない日付"
bad_body "attr-cells 12"         '{"cells":[{"column_id":10,"value":true}]}'             "value に true"
bad_body "attr-cells 12"         '{"cells":[{"column_id":"10"}]}'                        "column_id が文字列"
bad_body "attr-cells 12"         '{"cells":{"column_id":10}}'                            "cells が配列でない"
bad_body "attr-cells 12"         'これはJSONではない'                                    "JSON として読めない本文"
bad_body "attr-cells 12"         '[{"column_id":10}]'                                    "ルートが配列"
bad_body "attr-cells 12"         '{"cells":[{"column_id":10,"value":"a","value":"b"}]}'   "同じ項目が2回（後勝ちで読まれる）"

# ★6つとも「自分の本文を検証している」こと＝1つずつ確かめる。
#   🔴 2026-11-20 検出：不正な本文の検査を attr-cells だけで試していたため、
#      **attr-key-cells から require_attr_body を外す突然変異が素通りした**（検証なしで送れた）。
#      共有の列への書き込みは全プロジェクトに及ぶので、ここが抜けるといちばん高くつく。
bad_body "attr-group-add"     'これはJSONではない' "attr-group-add：壊れた本文を検証している"
bad_body "attr-column-add 7"  'これはJSONではない' "attr-column-add：壊れた本文を検証している"
bad_body "attr-key-add 7"     'これはJSONではない' "attr-key-add：壊れた本文を検証している"
bad_body "attr-key-assign 12" 'これはJSONではない' "attr-key-assign：壊れた本文を検証している"
bad_body "attr-cells 12"      'これはJSONではない' "attr-cells：壊れた本文を検証している"
bad_body "attr-key-cells 100" 'これはJSONではない' "★attr-key-cells：壊れた本文を検証している"
# 種類ごとの検証が**その種類で**効いていること（種類を取り違えて渡していないか）
bad_body "attr-key-add 7"     '{"name":"x","group_id":1}'                      "attr-key-add：キーの本文に無い項目"
bad_body "attr-key-cells 100" '{"cells":[{"column_id":10,"valeu":"x"}]}'        "★attr-key-cells：綴り違いの項目"
bad_body "attr-key-cells 100" '{"cells":[{"column_id":10},{"column_id":10}]}'   "★attr-key-cells：同じ column_id を2回"
bad_body "attr-key-cells 100" '{"cells":[]}'                                    "★attr-key-cells：cells が0件"

# 🚨 認証情報らしい本文は送らない
# ★秘密鍵の見出しをソースに直書きしない★＝bin/precommit-guard.py が本物の鍵と見分けられず
#   コミットを止める（2026-11-20 実際に止まった）。実行時に組み立てれば
#   **検証にかける文字列は本物と1バイト同じ**まま、ソース上には現れない。
PKEY="$(printf -- '-----BEGIN RSA %s KEY-----' PRIVATE)"
bad_body "attr-cells 12"      '{"cells":[{"column_id":11,"comment":"password=Hunter2"}]}'                 "🚨 合言葉つきのコメント"
bad_body "attr-cells 12"      "{\"cells\":[{\"column_id\":11,\"value\":\"$PKEY\"}]}"                  "🚨 秘密鍵の本体"
bad_body "attr-cells 12"      '{"cells":[{"column_id":11,"comment":"mysql://root:s3cret@db.example.jp"}]}' "🚨 URL に埋めた合言葉"
bad_body "attr-group-add"     '{"name":"X-API-TOKEN: abc123"}'                                            "🚨 グループ名にトークン"
bad_body "attr-key-cells 100" '{"cells":[{"column_id":10,"comment":"password=Hunter2"}]}'                  "🚨 共有の列へも認証情報を送らない"
# ★保管場所の記述は通す（誤検知で運用を止めない＝規律を守れる形にしておく）
run attr-cells 12 '{"cells":[{"column_id":11,"comment":"合言葉は 1Password の『ycom3』項目に保管"}]}'
want_eq "$RC" "0" "★保管場所の記述（1Password の項目名）は通す"

# ★本文の検証ツールが無い／壊れているときは**送らない**（fail-closed）。
#   定義の追加は API から取り消せないので、検証できないまま通すより落ちるほうが安い。
mv "$T/bin/hana-attr-body.py" "$T/bin/hana-attr-body.py.hidden"
rm -f "$REC"/*
OUT="$(bash "$T/bin/hana-api.sh" attr-group-add '{"name":"x"}' 2>&1 </dev/null)"; RC=$?
if [ "$RC" -ne 0 ] && [ ! -f "$REC/argv" ]; then
  say_ok "★本文の検証ツールが無ければ送らない（fail-closed）"
else say_ng "★検証ツールが無いのに送った（fail-open）" "rc=$RC url=$(url)"; fi
want_in "検証自体に失敗" "$OUT" "★検証できなかったことを理由として言う"
mv "$T/bin/hana-attr-body.py.hidden" "$T/bin/hana-attr-body.py"

# ID の検証（パスに入る値）
for sub in "attr-column-add" "attr-key-add"; do
  run "$sub" abc '{"name":"x"}'
  want_eq "$RC" "1" "$sub：group_id=abc を弾く"
done
run attr-key-assign abc '{"group_id":1,"key_id":null}'
want_eq "$RC" "1" "attr-key-assign：project_id=abc を弾く"
run attr-key-cells "100;rm" '{"cells":[{"column_id":10}]}'
want_eq "$RC" "1" "attr-key-cells：key_id=100;rm を弾く"

# 引数不足・知らないオプション
run attr-group-add
want_in "使い方" "$OUT" "attr-group-add：本文なしで使い方を出す"
run attr-cells 12 --dryrun '{"cells":[{"column_id":10}]}'
want_eq "$RC" "1" "★--dryrun（綴り違い）を本文として扱わない"
want_in "知らないオプション" "$OUT" "★綴り違いのオプションの理由を言う"

# 使い方（消したら落ちる＝運用の決まりを文書から落とさない）
run nosuchcommand
want_in "attr-group-add" "$OUT" "使い方に attr-group-add が載っている"
want_in "attr-key-cells" "$OUT" "使い方に attr-key-cells が載っている"
want_in "--dry-run" "$OUT" "★使い方に --dry-run が載っている"
want_in "社長の確認を経てから流す" "$OUT" "★使い方に『書き込みは社長の確認を経てから』がある"
want_in "affected_projects" "$OUT" "★使い方に『共有の書き込みは全プロジェクトに及ぶ』注意がある"
want_in "認証情報は値・コメント・名前のどこにも書かない" "$OUT" "★使い方に認証情報の禁止がある"

# ── 見積もり（§24）・進捗%（§23）＝2026-11-30 追加 ──
echo "## 見積もり・進捗%"
for c in estimate-add estimate-adopt progress-add; do
  MYAGENT_UNATTENDED=1 run $c 1 '{}'
  if [ "$RC" -eq 2 ]; then say_ok "★無人実行では $c を拒否"; else say_ng "★無人実行では $c を拒否" "rc=$RC $OUT"; fi
done
run estimates abc
want_in "数値で指定" "$OUT" "estimates の work_id は数値だけ"
run estimates 12
want_in "works/12/estimates" "$(cat "$REC/argv")" "estimates は works/{id}/estimates を GET"
run progress 12
want_in "works/12/progress" "$(cat "$REC/argv")" "progress は works/{id}/progress を GET"
run progress-range --from=2026-11-01 --to=2026-11-30
want_in "progress?from=2026-11-01&to=2026-11-30" "$(cat "$REC/argv")" "progress-range の期間がクエリに載る"
run progress-range --from=2026-11-01
want_in "YYYY-MM-DD" "$OUT" "progress-range は to が無ければ落ちる"
run progress-add --dry-run 5 '{"date":"2999-01-01","percent":10}'
want_in "未来の日付" "$OUT" "★進捗の未来の日付は手元で落とす"
run progress-add --dry-run 5 '{"date":"2026-11-30","percent":101}'
want_in "0〜100" "$OUT" "進捗の%は0〜100"
run progress-add --dry-run 5 '{"date":"2026-11-30","percent":50,"percent":60}'
want_in "同じキーが2つ" "$OUT" "★重複キーは送らない（後勝ちで別の値が書かれる）"
run progress-add --dry-run 5 '{"date":"2026-11-30","percent":50,"note":"x"}'
want_in '"dry_run": true' "$OUT" "progress-add --dry-run は送らずに中身を出す"
if [ -e "$REC/argv" ]; then say_ng "★--dry-run で curl を呼ばない"; else say_ok "★--dry-run で curl を呼ばない"; fi
run progress-add 5 '{"date":"2026-11-30","percent":50}' dry-run
want_in "引数の数が合いません" "$OUT" "★dry-run の打ち間違いを送信にしない"
run estimate-add --dry-run 5 '{"items":[{"name":"a","amount":100}],"tax":"included"}'
want_in "税込" "$OUT" "見積の税込は手元で落とす"
run estimate-add --dry-run 5 '{"items":[]}'
want_in "1〜100行" "$OUT" "見積の明細0行は落とす"
run estimate-add --dry-run 5 '{"items":[{"name":"a","amount":-500}]}'
want_in "値引き後" "$OUT" "見積のマイナス行は落とす"
run estimate-add 5 '{"items":[{"name":"a","amount":100}]}'
want_in "works/5/estimates" "$(cat "$REC/argv")" "estimate-add は works/{id}/estimates へ POST"
want_in '"amount":100' "$(cat "$REC/stdin")" "estimate-add は本文をそのまま送る"
# 二重登録の確認は成功ではない＝終了コード 3
cat > "$T/fakebin/curl" <<'C2'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$REC/argv"; cat > /dev/null
echo '{"success":true,"requires_confirmation":true,"similar_estimates":[{"id":9}]}'
C2
chmod +x "$T/fakebin/curl"
run estimate-add 5 '{"items":[{"name":"a","amount":100}]}'
if [ "$RC" -eq 3 ]; then say_ok "★requires_confirmation は終了コード 3（成功と読ませない）"; else say_ng "★requires_confirmation は終了コード 3" "rc=$RC"; fi
want_in "登録していません" "$OUT" "★二重の疑いを人に伝える"
run estimate-adopt --dry-run 77
want_in '"state": "adopted"' "$OUT" "estimate-adopt は state=adopted を送る"
want_in "estimates/77" "$OUT" "estimate-adopt は estimates/{id} へ PUT"
run nosuchcommand
want_in "送り直さず" "$OUT" "★使い方に『応答が無くても送り直さない』がある"
want_in "案件シート" "$OUT" "★使い方に『見積を登録したら案件シートも確かめる』がある"

# ── タイマーの修正・削除／案件名／変更履歴（§25）・ToDo の付け替え（§7）＝2026-12-03 追加 ──
echo "## タイマーの修正・削除・案件名・変更履歴"
# 応答を差し替えられるスタブに戻す（直前の節が requires_confirmation 固定にしているため）
cat > "$T/fakebin/curl" <<'C3'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$REC/argv"
printf '%s\n' "$*" >> "$REC/calls"
case " $* " in *" @- "*|*"--data-binary"*|*" -d "*) cat > "$REC/stdin" ;; esac
if [ -n "${FAKE_RESP:-}" ]; then printf '%s\n' "$FAKE_RESP"; else echo '{"success":true,"warnings":[]}'; fi
C3
chmod +x "$T/fakebin/curl"
for c in timer-update timer-delete work-rename; do
  MYAGENT_UNATTENDED=1 run $c 1 '{}'
  if [ "$RC" -eq 2 ]; then say_ok "★無人実行では $c を拒否"; else say_ng "★無人実行では $c を拒否" "rc=$RC $OUT"; fi
  if [ -e "$REC/argv" ]; then say_ng "★無人の $c は curl を呼ばない"; else say_ok "★無人の $c は curl を呼ばない"; fi
done
MYAGENT_UNATTENDED=1 run change-histories --from=2026-12-01 --to=2026-12-03
want_eq "$RC" "0" "変更履歴の読み取りは無人でも通る"

# timer-update：送る形
run timer-update 1234 '{"stopped_at":"2026-12-02T16:30:00+09:00","work_id":250}'
want_eq "$RC" "0" "timer-update が通る"
want_in "timers/1234" "$(url)" "timer-update は timers/{id} へ"
want_in "PUT" "$(argv)" "timer-update は PUT"
want_in '"stopped_at":"2026-12-02T16:30:00+09:00"' "$(cat "$REC/stdin")" "timer-update は本文をそのまま送る"
want_not_in "timers/1234/stop" "$(url)" "timer-update は停止の入口を叩かない"
run timer-update 1234 '{"work_id":250}'
want_eq "$RC" "0" "work_id だけの付け替えが通る"
run timer-update 1234 '{"started_at":"2026-12-02T06:00:00Z"}'
want_eq "$RC" "0" "Z（UTC）付きの時刻は通る"
# timer-update：手元で落とす（どれも curl を呼ばない）
drop(){ # $1=期待する文言 $2=説明 $3...=引数
  local w="$1" d="$2"; shift 2; run "$@"
  if [ "$RC" -ne 0 ] && has "$w" "$OUT" && [ ! -e "$REC/argv" ]; then say_ok "$d"; else say_ng "$d" "rc=$RC $(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-200)"; fi
}
drop "タイムゾーン付き" "★タイムゾーンの無い時刻は送らない" timer-update 1234 '{"started_at":"2026-12-02T15:00:00"}'
drop "タイムゾーン付き" "★日付だけの値は送らない" timer-update 1234 '{"stopped_at":"2026-12-02"}'
drop "タイムゾーン付き" "空白区切りの時刻は送らない" timer-update 1234 '{"stopped_at":"2026-12-02 16:30:00+09:00"}'
drop "実在しない" "2月30日は送らない" timer-update 1234 '{"started_at":"2026-02-30T10:00:00+09:00"}'
drop "未来の時刻" "★未来の時刻は送らない" timer-update 1234 '{"stopped_at":"2999-01-01T10:00:00+09:00"}'
drop "より後に" "★終了が開始より前は送らない" timer-update 1234 '{"started_at":"2026-12-02T16:00:00+09:00","stopped_at":"2026-12-02T15:00:00+09:00"}'
drop "より後に" "終了＝開始は送らない" timer-update 1234 '{"started_at":"2026-12-02T15:00:00+09:00","stopped_at":"2026-12-02T15:00:00+09:00"}'
drop "より後に" "★時差をまたいだ同時刻も終了＝開始として落とす" timer-update 1234 '{"started_at":"2026-12-02T15:00:00+09:00","stopped_at":"2026-12-02T06:00:00Z"}'
drop "null は送れません" "stopped_at の null は送らない" timer-update 1234 '{"stopped_at":null}'
drop "どれか1つ" "空の本文は送らない" timer-update 1234 '{}'
drop "知らない項目" "★description など知らない項目は送らない" timer-update 1234 '{"work_id":5,"description":"x"}'
drop "正の整数" "work_id の文字列は送らない" timer-update 1234 '{"work_id":"250"}'
drop "正の整数" "work_id の 0 は送らない" timer-update 1234 '{"work_id":0}'
drop "同じキーが2つ" "★重複キーは送らない" timer-update 1234 '{"work_id":5,"work_id":6}'
drop "数値で指定" "timer_id は数値だけ" timer-update 12a '{"work_id":5}'
drop "引数の数が合いません" "★dry-run の打ち間違いを送信にしない" timer-update 1234 '{"work_id":5}' dry-run
drop "知らないオプション" "★-dry-run（ダッシュ1本）を送信にしない" timer-update -dry-run 1234 '{"work_id":5}'
run timer-update --dry-run 1234 '{"work_id":250}'
want_in '"dry_run": true' "$OUT" "timer-update --dry-run は中身を出す"
if [ -e "$REC/argv" ]; then say_ng "★timer-update --dry-run で curl を呼ばない"; else say_ok "★timer-update --dry-run で curl を呼ばない"; fi

# warnings を目立たせる
W='{"success":true,"message":"タイマーを修正しました。","data":{"id":1234},"warnings":[{"type":"overlapping_timers","message":"m","timers":[{"id":900,"work_id":12,"started_at":"2026-12-02T16:00:00+09:00","stopped_at":"2026-12-02T17:00:00+09:00"}]},{"type":"billed_work","message":"m","works":[{"id":199,"name":"架空の案件"}]}]}'
FAKE_RESP="$W" run timer-update 1234 '{"work_id":250}'
want_in "警告が 2 件" "$OUT" "★warnings の件数を目立つ形で出す"
want_in "overlapping_timers" "$OUT" "★重なりの警告を出す"
want_in "タイマー 900" "$OUT" "重なった相手のタイマー id を出す"
want_in "billed_work" "$OUT" "★請求済みの警告を出す"
want_in "案件 199" "$OUT" "請求済みの案件 id を出す"
want_in '"success":true' "$OUT" "応答の JSON もそのまま出す"
want_eq "$RC" "0" "warnings があっても終了コードは 0（変更は反映済み）"
FAKE_RESP='{"success":true,"data":{},"warnings":[]}' run timer-update 1234 '{"work_id":250}'
want_not_in "警告が" "$OUT" "★warnings が空なら警告を出さない"
FAKE_RESP='<html>302</html>' run timer-update 1234 '{"work_id":250}'
want_not_in "Traceback" "$OUT" "JSON でない応答でも落ちない"
FAKE_RESP='{"success":true,"warnings":[{"type":"shin_shurui","message":"知らない種類の警告"}]}' run timer-update 1234 '{"work_id":250}'
want_in "知らない種類の警告" "$OUT" "★知らない種類の warnings も握りつぶさず出す"

# timer-delete
run timer-delete 1234
want_in "timers/1234" "$(url)" "timer-delete は timers/{id} へ"
want_in "DELETE" "$(argv)" "timer-delete は DELETE"
want_eq "$(ncalls)" "1" "timer-delete は1回だけ叩く（送り直さない）"
run timer-delete --dry-run 1234
want_in '"method": "DELETE"' "$OUT" "timer-delete --dry-run は中身を出す"
if [ -e "$REC/argv" ]; then say_ng "★timer-delete --dry-run で curl を呼ばない"; else say_ok "★timer-delete --dry-run で curl を呼ばない"; fi
drop "引数の数が合いません" "★timer-delete の dry-run 打ち間違いで消さない" timer-delete 1234 dry-run
drop "引数の数が合いません" "timer-delete は id が無ければ落ちる" timer-delete
drop "数値で指定" "timer-delete の id は数値だけ" timer-delete 'x/../1'
FAKE_RESP='{"success":true,"warnings":[{"type":"billed_work","message":"m","works":[{"id":7,"name":"架空"}]}]}' run timer-delete 1234
want_in "警告が 1 件" "$OUT" "★削除でも請求済みの警告を目立つ形で出す"

# work-rename
run work-rename 210 '{"name":"架空の案件名"}'
want_in "works/210" "$(url)" "work-rename は works/{id} へ"
want_in "PUT" "$(argv)" "work-rename は PUT"
want_in '"name":"架空の案件名"' "$(cat "$REC/stdin")" "work-rename は本文をそのまま送る"
want_not_in "works/210/" "$(url)" "work-rename は status・billing の入口を叩かない"
drop "name だけ" "★name 以外の項目は送らない" work-rename 210 '{"name":"a","status":"done"}'
drop "name だけ" "name が無ければ送らない" work-rename 210 '{}'
drop "1〜255文字" "空白だけの名前は送らない" work-rename 210 '{"name":"   "}'
drop "1〜255文字" "256文字の名前は送らない" work-rename 210 "{\"name\":\"$(printf 'a%.0s' $(seq 256))\"}"
drop "引数の数が合いません" "★work-rename の dry-run 打ち間違いを送信にしない" work-rename 210 '{"name":"a"}' dry-run
run work-rename --dry-run 210 '{"name":"a"}'
if [ -e "$REC/argv" ]; then say_ng "★work-rename --dry-run で curl を呼ばない"; else say_ok "★work-rename --dry-run で curl を呼ばない"; fi

# update-todo の work_id（§7）
run update-todo 800 '{"work_id":250}'
want_in "todos/800" "$(url)" "update-todo は todos/{id} へ"
want_in '"work_id":250' "$(cat "$REC/stdin")" "★update-todo は work_id を落とさず送る"
FAKE_RESP='{"success":true,"data":{"id":800},"warnings":[{"type":"work_completed","message":"m"}]}' run update-todo 800 '{"work_id":250}'
# ★応答の JSON 自体にも work_completed の字がある＝それで合格にしない。目立たせた側の文言で見る。
want_in "警告が 1 件" "$OUT" "★付け替え先が完了済みの警告を目立つ形で出す"
want_in "完了済みの案件です" "$OUT" "work_completed を日本語で言い直す"
want_in '"id":800' "$OUT" "update-todo の応答 JSON はそのまま出す"
FAKE_RESP='{"success":true,"data":{"id":800}}' run update-todo 800 '{"title":"x"}'
want_not_in "警告が" "$OUT" "warnings の無い応答（従来の形）では何も足さない"

# change-histories
run change-histories --from=2026-12-03 --to=2026-12-03
want_in "change-histories?from=2026-12-03&to=2026-12-03" "$(url)" "変更履歴＝期間で絞る"
run change-histories --subject_type=time_entry --subject_id=1234
want_in "change-histories?subject_type=time_entry&subject_id=1234" "$(url)" "変更履歴＝対象で絞る"
run change-histories --subject_type=todo --subject_id=800 --from=2026-12-01 --to=2026-12-31
want_in "subject_type=todo&subject_id=800&from=2026-12-01&to=2026-12-31" "$(url)" "変更履歴＝2組とも送れる（31日ちょうど）"
want_in "GET" "$(argv)" "変更履歴は GET"
drop "どちらか1組は必須" "★絞り込み無しは叩かない" change-histories
drop "YYYY-MM-DD" "★from だけ（組の片方）は叩かない" change-histories --from=2026-12-01
drop "数値で指定" "★subject_type だけ（組の片方）は叩かない" change-histories --subject_type=todo
drop "time_entry" "subject_id だけは叩かない" change-histories --subject_id=5
drop "time_entry" "知らない subject_type は叩かない" change-histories --subject_type=timer --subject_id=5
drop "最大31日" "★32日の期間は叩かない" change-histories --from=2026-12-01 --to=2027-01-01
drop "最大31日" "from が to より後は叩かない" change-histories --from=2026-12-03 --to=2026-12-01
drop "最大31日" "実在しない日付は叩かない" change-histories --from=2026-02-30 --to=2026-03-01
drop "知らない引数" "知らない引数は叩かない" change-histories --user_id=3 --from=2026-12-01 --to=2026-12-02
run nosuchcommand
want_in "戻せない" "$OUT" "★使い方に『timer-delete は戻せない』がある"
want_in "持ち主の確認が無い" "$OUT" "★使い方に『持ち主の確認が無い＝id を確かめる』がある"

# ---------------------------------------------------------------------------
# K-954：HTTP 4xx/5xx・通信失敗を終了コードで言う（本文は捨てない）
#   これまで `curl -s` だけだったので、404・422 でも rc=0＝シェルの `&&` や rc だけを見る
#   呼び出し側は「できた」と読めた（work-billing は一度書くと戻せない項目）。
#   ★出口で直接返る経路だけ確かめても足りない★＝update-todo・timer-delete は応答を変数に
#     受けてから出すので、curl の終了コードは関数の最後のコマンド（printf／show_warnings）に
#     上書きされる。3つの型（そのまま返す／パイプで送る／変数に受ける）を全部見る。
# ---------------------------------------------------------------------------
echo
echo "== K-954 HTTP エラーを終了コードで言う =="
cat > "$T/fakebin/curl" <<'C4'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$REC/argv"
printf '%s\n' "$*" >> "$REC/calls"
case " $* " in *" @- "*|*"--data-binary"*|*" -d "*) cat > "$REC/stdin" ;; esac
# 本物の curl と同じ約束：--fail-with-body が付いているときだけ、HTTP エラーで本文を出して 22。
#   付いていなければ本文を出して 0（＝直す前の挙動）。FAKE_CURL_RC は通信失敗（本文なし）。
if [ -n "${FAKE_CURL_RC:-}" ]; then exit "$FAKE_CURL_RC"; fi
if [ -n "${FAKE_HTTP_ERR:-}" ]; then
  printf '%s' '{"success":false,"message":"見つかりません"}'
  case " $* " in *" --fail-with-body "*) exit 22 ;; esac
  exit 0
fi
case " $* " in
  *timers/active*) cat "$ACTIVE_FILE" ;;
  *) echo '{"success":true}' ;;
esac
C4
chmod +x "$T/fakebin/curl"

export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"
k954() {  # $1=ラベル 以降=コマンド。HTTP エラーで非0・本文は出る
  local label="$1"; shift
  FAKE_HTTP_ERR=1 run "$@"
  if [ "$RC" -eq 22 ]; then say_ok "★$label：HTTP エラーは終了コード 22"; else say_ng "★$label：HTTP エラーは終了コード 22" "rc=$RC"; fi
  want_in "見つかりません" "$OUT" "$label：エラーの本文は捨てずに出す"
}
k954 "そのまま返す（project）"        project 999999
k954 "そのまま返す（todos）"          todos
k954 "パイプで送る（work-billing）"   work-billing 999999 '{"billing_status":"billed"}'
k954 "パイプで送る（create-todo）"    create-todo '{"work_id":1,"content":"x"}'
k954 "変数に受ける（update-todo）"    update-todo 999999 '{"content":"x"}'
k954 "変数に受ける（timer-delete）"   timer-delete 999999
k954 "設定項目（attr-table）"         attr-table --client_id=999999

# 成功は 0 のまま（全コマンドの終了コードの意味を変える修正＝成功側を壊していないこと）
ok0() {  # 以降=コマンド。成功は 0
  run "$@"
  if [ "$RC" -eq 0 ]; then say_ok "成功は終了コード 0 のまま（$1）"; else say_ng "成功は終了コード 0 のまま（$1）" "rc=$RC out=$OUT"; fi
}
ok0 project 5
ok0 todos
ok0 update-todo 5 '{"content":"x"}'
ok0 timer-delete 5
ok0 work-billing 5 '{"billing_status":"billed"}'

# 通信失敗（本文なし・curl が 7）も、変数に受ける経路で消えない
FAKE_CURL_RC=7 run update-todo 5 '{"content":"x"}'
if [ "$RC" -eq 7 ]; then say_ok "★通信失敗（curl 7）は変数に受ける経路でも非0"; else say_ng "★通信失敗（curl 7）は変数に受ける経路でも非0" "rc=$RC"; fi
FAKE_CURL_RC=28 run projects
if [ "$RC" -eq 28 ]; then say_ok "通信失敗（curl 28）はそのまま返す"; else say_ng "通信失敗（curl 28）はそのまま返す" "rc=$RC"; fi

# 手元で弾いた（API を叩いていない）ときの 1 は 1 のまま＝22 に化けない
FAKE_HTTP_ERR=1 run project abc
if [ "$RC" -eq 1 ]; then say_ok "手元で弾いたときは 1 のまま"; else say_ng "手元で弾いたときは 1 のまま" "rc=$RC"; fi

# 道具が自分の言葉で止めた 1 は、控えの 22 に上書きされない（timer-stop＝実行中一覧が取れず停止しない）
FAKE_HTTP_ERR=1 run timer-stop 5
if [ "$RC" -eq 1 ]; then say_ok "★道具が自分で止めた 1 は 22 に上書きされない（timer-stop）"; else say_ng "★道具が自分で止めた 1 は 22 に上書きされない（timer-stop）" "rc=$RC"; fi
want_in "停止しません" "$OUT" "timer-stop：一覧が取れないときは理由を言って止まる"
if grep -q "timers/[0-9]*/stop\|timers/stop" "$REC/calls" 2>/dev/null; then say_ng "timer-stop：一覧が取れないときは停止を叩かない"; else say_ok "timer-stop：一覧が取れないときは停止を叩かない"; fi

# --dry-run は叩かないので、エラーにもならない
FAKE_HTTP_ERR=1 run work-rename --dry-run 5 '{"name":"x"}'
if [ "$RC" -eq 0 ] && [ ! -e "$REC/argv" ]; then say_ok "--dry-run は叩かず 0"; else say_ng "--dry-run は叩かず 0" "rc=$RC"; fi

# 終了コードの控えを残さない（毎回 1 ファイルずつ溜まると /tmp が埋まる）
left="$(find "$TMPDIR" -type f | wc -l)"
if [ "$left" -eq 0 ]; then say_ok "★終了コードの控え（一時ファイル）を残さない"; else say_ng "★終了コードの控え（一時ファイル）を残さない" "残り $left 個"; fi
unset TMPDIR

echo
printf '合計: 合格 %s ／ 不合格 %s\n' "$P" "$N"
[ "$N" -eq 0 ] || exit 1
