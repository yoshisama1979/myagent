#!/bin/bash
# hana-tools API ラッパースクリプト
# 使い方: bash bin/hana-api.sh <コマンド> [オプション]

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ENV_FILE="$SCRIPT_DIR/../.env"

# .env読み込み（source せず、必要キーだけ安全に取り出す＝他行のクオート漏れ/スペースで壊れない）
if [ ! -f "$ENV_FILE" ]; then
  echo '{"success": false, "message": ".envファイルが見つかりません"}' >&2
  exit 1
fi
read_env() {  # $1=KEY を .env から取り出し、前後の引用符と末尾CRを除去（最初の一致のみ）
  local v
  v=$(grep -E "^[[:space:]]*$1=" "$ENV_FILE" 2>/dev/null | head -n1 | sed -E "s/^[[:space:]]*$1=//")
  v="${v%$'\r'}"
  v="${v#\"}"; v="${v%\"}"
  v="${v#\'}"; v="${v%\'}"
  printf '%s' "$v"
}
HANA_TOOLS_API_TOKEN="$(read_env HANA_TOOLS_API_TOKEN)"
HANA_TOOLS_BASE_URL="$(read_env HANA_TOOLS_BASE_URL)"
HANA_TOOLS_DEFAULT_USER_ID="$(read_env HANA_TOOLS_DEFAULT_USER_ID)"

if [ -z "$HANA_TOOLS_API_TOKEN" ] || [ "$HANA_TOOLS_API_TOKEN" = "your-token-here" ]; then
  echo '{"success": false, "message": ".envにAPIトークンを設定してください"}' >&2
  exit 1
fi

BASE_URL="${HANA_TOOLS_BASE_URL:-https://stg.hana-tools.com}"

# ★ 送り先は https のみ。★ここは「証明書の検証を切らない」と同じ穴を塞ぐ2枚目★
#   全 curl から `-k`（--insecure）を外しても、`HANA_TOOLS_BASE_URL` に http:// を書けば
#   API トークン（-H X-API-TOKEN）は**平文で経路に流れる**＝偽サーバどころか盗聴で足りる。
#   BASE_URL は環境ごとに変わる前提の値なので、規約ではなく機械で落とす（2026-08-17 Codexレビュー🔴）。
#   自己署名・社内CA・TLS復号プロキシ配下で通らない場合も `-k` を戻さず、CA を渡して解決すること。
case "$BASE_URL" in
  https://*) ;;
  *)
    echo '{"success": false, "message": "HANA_TOOLS_BASE_URL は https:// で始まる必要があります（http だとAPIトークンが平文で流れます）"}' >&2
    exit 1
    ;;
esac

# --- 共通ヘルパー ---

# 数値ID検証：^[0-9]+$ 以外は弾く（URL パス/クエリへの注入防止）
require_int() {
  local val="$1" name="$2"
  if ! [[ "$val" =~ ^[0-9]+$ ]]; then
    echo "{\"success\": false, \"message\": \"$name は数値で指定してください\"}" >&2
    exit 1
  fi
}

# 日付検証：YYYY-MM-DD 以外は弾く（URL クエリへの注入防止＋422 を叩く前に手元で落とす）
require_date() {
  local val="$1" name="$2"
  if ! [[ "$val" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
    echo "{\"success\": false, \"message\": \"$name は YYYY-MM-DD 形式で指定してください\"}" >&2
    exit 1
  fi
}

# 請求状態の検証：本文の billing_status が3値でなければ API を叩く前に手元で落とす。
# ★ここを手元でも見る理由★＝この項目は **一度書くと未記録(null)へ戻せない**（2026-10-07 社長指示）。
#   綴り間違いは 422 で済むが、「通ってしまう値を間違えた」ときは取り返せないため、
#   受け付ける値をラッパー側にも明示しておく（最終的な権威はサーバ側の検証）。
#
# ⚠️ **JSON の構造検証を正規表現でやってはいけない**（2026-10-07 コミット前 Codex レビュー🔴）。
#    初版は `"billing_status"[[:space:]]*:[[:space:]]*"(3値)"` の包含検査にしていたが、
#    これは次の2つを通してしまう＝**検証した値と実際に書かれる値が違う**という、
#    この項目でいちばんやってはいけない形になっていた：
#      {"billing_status":"unbilled","billing_status":"billed"}
#        … 検査は先頭の unbilled に一致して通すが、PHP の json_decode は**後勝ち**＝billed が書かれる
#      {"billing_status":"paid","meta":{"billing_status":"billed"}}
#        … トップレベルは不正値なのに、入れ子の中の文字列に一致して通る
#    そこで JSON として読んで (1)妥当なJSON (2)ルートがオブジェクト (3)トップレベルに
#    billing_status がちょうど1個 (4)値が文字列 (5)3値のいずれか を構造で確かめる。
#    重複キーは `object_pairs_hook` でしか見えない（`json.loads` も `jq` も黙って畳む）。
# ⚠️ python3 が使えない等で検証そのものが失敗したら**通さず落とす**（不可逆な更新なので安全側へ倒す）。
require_billing_status() {
  local out
  if ! out=$(HANA_BILLING_JSON="$1" python3 - <<'PYEOF' 2>/dev/null
import json, os
ALLOWED = ("unbilled", "billed", "not_required")

def fail(msg):
    print(json.dumps({"success": False, "message": msg}, ensure_ascii=False))
    raise SystemExit(1)

def no_dup(pairs):
    keys = [k for k, _ in pairs]
    dups = sorted({k for k in keys if keys.count(k) > 1})
    if dups:
        fail("同じ項目が2回書かれています（" + " / ".join(dups)
             + "）。どちらが書かれるかはサーバ側の解釈に依るため実行しません")
    return dict(pairs)

try:
    body = json.loads(os.environ["HANA_BILLING_JSON"], object_pairs_hook=no_dup)
except SystemExit:
    raise
except ValueError as e:
    fail("本文が JSON として読めません（" + str(e) + "）")

if not isinstance(body, dict):
    fail("本文は JSON オブジェクト（{...}）で渡してください")
if "billing_status" not in body:
    fail("billing_status が本文にありません。unbilled / billed / not_required のいずれかが必須です"
         "（一度設定すると未記録=null には戻せません）")
v = body["billing_status"]
# isinstance は ALLOWED の包含検査と重複している（文字列でない値は ALLOWED に入らない）。
# 意図を明示するために残してあるだけで、挙動の担保ではない＝外しても落ちないことを mutation で確認済み。
if not isinstance(v, str) or v not in ALLOWED:
    fail("billing_status は unbilled / billed / not_required のいずれかです（渡された値: "
         + json.dumps(v, ensure_ascii=False) + "）")
PYEOF
  ); then
    # python 側は JSON1行を stdout に出して非0で終わる。それ以外（python3 が無い等）は定型文で落とす。
    case "$out" in
      \{*) printf '%s\n' "$out" >&2 ;;
      *)   echo '{"success": false, "message": "billing_status の検証自体に失敗しました（python3 が使えない可能性があります）。不可逆な更新なので実行しません"}' >&2 ;;
    esac
    exit 1
  fi
}

# API 呼び出しの唯一の出口。★ここに集約する理由が今回まさに実害になった★＝
#   証明書の検証を切る `-k` が12箇所に散っていたので、直すのも12箇所・
#   テストも「1本だけ直して残り11本が残る」形になりかけた（2026-08-17）。
#   TLS の設定・タイムアウト・CA の指定・認証ヘッダの隠し方を今後変えるときは、必ずここだけを触る。
#   ⚠️ トークンを -H（argv）で渡す既知の課題も、直すならここ1箇所で済む（mailbox.sh の --config 方式）。
# ⚠️ Accept: application/json は必須。無いと Laravel は検証エラー時に 422 JSON ではなく
#    **トップページへの 302 リダイレクト（HTML）** を返す。呼び出し側は JSON パースに失敗して
#    「API が落ちている」と誤読する（2026-09-03 に実際に発生＝ToDo 登録で user_id 欠落の 422 が
#    302 の HTML になり、サーバ障害と誤診して開発側へ問い合わせる寸前まで行った）。
# ★HTTP 4xx/5xx・通信失敗は終了コードで言う（K-954・2026-12-06）★
#   これまでは `curl -s` だけ＝404・422 でも rc=0 で、シェルの `&&` や rc だけを見る呼び出し側は
#   「できた」と読めた（work-billing の billing_status は一度書くと null に戻せない）。
#   ・`--fail-with-body`＝HTTP 400 以上で curl が 22 を返す。**本文は捨てない**（422 の理由が読める）。
#   ・★curl の rc を関数の戻り値だけに頼らない★＝update-todo・timer-delete などは応答を
#     `out="$(… | api_send …)"` で受けてから出すので、rc は後ろの printf／show_warnings に上書きされる。
#     `$(…)` の中はサブシェルなので変数でも持ち帰れない。→ **控えのファイルに書き、EXIT で拾う**。
#   ・手元で弾いた 1（引数の誤りなど）はそのまま 1。控えを見るのは「0 で終わろうとしたとき」だけ。
#   ⚠️ rc=0 でも「全部うまくいった」ではない＝類似名があると **200 で** 登録せずに返る
#      `requires_confirmation` は HTTP エラーではない。書き込みの成否は応答の success まで読む。
HANA_RC_FILE="$(mktemp "${TMPDIR:-/tmp}/hana-api-rc.XXXXXX" 2>/dev/null || true)"
finish() {
  local rc=$?
  if [ -n "$HANA_RC_FILE" ]; then
    if [ "$rc" -eq 0 ] && [ -s "$HANA_RC_FILE" ]; then
      rc="$(head -n 1 "$HANA_RC_FILE")"
      case "$rc" in ''|*[!0-9]*) rc=22 ;; esac
    fi
    rm -f "$HANA_RC_FILE"
  fi
  exit "$rc"
}
trap finish EXIT
note_rc() {   # $1=curl の終了コード。0 以外なら控えに残し、同じ値を返す
  if [ "$1" -ne 0 ] && [ -n "$HANA_RC_FILE" ]; then echo "$1" >> "$HANA_RC_FILE"; fi
  return "$1"
}
api_get() {   # $1=/api/external/ 以降のパス（クエリ込み可）
  curl -s --fail-with-body -X GET "$BASE_URL/api/external/$1" \
    -H "X-API-TOKEN: $HANA_TOOLS_API_TOKEN" \
    -H "Accept: application/json"
  note_rc $?
}
api_send() {  # $1=メソッド $2=パス $3=本文の渡し方（標準入力から読む）／本文は呼び出し側がパイプで渡す
  curl -s --fail-with-body -X "$1" "$BASE_URL/api/external/$2" \
    -H "X-API-TOKEN: $HANA_TOOLS_API_TOKEN" \
    -H "Content-Type: application/json" \
    -H "Accept: application/json" \
    "$3" @-
  note_rc $?
}
# ⚠️ $3 は今のところ `-d`（create-todo・chatwork）と `--data-binary`（update-todo・update-note）が
#    混在している。**挙動を変えないため、ここでは揃えずそのまま引き継いだ**（本コミットはリファクタ）。
#    `-d` は入力から改行を落とすので、揃えるなら --data-binary 側＝別途 A-NNN で起票する。

# --- API関数 ---

# クライアント一覧取得
get_clients() {
  api_get "clients"
}

# クライアント検索（部分一致）
# 引数: 検索キーワード（カンマ区切りでOR検索可）
search_clients() {
  local keyword="$1"
  if [ -z "$keyword" ]; then
    echo '{"success": false, "message": "検索キーワードを指定してください"}' >&2
    exit 1
  fi
  # 日本語対応: PHPでURLエンコード。
  # ⚠️ キーワードを PHP コードへ文字列展開してはいけない（`'` 一つで任意コード実行になる。
  #    2026-08-11 のテスト作成で検出＝`x'); echo shell_exec('id'); //` が実行できた）。
  #    値は**環境変数で渡す**（mailbox.sh の JSON 生成と同じ作法＝クォート崩れ・注入の同時防止）。
  local encoded
  encoded=$(HANA_SEARCH_Q="$keyword" php -r 'echo rawurlencode(getenv("HANA_SEARCH_Q"));')
  api_get "clients/search?q=$encoded"
}

# API 仕様書の取得（GET /docs・読み取り専用・2026-10-08 社長よりURLを受領）
# ★一次情報をここから引く★ 仕様を人の記憶や伝聞で書くと、エンドポイントの名前・必須項目・
#   既定値が食い違ったまま実装が進む（2026-10-07 のタイマー依頼は仕様が無いまま1日止まった）。
#   トークンを呼び出し側に見せずに仕様を読める経路にしておく＝これが無いと curl を手で組む必要があり、
#   その過程で .env の実値が画面・履歴に残る。
get_docs() {
  api_get "docs"
}

# 外注先一覧取得
get_outsources() {
  api_get "outsources"
}

# オフィス状況取得（3Dオフィス連携・読み取り専用）
# 全社員の「いま作業中か」「何の作業か」を返す。書き込み系は提供されない（タイマー操作不可）。
get_office_status() {
  api_get "office-status"
}

# 作業タイマー記録取得（読み取り専用・2026-08-27 社長がエンドポイントを新設）
# 引数: --from=YYYY-MM-DD（必須） --to=YYYY-MM-DD（必須） --user_id=N（任意・省略時は全ユーザー）
# office-status が「今この瞬間＋今日の合計」なのに対し、こちらは過去期間の明細を返す。
# ⚠️ 仕様上の注意（読み違えると集計が狂う）:
#   ・期間の帰属は「開始日時の暦日」＝23:30開始→翌1:00停止は<開始日>に丸ごと入る（日別分割はされない）
#   ・minutes は停止済み=開始→終了／実行中=開始→generated_at ＝実行中の値は取得時刻に依存する
#   ・ToDo ID は返らない（タイマーは案件 works 単位の記録＝ToDo との紐づけがデータに無い）
#   ・期間は最大200日・件数上限10,000件。超過は 422（期間を狭めるか user_id で絞る）
get_work_logs() {
  local from="" to="" uid="" params=""
  for arg in "$@"; do
    case "$arg" in
      --from=*)    from="${arg#*=}" ;;
      --to=*)      to="${arg#*=}" ;;
      --user_id=*) uid="${arg#*=}" ;;
    esac
  done
  require_date "$from" "--from"
  require_date "$to"   "--to"
  params="from=$from&to=$to"
  if [ -n "$uid" ]; then
    require_int "$uid" "--user_id"
    params="${params}&user_id=$uid"
  fi
  api_get "work-logs?$params"
}

# ToDo一覧取得
# オプション:
#   --user_id=N           作成者でフィルタ
#   --assignee_user_id=N  実質担当者でフィルタ（null=作成者担当の正規化済みデータも含む）
#   --work_id=N           特定案件のToDoのみ
#   --status=incomplete|completed|all
# user_id / assignee_user_id いずれも未指定の場合は HANA_TOOLS_DEFAULT_USER_ID を assignee_user_id に適用
get_todos() {
  local params=""
  local user_filter_set=false
  for arg in "$@"; do
    case "$arg" in
      --user_id=*)           params="${params}&user_id=${arg#*=}"; user_filter_set=true ;;
      --assignee_user_id=*)  params="${params}&assignee_user_id=${arg#*=}"; user_filter_set=true ;;
      --work_id=*)           params="${params}&work_id=${arg#*=}" ;;
      --status=*)            params="${params}&status=${arg#*=}" ;;
    esac
  done
  # ユーザー系フィルタが未指定時は assignee_user_id にデフォルト値を適用
  # （null=自分が担当の正規化済みデータも含めるため assignee_user_id を優先）
  if [ "$user_filter_set" = false ] && [ -n "$HANA_TOOLS_DEFAULT_USER_ID" ]; then
    params="${params}&assignee_user_id=$HANA_TOOLS_DEFAULT_USER_ID"
  fi
  # 先頭の&を?に置換
  if [ -n "$params" ]; then
    params="?${params:1}"
  fi
  api_get "todos${params}"
}

# ── 日付の規約（2026-08-25 社長承認・実測で確定）──────────────────────
# **渡すとき**：JST の日付をそのまま渡す        例 "due_date":"2026-08-28"
# **返るとき**：その JST 0時を UTC で表した形    例 "2026-08-27T15:00:00.000000Z"
#
# ⚠️ 返り値の**先頭10文字を切ってはいけない**。上の例なら "2026-08-27" となり
#    JST の実日付（8/28）より**1日前倒し**になる。期限を基準に督促を鳴らす仕組みでは、
#    期限当日のものを「昨日が期限」と言い、全件が1日早く鳴る（2026-08-25 に実際に起きた）。
#    読むときは必ず JST へ換算すること（tz付きで parse → astimezone(+09:00) → .date()）。
#    対象：due_date / next_work_date / completed_at / created_at / updated_at
# ─────────────────────────────────────────────────────────────

# ToDo登録
# 引数: JSON文字列 '{"work_id":3,"user_id":1,"assignee_user_id":2,"content":"タスク名",...}'
# 注: assignee_user_id を user_id と同値で指定するとサーバ側で null に正規化される
#     （「作成者が担当」の意味、未指定時と等価）
# --- プロジェクト／案件の登録 -------------------------------------------------
# ⚠️ どちらも **類似名があると登録せず** `requires_confirmation: true` を 200 で返す
#    （＝失敗ではない・この時点では登録されていない）。similar_* を人に見せて確認を取り、
#    それでも作るときだけ本文に "confirm": true を足して呼び直す。
#    ★ここを「エラーだから再送」で自動リトライしてはいけない★＝重複案件を量産する。
#    confirm は**真偽値**で送る（文字列 "true" は 422）。
create_project() {
  local json="$1"
  if [ -z "$json" ]; then
    echo '{"success": false, "message": "使い方: create-project <JSON>（project_name・client_id が必須）"}' >&2
    exit 1
  fi
  printf '%s' "$json" | api_send POST "projects" --data-binary
}

# 案件（work）＝プロジェクトにぶら下がる作業の単位。ToDo はさらにこの下に付く。
# ⚠️ due_date は **今日（Asia/Tokyo）より前だと 422**。過去日の案件は API からは作れない。
create_work() {
  local json="$1"
  if [ -z "$json" ]; then
    echo '{"success": false, "message": "使い方: create-work <JSON>（name・project_id が必須）"}' >&2
    exit 1
  fi
  printf '%s' "$json" | api_send POST "works" --data-binary
}

create_todo() {
  local json="$1"
  if [ -z "$json" ]; then
    echo '{"success": false, "message": "JSON引数が必要です"}' >&2
    exit 1
  fi
  echo "$json" | api_send POST "todos" -d
}

# Chatwork通知送信
# 引数: JSON文字列 '{"room_id":"123","message":"テスト"}'
send_chatwork() {
  local json="${1:-{}}"
  echo "$json" | api_send POST "chatwork/send-message" -d
}

# ToDo編集（PUT /todos/{id}）
# 引数: <todo_id> <JSON文字列>
# 送信したフィールドのみ部分更新。work_id（案件の付け替え）も送れる（2026-12 追加・docs §7／変更履歴に残る）。
# ⚠️ 定期タスクから作られた ToDo は別の案件へ付け替えられない＝全体が 422（ほかの項目も変わらない）。
# ⚠️ 付け替え先が完了済みの案件だと warnings に work_completed が付く＝show_warnings で目立たせる。
# ⚠️ 過去のタイマーは ToDo でなく案件に付いている＝ToDo を移しても元の案件のまま（必要なら timer-update）。
# completed_at に日付で完了、null で未完了に戻す。
# assignee_user_id を対象ToDoの作成者と同値 or 未指定なら null（=作成者が担当）に正規化される。
update_todo() {
  local id="$1"; shift
  local json="$1"
  if [ -z "$id" ] || [ -z "$json" ]; then
    echo '{"success": false, "message": "使い方: update-todo <todo_id> <JSON>"}' >&2
    exit 1
  fi
  require_int "$id" "todo_id"
  local out
  out="$(printf '%s' "$json" | api_send PUT "todos/$id" --data-binary)"
  printf '%s\n' "$out"
  show_warnings "$out"
}

# プロジェクト一覧取得（GET /projects）
# オプション: --client_id=N（特定クライアントのプロジェクトのみ。数値・1つだけ）
# レスポンスは client / works を含み、site_url・gsc_dataset 等のフルフィールド
get_projects() {
  local client_id=""
  for arg in "$@"; do
    case "$arg" in
      --client_id=*)
        if [ -n "$client_id" ]; then
          echo '{"success": false, "message": "--client_id は1つだけ指定してください"}' >&2
          exit 1
        fi
        client_id="${arg#*=}"
        require_int "$client_id" "client_id"
        ;;
    esac
  done
  local params=""
  [ -n "$client_id" ] && params="?client_id=$client_id"
  api_get "projects${params}"
}

# プロジェクト詳細取得（GET /projects/{id}）
# 引数: <project_id>
get_project() {
  local id="$1"
  if [ -z "$id" ]; then
    echo '{"success": false, "message": "project_id を指定してください"}' >&2
    exit 1
  fi
  require_int "$id" "project_id"
  api_get "projects/$id"
}

# プロジェクトメモ取得（GET /projects/{id}/notes）
# 引数: <project_id> [--user_id=N]
# shared（全体共有）＋ user_id 指定時は mine（個人メモ）を返す。無ければ null（404ではない）
get_project_notes() {
  local id="$1"; shift
  if [ -z "$id" ]; then
    echo '{"success": false, "message": "project_id を指定してください"}' >&2
    exit 1
  fi
  require_int "$id" "project_id"
  local user_id=""
  for arg in "$@"; do
    case "$arg" in
      --user_id=*)
        if [ -n "$user_id" ]; then
          echo '{"success": false, "message": "--user_id は1つだけ指定してください"}' >&2
          exit 1
        fi
        user_id="${arg#*=}"
        require_int "$user_id" "user_id"
        ;;
    esac
  done
  local params=""
  [ -n "$user_id" ] && params="?user_id=$user_id"
  api_get "projects/$id/notes${params}"
}

# プロジェクトメモ追加・更新（POST /projects/{id}/notes・upsert）
# 引数: <project_id> <JSON文字列>
# JSON 例: {"visibility":"shared","body":"<p>..</p>"}（private 時は user_id 必須）
#   任意: edit_summary / expected_version（楽観ロック・不一致は409） / edited_by_user_id
# body の HTML はサーバ側で常にサニタイズ（script/on*/javascript: 等は除去）
update_project_note() {
  local id="$1"; shift
  local json="$1"
  if [ -z "$id" ] || [ -z "$json" ]; then
    echo '{"success": false, "message": "使い方: update-note <project_id> <JSON>"}' >&2
    exit 1
  fi
  require_int "$id" "project_id"
  printf '%s' "$json" | api_send POST "projects/$id/notes" --data-binary
}

# --- 作業タイマーの操作（2026-10-08 社長が hana-tools 側を実装・仕様＝docs §21）-------------
# ⚠️ **ここで記録した時間はそのまま実績（損益計算・見積の根拠）に入る**（仕様書の注意）。
#    テスト目的の起動を本番で行わない。動作確認は `timers`（読み取り）で済ませる。
# ⚠️ 外部 API には「ログイン中の本人」が存在しないので、**開始時は user_id で持ち主を必ず指定する**。
#    トークンは全ユーザーのタイマーを操作でき、**停止には所有者チェックが無い**（仕様書明記）。
#    ＝誤って他人のタイマーを止められる。だから timer-stop は叩く前に実行中一覧で持ち主を確かめる。
# ⚠️ 同時起動は1ユーザー3本まで（超過は 400）。案件の状態は問わない（完了済み案件にも起動できる）。
# ⚠️ タイマーは **案件（work）単位**＝ToDo の番号は記録されない（仕様書 §21・work-logs も同じ）。
#    「どの ToDo の作業か」を残したいときは description に書く。

# 実行中の作業タイマー一覧（GET /timers/active・読み取り専用）
# オプション: --user_id=N（省略時は全ユーザー＝帰宅前の止め忘れ拾いはこちら）
get_timers() {
  local uid=""
  for arg in "$@"; do
    case "$arg" in
      --user_id=*)
        if [ -n "$uid" ]; then
          echo '{"success": false, "message": "--user_id は1つだけ指定してください"}' >&2
          exit 1
        fi
        uid="${arg#*=}"
        require_int "$uid" "--user_id"
        ;;
      *)
        echo '{"success": false, "message": "使い方: timers [--user_id=N]"}' >&2
        exit 1 ;;
    esac
  done
  local params=""
  [ -n "$uid" ] && params="?user_id=$uid"
  api_get "timers/active${params}"
}

# タイマー開始（POST /timers/start）
# 引数: --work_id=N（必須） [--user_id=N]（省略時は .env の既定ユーザー） [--description=...]
# 成功は 201。存在しない user_id / work_id は 422、3本超過は 400。
timer_start() {
  local wid="" uid="$HANA_TOOLS_DEFAULT_USER_ID" desc=""
  for arg in "$@"; do
    case "$arg" in
      --work_id=*)     wid="${arg#*=}" ;;
      --user_id=*)     uid="${arg#*=}" ;;
      --description=*) desc="${arg#*=}" ;;
      *)
        echo '{"success": false, "message": "使い方: timer-start --work_id=N [--user_id=N] [--description=メモ]"}' >&2
        exit 1 ;;
    esac
  done
  if [ -z "$wid" ]; then
    echo '{"success": false, "message": "--work_id は必須です（タイマーは案件 work 単位の記録です）"}' >&2
    exit 1
  fi
  require_int "$wid" "--work_id"
  if [ -z "$uid" ]; then
    # ★既定ユーザーが無いまま叩かない★＝持ち主を誤ると、他人の実績に時間が積まれる。
    #   消すには管理画面での手直しが要る＝黙って既定に倒さない（CLAUDE.md「未登録を既定にしない」と同じ）。
    echo '{"success": false, "message": "--user_id が要ります（.env の HANA_TOOLS_DEFAULT_USER_ID も未設定です）。持ち主を誤ると他人の実績に時間が入ります"}' >&2
    exit 1
  fi
  require_int "$uid" "--user_id"
  # 本文は JSON として組み立てる＝description の引用符・改行・日本語で壊れない
  # （文字列結合で作ると `"` 一つで JSON が壊れ、422 の理由が分からなくなる）
  local body
  body=$(HANA_T_UID="$uid" HANA_T_WID="$wid" HANA_T_DESC="$desc" python3 -c '
import json, os
b = {"user_id": int(os.environ["HANA_T_UID"]), "work_id": int(os.environ["HANA_T_WID"])}
if os.environ.get("HANA_T_DESC"):
    b["description"] = os.environ["HANA_T_DESC"]
print(json.dumps(b, ensure_ascii=False))') || {
    echo '{"success": false, "message": "本文の組み立てに失敗しました（python3 が使えない可能性があります）"}' >&2
    exit 1
  }
  printf '%s' "$body" | api_send POST "timers/start" --data-binary
}

# タイマー停止（POST /timers/{id}/stop・ボディ不要）
# 引数: <timer_id> [--user_id=N]
# ★叩く前に実行中一覧で持ち主と案件を確かめる★＝仕様書が呼び出し側の責務としている手順
#   （「停止には所有者チェックが無い。誤って他人のタイマーを止めないよう、停止前に確認すること」）。
#   既定ユーザー以外のタイマーは、その user_id を明示したときだけ止める＝取り違えを手元で落とす。
timer_stop() {
  local id="$1"; shift 2>/dev/null || true
  local uid=""
  for arg in "$@"; do
    case "$arg" in
      --user_id=*) uid="${arg#*=}"; require_int "$uid" "--user_id" ;;
      *)
        echo '{"success": false, "message": "使い方: timer-stop <timer_id> [--user_id=N]"}' >&2
        exit 1 ;;
    esac
  done
  if [ -z "$id" ]; then
    echo '{"success": false, "message": "使い方: timer-stop <timer_id> [--user_id=N]（id は timers で確認）"}' >&2
    exit 1
  fi
  require_int "$id" "timer_id"
  # 持ち主と案件を確かめる。★判定の結果を「文字列マッチ」で受けてはいけない★＝
  #   作業メモ（description）に判定語と同じ文字列が入れば誤って通る。これは同日の Codex レビューで
  #   🔴 を受けた require_billing_status の初版とまったく同じ型なので、あちらと同じ形に揃える
  #   ＝python 側が拒否理由の JSON を1行出して**非0で終わる**／通るときは黙って 0 で終わる。
  local out
  if ! out=$(HANA_T_ID="$id" HANA_T_ALLOW="${uid:-$HANA_TOOLS_DEFAULT_USER_ID}" \
             HANA_T_ACTIVE="$(api_get "timers/active")" python3 - <<'PYEOF' 2>/dev/null
import json, os

def fail(msg):
    print(json.dumps({"success": False, "message": msg}, ensure_ascii=False))
    raise SystemExit(1)

tid = int(os.environ["HANA_T_ID"])
allow = os.environ.get("HANA_T_ALLOW") or ""
try:
    d = json.loads(os.environ["HANA_T_ACTIVE"])
except ValueError:
    fail("実行中タイマーの一覧が読めませんでした＝持ち主を確かめられないので停止しません")
if not isinstance(d, dict) or d.get("success") is False or not isinstance(d.get("data"), list):
    fail("実行中タイマーの一覧を取得できませんでした＝持ち主を確かめられないので停止しません")
hit = next((t for t in d["data"] if t.get("id") == tid), None)
if hit is None:
    fail("タイマー %d は実行中の一覧にありません（既に停止済み・または存在しません）。"
         "timers で実行中の id を確かめてください" % tid)
owner = (hit.get("user") or {}).get("id")
if allow and str(owner) != str(allow):
    fail("タイマー %d の持ち主は user_id %s（%s）です。別の方のタイマーを止めるには "
         "--user_id=%s を明示してください（停止には所有者チェックがありません）"
         % (tid, owner, (hit.get("user") or {}).get("name") or "?", owner))
PYEOF
  ); then
    # python 側は拒否理由の JSON を1行出して非0で終わる。それ以外（python3 が無い等）は定型文。
    case "$out" in
      \{*) printf '%s\n' "$out" >&2 ;;
      *)   echo '{"success": false, "message": "停止前の確認に失敗しました（python3 が使えない可能性があります）。不用意に他人のタイマーを止めないため実行しません"}' >&2 ;;
    esac
    exit 1
  fi
  api_send POST "timers/$id/stop" --data-binary </dev/null
}

# --- 請求チェック（2026-10-07 社長指示でエンドポイント新設・マネジメントが案件単位で使う）---
# ⚠️ **null（billing_status が未記録）は「未請求」ではない**＝請求の記録がまだ無いだけ。
#    未請求の判定は `billing_status == "unbilled"` のみ（実測 2026-10-07：works 219件すべて null）。
#    ここを混同すると「未請求219件」という誤報になる。
# ⚠️ **一度3状態のどれかにすると null へは戻せない**＝書き込みは社長合意の上で（require_billing_status 参照）。
# 補足：PUT /works/{id}/status で completed にすると warnings に {"type":"work_unbilled",...} が
#    載ることがあるが、**ブロックはされない**（警告が出ていても状態変更そのものは通っている）。

# 未請求の案件一覧（GET /works/unbilled・パラメータなし・読み取り専用）
get_unbilled() {
  api_get "works/unbilled"
}

# 請求状態の更新（PUT /works/{id}/billing）
# 引数: <work_id> <JSON文字列>
# JSON: billing_status  必須。unbilled / billed / not_required のいずれか（3値以外は 422）
#       billed_on      YYYY-MM-DD（billed で省略時はサーバ側が当日を入れる）
#       billing_note   not_required の理由など・255文字まで・改行不可
# 存在しない work_id は 404。
update_work_billing() {
  local id="$1"; shift
  local json="$1"
  if [ -z "$id" ] || [ -z "$json" ]; then
    echo '{"success": false, "message": "使い方: work-billing <work_id> <JSON>（billing_status は unbilled / billed / not_required のいずれかが必須）"}' >&2
    exit 1
  fi
  require_int "$id" "work_id"
  require_billing_status "$json"
  printf '%s' "$json" | api_send PUT "works/$id/billing" --data-binary
}

# --- プロジェクト横断の「設定項目」（サーバー・サイト管理・docs §22）------------
# 2026-11-20 に hana-tools 側が本番反映（依頼＝便 M-20261120T130011-management-046b29）。
# **行＝プロジェクト・列＝設定項目**の汎用の横断表。11/19 の資料にあった servers / sites /
# software の専用表と CSV 取り込みは作られていない（設計が変わった）。
#
# ⚠️ **名前で照合して書き込まないこと**（docs §22-0）。グループ・列・キーの名前は表示用で、
#    管理画面から変わりうる。まず definitions で ID を引き、以後は ID で指す。
# ⚠️ ここは読み取りだけ。書き込み（グループ・列・キーの追加／セルの更新）は
#    **社長の確認を経てから流す**取り決め（docs §22-9 最終行・便 046b29「守ること」）＝段を分けて別途足す。

# 定義の取得（グループ・列・キー）＝★追加・書き込みの前に必ずこれを引いて ID を確かめる（§22-1）
# ⚠️ 非表示のグループ・列も is_hidden: true の印つきで返る。**除外して読まないこと**＝
#    「管理画面で非表示にした列」を「無い列」と読むと、同じ名前の列を二重に作って 422 になる。
get_attr_definitions() {
  api_get "attributes/definitions"
}

# 横断の表の取得（§22-6）
# オプション（すべて任意・併用可）:
#   --client_id=N    その取引先のプロジェクトの行だけ
#   --project_id=N   そのプロジェクトの行だけ
#   --group_id=N     そのグループの列（keys・cells）だけ
# 絞り込み無しなら全プロジェクトが返る（id 昇順・ページ分割なし）。
# ⚠️ 存在しない ID は 422。手元で弾けるのは「数値かどうか」までで、実在するかは API 側の判定。
# ⚠️ cells は **列の id をキーにしたオブジェクト**。値・日付・コメントが全部空のセルは
#    含まれない＝「列が返っていない」と「空」は同じ意味。無い列を「未取得」と読み違えないこと。
# ⚠️ shared の列はキーのセルを解決して入る＝**キー未割り当てのプロジェクトには入らない**。
get_attr_table() {
  local params=""
  for arg in "$@"; do
    case "$arg" in
      --client_id=*)  require_int "${arg#*=}" "--client_id";  params="${params}&client_id=${arg#*=}" ;;
      --project_id=*) require_int "${arg#*=}" "--project_id"; params="${params}&project_id=${arg#*=}" ;;
      --group_id=*)   require_int "${arg#*=}" "--group_id";   params="${params}&group_id=${arg#*=}" ;;
      *)
        # ★知らないオプションは黙って捨てない★＝`--client-id=5`（ハイフン違い）のような綴り間違いを
        #   無視すると **絞り込みが効かず全プロジェクトが返る**のに、呼び出し側は1社分だと思って読む。
        #   既存の get_todos は黙って捨てる作りだが、こちらは「絞り込んだつもり」の誤読が
        #   そのまま他社の値の書き戻しに繋がりうるため落とす（§22-8 の取り違え防止と同じ理由）。
        echo "{\"success\": false, \"message\": \"attr-table の知らないオプションです: $arg（使えるのは --client_id= / --project_id= / --group_id=）\"}" >&2
        exit 1 ;;
    esac
  done
  # 先頭の & を ? に置換（get_todos と同じ作法）
  if [ -n "$params" ]; then
    params="?${params:1}"
  fi
  api_get "attributes/table${params}"
}

# --- 設定項目への書き込み（docs §22-2〜22-8）------------------------------------
# ⚠️ **書き込みは当面すべて社長の確認を経てから流す**（docs §22-9 最終行・便 046b29「守ること」）。
#    そのために全コマンドが `--dry-run` を受ける＝送らずに「何をどこへ送るか」だけ出す。
#    確認の材料をその場で作れないと、口頭の確認と実際に流れる本文がずれる。
# ⚠️ 無人実行では下の6つを物理的に拒否する（メインの拒否リストに登録済み）。

# 本文の受け取り：インライン JSON ／ @ファイル ／ -（標準入力）
# 便 046b29「書き込みは本文 JSON をファイルで渡す形が助かります」＝@ファイルが本筋。
# ★インラインを残す理由★＝テストと1行の訂正で使うため。ただし長い本文はシェルの引用で
#   壊れやすいので、実運用は @ファイルを使う（使い方にもそう書いてある）。
read_body() {
  case "$1" in
    @?*)
      local f="${1#@}"
      if [ ! -f "$f" ]; then
        echo "{\"success\": false, \"message\": \"本文のファイルが見つかりません: $f\"}" >&2
        # ★exit ではなく return★＝この関数は常に $(...) の中で呼ばれるので exit は
        #   サブシェルしか終わらせられない。呼び出し側は `|| exit 1` で受ける。
        #   （return にしないと本文が空のまま進み、使い方の文が二重に出る）
        return 1
      fi
      cat -- "$f" ;;
    -) cat ;;
    *) printf '%s' "$1" ;;
  esac
}

# 位置引数と --dry-run を分ける（結果は ATTR_DRY と ATTR_ARGS[] へ）
split_dry() {
  ATTR_DRY=""; ATTR_ARGS=()
  local a
  for a in "$@"; do
    case "$a" in
      --dry-run) ATTR_DRY=1 ;;
      -) ATTR_ARGS+=("$a") ;;   # 単体の - ＝本文を標準入力から読む（明示指定）
      -*)
        # ★`--*` ではなく `-*` で見ること★＝`-dry-run`（ダッシュ1本の打ち間違い）が
        #   本文の後ろの余計な引数として捨てられ、**送らないつもりの本番送信**になっていた
        #   （2026-11-20 Codexレビュー🔴・attr-key-cells では全プロジェクトに及ぶ）。
        echo "{\"success\": false, \"message\": \"知らないオプションです: $a（使えるのは --dry-run。本文を標準入力から読むときだけ - 単体）\"}" >&2
        exit 1 ;;
      *) ATTR_ARGS+=("$a") ;;
    esac
  done
}

# 位置引数の数をぴったり要求する（余りを黙って捨てない）。
# ★なぜ★＝`dry-run`（ダッシュ無しの打ち間違い）は上の `-*` に当たらないので、
#   数を見ない限り余分な位置引数として捨てられ、やはり本番へ流れる。
attr_want_args() {  # $1=期待する個数 $2=使い方の一文
  local got="${#ATTR_ARGS[@]}"
  if [ "$got" -ne "$1" ]; then
    echo "{\"success\": false, \"message\": \"引数の数が合いません（$1 個のはずが $got 個）。余った引数は本文として無視せず落とします＝--dry-run の打ち間違いを送信にしないため。$2\"}" >&2
    exit 1
  fi
}

# 本文の検証は bin/hana-attr-body.py に委ねる（なぜ手元で見るのかは同ファイル冒頭）。
# ⚠️ 検証そのものが失敗したら**通さず落とす**。定義の追加は API から取り消せないので安全側へ倒す。
require_attr_body() {  # $1=種類（group|column|key|key-assign|cells） $2=本文
  local out
  if ! out=$(printf '%s' "$2" | python3 "$SCRIPT_DIR/hana-attr-body.py" "$1" 2>/dev/null); then
    case "$out" in
      \{*) printf '%s\n' "$out" >&2 ;;
      *)   echo '{"success": false, "message": "設定項目の本文の検証自体に失敗しました（python3 が使えない可能性があります）。取り消せない追加を含むため実行しません"}' >&2 ;;
    esac
    exit 1
  fi
}

attr_need_body() {  # $1=本文 $2=使い方の一文（二重引用符を含めないこと）
  if [ -z "$1" ]; then
    echo "{\"success\": false, \"message\": \"$2\"}" >&2
    exit 1
  fi
}

# 書き込みの唯一の出口。--dry-run なら送らずに中身を出す。
attr_send() {  # $1=メソッド $2=パス $3=本文 $4=dry-run（1 なら送らない）
  if [ "${4:-}" = "1" ]; then
    ATTR_DRY_BODY="$3" python3 -c '
import json, os, sys
body = os.environ["ATTR_DRY_BODY"]
try:
    parsed = json.loads(body)
except ValueError:
    parsed = body
print(json.dumps({"success": True, "dry_run": True, "method": sys.argv[1],
                  "url": sys.argv[2], "body": parsed},
                 ensure_ascii=False, indent=2))' "$1" "$BASE_URL/api/external/$2"
    return 0
  fi
  printf '%s' "$3" | api_send "$1" "$2" --data-binary
}

# グループの追加（§22-2）: {name, key_label?}
attr_group_add() {
  split_dry "$@"
  attr_want_args 1 "使い方: attr-group-add [--dry-run] '{...}' または @本文.json"
  local body; body="$(read_body "${ATTR_ARGS[0]:-}")" || exit 1
  attr_need_body "$body" "使い方: attr-group-add [--dry-run] '{...}' または @本文.json（name 必須・key_label 任意＝省略するとキーの無いグループ）"
  require_attr_body group "$body"
  attr_send POST "attributes/groups" "$body" "$ATTR_DRY"
}

# 列の追加（§22-3）: {name, type, scope, options?}
# ⚠️ 型・持ち方・所属グループは**後から変えられない**（変更は管理画面）。
attr_column_add() {
  split_dry "$@"
  attr_want_args 2 "使い方: attr-column-add [--dry-run] <group_id> '{...}'"
  local gid="${ATTR_ARGS[0]:-}" body
  require_int "$gid" "group_id"
  body="$(read_body "${ATTR_ARGS[1]:-}")" || exit 1
  attr_need_body "$body" "使い方: attr-column-add [--dry-run] <group_id> '{...}'（name・type・scope 必須／select のときだけ options）"
  require_attr_body column "$body"
  attr_send POST "attributes/groups/$gid/columns" "$body" "$ATTR_DRY"
}

# キーの追加（§22-4）: {name}。キー＝サーバー1台につき1つ（1社だけでも作る）
attr_key_add() {
  split_dry "$@"
  attr_want_args 2 "使い方: attr-key-add [--dry-run] <group_id> '{...}'"
  local gid="${ATTR_ARGS[0]:-}" body
  require_int "$gid" "group_id"
  body="$(read_body "${ATTR_ARGS[1]:-}")" || exit 1
  attr_need_body "$body" "使い方: attr-key-add [--dry-run] <group_id> '{\\\"name\\\":...}'"
  require_attr_body key "$body"
  attr_send POST "attributes/groups/$gid/keys" "$body" "$ATTR_DRY"
}

# プロジェクトのキーの割り当て・解除（§22-5）: {group_id, key_id|null}
# ⚠️ key_id は項目として必須（省略は 422）。null が「外す」。
attr_key_assign() {
  split_dry "$@"
  attr_want_args 2 "使い方: attr-key-assign [--dry-run] <project_id> '{...}'"
  local pid="${ATTR_ARGS[0]:-}" body
  require_int "$pid" "project_id"
  body="$(read_body "${ATTR_ARGS[1]:-}")" || exit 1
  attr_need_body "$body" "使い方: attr-key-assign [--dry-run] <project_id> '{...}'（group_id 必須・key_id は必須で null が解除）"
  require_attr_body key-assign "$body"
  attr_send PUT "projects/$pid/attribute-keys" "$body" "$ATTR_DRY"
}

# individual（プロジェクトごと）の列への書き込み（§22-8 の1つ目）
# ⚠️ shared の列を混ぜると 422（1件でも不正なら全部取り消し）。
attr_cells() {
  split_dry "$@"
  attr_want_args 2 "使い方: attr-cells [--dry-run] <project_id> @本文.json"
  local pid="${ATTR_ARGS[0]:-}" body
  require_int "$pid" "project_id"
  body="$(read_body "${ATTR_ARGS[1]:-}")" || exit 1
  attr_need_body "$body" "使い方: attr-cells [--dry-run] <project_id> @本文.json（individual の列だけ・cells は1〜100件）"
  require_attr_body cells "$body"
  attr_send PUT "projects/$pid/attribute-cells" "$body" "$ATTR_DRY"
}

# shared（キーごとに共有）の列への書き込み（§22-8 の2つ目）
# 🚨 **共通の列はキーを ID で名指ししたここからしか変えられない**。1回の書き込みが
#    そのキーを割り当てた全プロジェクトに及ぶ＝応答の affected_projects / affected_count を必ず読む。
# ⚠️ 古い値で他社ぶんを巻き戻さないため、間に更新が入った可能性があれば attr-table で取り直してから送る（§22-7）。
attr_key_cells() {
  split_dry "$@"
  attr_want_args 2 "使い方: attr-key-cells [--dry-run] <key_id> @本文.json"
  local kid="${ATTR_ARGS[0]:-}" body
  require_int "$kid" "key_id"
  body="$(read_body "${ATTR_ARGS[1]:-}")" || exit 1
  attr_need_body "$body" "使い方: attr-key-cells [--dry-run] <key_id> @本文.json（そのキーのグループの shared の列だけ・全プロジェクトに及ぶ）"
  require_attr_body cells "$body"
  attr_send PUT "attribute-keys/$kid/cells" "$body" "$ATTR_DRY"
}

# --- 見積もり（docs §24）・進捗%（docs §23）＝2026-11-30 社長合意で追加 -----------------
# 依頼＝data/management/hana-tools-estimate-api-request-2026-11-27.md／progress-request-2026-11-25.md
# 🚨 どちらも「送るたびに1行（1版）増える」。応答が返らなかったら**自動で送り直さない**＝
#    まず estimates / progress（GET）で登録できていたかを確かめる（統括の案内 §4）。
#    このラッパーは送り直しを一切しない。
# 🚨 見積の二重登録の確認（requires_confirmation:true・HTTP 200）は**成功ではない**＝
#    終了コード 3 で返す。社長に確かめてから本文に "confirm": true を足して呼び直す。

# 本文の検証（手元で落とせるものだけ。最終的な権威はサーバ側）
#   $1=種類（estimate|progress） $2=本文
hana_body_check() {
  HANA_BODY="$2" python3 - "$1" <<'PYEOF'
import json, os, sys, datetime as dt
kind = sys.argv[1]
def ng(msg):
    print(json.dumps({"success": False, "message": msg}, ensure_ascii=False), file=sys.stderr)
    sys.exit(1)
def no_dup(pairs):
    keys = [k for k, _ in pairs]
    if len(keys) != len(set(keys)):
        ng("本文に同じキーが2つあります（後勝ちで別の値が書かれるため送りません）")
    return dict(pairs)
try:
    b = json.loads(os.environ["HANA_BODY"], object_pairs_hook=no_dup)
except ValueError:
    ng("本文が JSON として読めません")
if not isinstance(b, dict):
    ng("本文は JSON オブジェクトにしてください")
if kind == "estimate":
    items = b.get("items")
    if not isinstance(items, list) or not (1 <= len(items) <= 100):
        ng("items（明細）は1〜100行の配列が必須です")
    for it in items:
        if not isinstance(it, dict) or not it.get("name"):
            ng("明細の各行に name が要ります")
        a = it.get("amount")
        if a is not None and (not isinstance(a, int) or a < 0):
            ng("amount は0以上の整数（円・税別）にしてください。値引きは値引き後の金額で行を作ります")
    if b.get("tax", "excluded") != "excluded":
        ng("税込（included）は受け付けられません。税別の金額で送ってください")
elif kind == "progress":
    d = b.get("date"); p = b.get("percent"); n = b.get("note", "")
    try:
        day = dt.date.fromisoformat(d)
    except (TypeError, ValueError):
        ng("date は YYYY-MM-DD（進捗の日・日本時間）が必須です")
    today = (dt.datetime.now(dt.timezone.utc) + dt.timedelta(hours=9)).date()
    if day > today:
        ng("未来の日付は登録できません（日本時間の今日まで）")
    if not isinstance(p, int) or isinstance(p, bool) or not (0 <= p <= 100):
        ng("percent は0〜100の整数にしてください")
    if n is not None and len(str(n)) > 255:
        ng("note は255文字までです")
PYEOF
}

get_estimates() {   # <work_id>
  require_int "${1:-}" "work_id"
  api_get "works/$1/estimates"
}

estimate_add() {    # [--dry-run] <work_id> <本文>
  split_dry "$@"
  attr_want_args 2 "使い方: estimate-add [--dry-run] <work_id> '{\\\"items\\\":[{\\\"name\\\":...,\\\"amount\\\":N}],\\\"notes\\\":...}'"
  local id="${ATTR_ARGS[0]}" body
  require_int "$id" "work_id"
  body="$(read_body "${ATTR_ARGS[1]}")" || exit 1
  hana_body_check estimate "$body" || exit 1
  local out
  out="$(attr_send POST "works/$id/estimates" "$body" "$ATTR_DRY")"
  printf '%s\n' "$out"
  case "$out" in *'"requires_confirmation":true'*|*'"requires_confirmation": true'*)
    echo '{"success": false, "message": "同じ案件・今日・同じ合計の見積もりがあります＝登録していません。社長に確かめてから \"confirm\": true を足して呼び直してください"}' >&2
    exit 3 ;;
  esac
}

estimate_adopt() {  # [--dry-run] <estimate_id>
  split_dry "$@"
  attr_want_args 1 "使い方: estimate-adopt [--dry-run] <estimate_id>"
  require_int "${ATTR_ARGS[0]}" "estimate_id"
  attr_send PUT "estimates/${ATTR_ARGS[0]}" '{"state":"adopted"}' "$ATTR_DRY"
}

get_progress() {    # <work_id>
  require_int "${1:-}" "work_id"
  api_get "works/$1/progress"
}

progress_add() {    # [--dry-run] <work_id> <本文>
  split_dry "$@"
  attr_want_args 2 "使い方: progress-add [--dry-run] <work_id> '{\\\"date\\\":\\\"YYYY-MM-DD\\\",\\\"percent\\\":N,\\\"note\\\":...}'"
  local id="${ATTR_ARGS[0]}" body
  require_int "$id" "work_id"
  body="$(read_body "${ATTR_ARGS[1]}")" || exit 1
  hana_body_check progress "$body" || exit 1
  attr_send POST "works/$id/progress" "$body" "$ATTR_DRY"
}

get_progress_range() {  # --from=YYYY-MM-DD --to=YYYY-MM-DD（両端含む・366日まで）
  local from="" to="" a
  for a in "$@"; do
    case "$a" in
      --from=*) from="${a#--from=}" ;;
      --to=*)   to="${a#--to=}" ;;
      *) echo "{\"success\": false, \"message\": \"知らない引数です: $a（--from= と --to= だけ）\"}" >&2; exit 1 ;;
    esac
  done
  require_date "$from" "from"; require_date "$to" "to"
  api_get "progress?from=$from&to=$to"
}

# --- メイン ---

# --- タイマーの修正・削除、案件名の変更、変更履歴（docs §25）＝2026-12-03 社長ご依頼で追加 ----
# 依頼＝data/management/hana-tools-timer-edit-api-request-2026-12-02.md
# 🚨 タイマーは請求の根拠になる時間。**持ち主の確認が API に無い**（トークンがあれば誰のものでも
#    直せる・消せる）＝id を取り違えると他の方の実績を書き換える。叩く前に work-logs / timers で
#    id・持ち主・今の値を確かめ、まず --dry-run で中身を見る。
# 🚨 timer-delete は**戻せない**（消す前の値は変更履歴に残るが、復元の API は無い）。
# ⚠️ 応答の warnings（重なり・請求済み・完了済み案件）は**エラーではないが読み飛ばしてはいけない**
#    ＝標準エラーへ目立つ形で出す（show_warnings）。標準出力の JSON はそのまま。

# 応答の warnings を目立たせる。$1=応答の JSON。warnings が無い・空なら何も出さない。
show_warnings() {
  HANA_RESP="$1" python3 - <<'PYEOF' >&2 || true
import json, os, sys
try:
    r = json.loads(os.environ["HANA_RESP"])
except ValueError:
    sys.exit(0)
ws = r.get("warnings") if isinstance(r, dict) else None
if not isinstance(ws, list) or not ws:
    sys.exit(0)
LABEL = {"overlapping_timers": "同じ人のほかのタイマーと時間が重なっています",
         "billed_work": "請求済みの案件の作業時間が変わりました（請求状態は自動では変わりません）",
         "work_completed": "完了済みの案件です"}
print("")
print("⚠️⚠️ 警告が %d 件あります（変更は反映済みです。社長にお伝えしてください） ⚠️⚠️" % len(ws))
for w in ws:
    if not isinstance(w, dict):
        print("  ・%s" % (w,)); continue
    t = w.get("type", "?")
    print("  ・[%s] %s" % (t, LABEL.get(t) or w.get("message") or ""))
    for tm in w.get("timers") or []:
        print("      タイマー %s（案件 %s）%s 〜 %s" % (tm.get("id"), tm.get("work_id"),
              tm.get("started_at"), tm.get("stopped_at") or "実行中"))
    for wk in w.get("works") or []:
        print("      案件 %s %s" % (wk.get("id"), wk.get("name") or ""))
PYEOF
}

# 本文の検証（手元で落とせるものだけ。最終的な権威はサーバ側）
#   $1=種類（timer|work-name） $2=本文
hana_edit_check() {
  HANA_BODY="$2" python3 - "$1" <<'PYEOF'
import json, os, re, sys, datetime as dt
kind = sys.argv[1]
def ng(msg):
    print(json.dumps({"success": False, "message": msg}, ensure_ascii=False), file=sys.stderr)
    sys.exit(1)
def no_dup(pairs):
    keys = [k for k, _ in pairs]
    if len(keys) != len(set(keys)):
        ng("本文に同じキーが2つあります（後勝ちで別の値が書かれるため送りません）")
    return dict(pairs)
try:
    b = json.loads(os.environ["HANA_BODY"], object_pairs_hook=no_dup)
except ValueError:
    ng("本文が JSON として読めません")
if not isinstance(b, dict):
    ng("本文は JSON オブジェクトにしてください")
if kind == "timer":
    allowed = ("started_at", "stopped_at", "work_id")
    extra = [k for k in b if k not in allowed]
    if extra:
        ng("送れるのは started_at・stopped_at・work_id だけです（知らない項目: %s）。説明は管理画面で直します" % "・".join(extra))
    if not b:
        ng("started_at・stopped_at・work_id のどれか1つは要ります")
    ISO = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?(Z|[+-]\d{2}:\d{2})$")
    now = dt.datetime.now(dt.timezone.utc)
    t = {}
    for k in ("started_at", "stopped_at"):
        if k not in b:
            continue
        v = b[k]
        if v is None:
            ng("%s に null は送れません（動いている状態に戻す操作はありません）" % k)
        if not isinstance(v, str) or not ISO.match(v):
            ng("%s はタイムゾーン付きの ISO 8601 で送ってください（例 2026-12-02T15:00:00+09:00）。+09:00 が無い時刻は送りません" % k)
        try:
            t[k] = dt.datetime.fromisoformat(v.replace("Z", "+00:00"))
        except ValueError:
            ng("%s が実在しない日付・時刻です: %s" % (k, v))
        if t[k] > now:
            ng("%s が未来の時刻です（今より後は登録できません）" % k)
    if len(t) == 2 and t["stopped_at"] <= t["started_at"]:
        ng("終了（stopped_at）は開始（started_at）より後にしてください")
    if "work_id" in b:
        w = b["work_id"]
        if not isinstance(w, int) or isinstance(w, bool) or w <= 0:
            ng("work_id は正の整数にしてください")
elif kind == "work-name":
    if list(b.keys()) != ["name"]:
        ng("送れるのは name だけです（状態・請求状態は work-status・work-billing、ほかは管理画面）")
    n = b["name"]
    if not isinstance(n, str) or not (1 <= len(n.strip()) <= 255):
        ng("name は前後の空白を除いて1〜255文字にしてください")
    if "\n" in n or "\r" in n:
        ng("name に改行は入れられません")
PYEOF
}

# 書き込み→応答を出す→warnings を目立たせる。$1=メソッド $2=パス $3=本文 $4=dry-run
edit_send() {
  local out
  out="$(attr_send "$1" "$2" "$3" "$4")"
  printf '%s\n' "$out"
  [ "${4:-}" = "1" ] || show_warnings "$out"
}

timer_update() {    # [--dry-run] <timer_id> <本文>
  split_dry "$@"
  attr_want_args 2 "使い方: timer-update [--dry-run] <timer_id> '{\\\"started_at\\\":...,\\\"stopped_at\\\":...,\\\"work_id\\\":N}'"
  local id="${ATTR_ARGS[0]}" body
  require_int "$id" "timer_id"
  body="$(read_body "${ATTR_ARGS[1]}")" || exit 1
  hana_edit_check timer "$body" || exit 1
  edit_send PUT "timers/$id" "$body" "$ATTR_DRY"
}

timer_delete() {    # [--dry-run] <timer_id>
  split_dry "$@"
  attr_want_args 1 "使い方: timer-delete [--dry-run] <timer_id>（消したタイマーは戻せません）"
  require_int "${ATTR_ARGS[0]}" "timer_id"
  if [ "$ATTR_DRY" = "1" ]; then
    attr_send DELETE "timers/${ATTR_ARGS[0]}" "" 1
    return 0
  fi
  local out
  out="$(api_send DELETE "timers/${ATTR_ARGS[0]}" --data-binary </dev/null)"
  printf '%s\n' "$out"
  show_warnings "$out"
}

work_rename() {     # [--dry-run] <work_id> <本文>
  split_dry "$@"
  attr_want_args 2 "使い方: work-rename [--dry-run] <work_id> '{\\\"name\\\":\\\"新しい案件名\\\"}'"
  local id="${ATTR_ARGS[0]}" body
  require_int "$id" "work_id"
  body="$(read_body "${ATTR_ARGS[1]}")" || exit 1
  hana_edit_check work-name "$body" || exit 1
  edit_send PUT "works/$id" "$body" "$ATTR_DRY"
}

# 変更履歴（GET /change-histories・読み取り専用）
# 絞り込みは2組＝対象（--subject_type＋--subject_id）と期間（--from＋--to・最大31日）。
# どちらか1組は必須・組は2つともそろえる（片方だけはサーバが 422＝手元で先に落とす）。
get_change_histories() {
  local st="" sid="" from="" to="" a
  for a in "$@"; do
    case "$a" in
      --subject_type=*) st="${a#*=}" ;;
      --subject_id=*)   sid="${a#*=}" ;;
      --from=*)         from="${a#*=}" ;;
      --to=*)           to="${a#*=}" ;;
      *) echo "{\"success\": false, \"message\": \"知らない引数です: $a（--subject_type= --subject_id= --from= --to=）\"}" >&2; exit 1 ;;
    esac
  done
  local q=""
  if [ -n "$st" ] || [ -n "$sid" ]; then
    case "$st" in
      time_entry|todo|work) ;;
      *) echo '{"success": false, "message": "--subject_type は time_entry（タイマー）・todo・work のどれかです（--subject_id とそろえて指定）"}' >&2; exit 1 ;;
    esac
    require_int "$sid" "subject_id"
    q="subject_type=$st&subject_id=$sid"
  fi
  if [ -n "$from" ] || [ -n "$to" ]; then
    require_date "$from" "from"; require_date "$to" "to"
    if ! python3 -c '
import sys, datetime as dt
try:
    a = dt.date.fromisoformat(sys.argv[1]); b = dt.date.fromisoformat(sys.argv[2])
except ValueError:
    sys.exit(1)
sys.exit(0 if 0 <= (b - a).days <= 30 else 1)' "$from" "$to"; then
      echo '{"success": false, "message": "期間は from ≦ to・最大31日（両端を含む）で指定してください"}' >&2; exit 1
    fi
    q="${q:+$q&}from=$from&to=$to"
  fi
  if [ -z "$q" ]; then
    echo '{"success": false, "message": "使い方: change-histories [--subject_type=time_entry|todo|work --subject_id=N] [--from=YYYY-MM-DD --to=YYYY-MM-DD]（対象か期間のどちらか1組は必須）"}' >&2
    exit 1
  fi
  api_get "change-histories?$q"
}

command="$1"
shift

# 無人実行では書き込み系サブコマンドを物理的に拒否（automation.md：外部送信・共有書込・本番作用は
# 社長合意の上で有人実行する）。ルールの規約だけに頼らず、無人 claude -p からの暴発を塞ぐ。
if [ "${MYAGENT_UNATTENDED:-}" = "1" ]; then
  case "$command" in
    create-todo|update-todo|update-note|chatwork|work-billing|timer-start|timer-stop|\
    timer-update|timer-delete|work-rename|\
    attr-group-add|attr-column-add|attr-key-add|attr-key-assign|attr-cells|attr-key-cells|\
    estimate-add|estimate-adopt|progress-add)
      echo "{\"success\": false, \"message\": \"無人実行では書き込み系コマンド($command)は実行できません。実行案を有人セッション/社長合意に回してください。\"}" >&2
      exit 2 ;;
  esac
fi

case "$command" in
  clients)      get_clients ;;
  search)       search_clients "$@" ;;
  docs)         get_docs ;;
  outsources)   get_outsources ;;
  office-status) get_office_status ;;
  work-logs)    get_work_logs "$@" ;;
  todos)        get_todos "$@" ;;
  create-todo)  create_todo "$@" ;;
  create-project) create_project "$@" ;;
  create-work)  create_work "$@" ;;
  update-todo)  update_todo "$@" ;;
  projects)     get_projects "$@" ;;
  project)      get_project "$@" ;;
  notes)        get_project_notes "$@" ;;
  update-note)  update_project_note "$@" ;;
  timers)       get_timers "$@" ;;
  timer-start)  timer_start "$@" ;;
  timer-stop)   timer_stop "$@" ;;
  timer-update) timer_update "$@" ;;
  timer-delete) timer_delete "$@" ;;
  work-rename)  work_rename "$@" ;;
  change-histories) get_change_histories "$@" ;;
  unbilled)     get_unbilled ;;
  attr-definitions) get_attr_definitions ;;
  attr-table)   get_attr_table "$@" ;;
  attr-group-add)  attr_group_add "$@" ;;
  attr-column-add) attr_column_add "$@" ;;
  attr-key-add)    attr_key_add "$@" ;;
  attr-key-assign) attr_key_assign "$@" ;;
  attr-cells)      attr_cells "$@" ;;
  attr-key-cells)  attr_key_cells "$@" ;;
  work-billing) update_work_billing "$@" ;;
  chatwork)     send_chatwork "$@" ;;
  estimates)    get_estimates "$@" ;;
  estimate-add) estimate_add "$@" ;;
  estimate-adopt) estimate_adopt "$@" ;;
  progress)     get_progress "$@" ;;
  progress-add) progress_add "$@" ;;
  progress-range) get_progress_range "$@" ;;
  *)
    cat <<USAGE
hana-tools APIラッパー

使い方:
  bash bin/hana-api.sh <コマンド> [オプション]

コマンド（取得＝読み取り）:
  docs                             API 仕様書を取得（★実装の前にまずこれを読む＝一次情報）
  clients                          クライアント一覧取得
  change-histories [--subject_type=time_entry|todo|work --subject_id=N] [--from=YYYY-MM-DD --to=YYYY-MM-DD]
                                   変更履歴（タイマーの修正・削除／ToDo の付け替え／案件名）＝docs §25-4
                                   対象か期間のどちらか1組は必須・期間は最大31日
  work-logs --from=YYYY-MM-DD --to=YYYY-MM-DD [--user_id=N]
                                   作業タイマー明細（過去期間・読み取り専用）
  search "キーワード"              クライアント検索（部分一致、カンマ区切りでOR検索）
  outsources                       外注先一覧取得
  office-status                    オフィス状況取得（全社員の稼働中/作業内容。3Dオフィス連携）
  todos [--user_id=N] [--assignee_user_id=N] [--work_id=N] [--status=S]
                                   ToDo一覧取得（フィルタ未指定時は assignee_user_id=デフォルトユーザー）
  projects [--client_id=N]         プロジェクト一覧取得（client/works・site_url・gsc_dataset 含む）
  project <id>                     プロジェクト詳細取得
  notes <project_id> [--user_id=N] プロジェクトメモ取得（shared ＋ user_id 指定で mine）
  timers [--user_id=N]             実行中の作業タイマー一覧（省略時は全ユーザー＝止め忘れ拾い）
  unbilled                         未請求の案件一覧（請求チェック）
                                   ※ 未請求＝billing_status=="unbilled" のみ。
                                     null（記録なし）は未請求ではない＝数に入れない
  attr-definitions                 設定項目の定義（グループ・列・キー）を取得＝docs §22-1
                                   ★追加・書き込みの前に必ずこれで ID を確かめる（名前で照合しない）
                                     非表示のものも is_hidden:true 付きで返る＝除外して読まないこと
  attr-table [--client_id=N] [--project_id=N] [--group_id=N]
                                   プロジェクト横断の表を取得＝docs §22-6
                                   絞り込み無しは全プロジェクト。cells は列の id がキー。
                                   値・日付・コメントが全部空のセルは返らない（＝「空」と同じ扱い）

  estimates <work_id>              見積もりの一覧（全版・明細・state・受注額）＝docs §24
  progress <work_id>               進捗% の現在値と履歴＝docs §23
  progress-range --from=YYYY-MM-DD --to=YYYY-MM-DD
                                   期間の進捗と日ごとの出来高（earned をそのまま足す・366日まで）

コマンド（登録・編集＝書き込み。共有システムへの書き込みは社長合意の上で）:
  estimate-add [--dry-run] <work_id> '{"items":[{"name":"...","amount":N}],"notes":"宛先：..."}'
                                   見積もりを新しい版で登録（税別・合計はサーバー計算・既定は未採用 past）
                                   第2版からは change_reason 必須。"adopt": true で同時に採用
                                   ⚠️ 二重の疑いは登録されず終了コード 3＝社長に確かめて "confirm": true
                                   ⚠️ 社長が提出した日のうちに登録する（提出日の項目は無い）
                                   ★登録したら案件シート（Google Sheets 案件リスト）の行も確かめる
  estimate-adopt [--dry-run] <estimate_id>
                                   採用版にする（前の採用版は自動で past）＝この合計が受注額
  progress-add [--dry-run] <work_id> '{"date":"YYYY-MM-DD","percent":N,"note":"根拠"}'
                                   進捗% を登録（日本時間の今日まで・同じ日は最後の値が正）
                                   直すときは同じ日付で登録し直す（書き換え・削除は無い）
  🚨 見積・進捗の登録は送るたびに増える＝応答が無くても**送り直さず、まず GET で確かめる**
  create-todo '{"work_id":N,...}'  ToDo登録（assignee_user_id 省略 or user_id と同値で「作成者が担当」）
  create-project '{...}'           プロジェクト登録（project_name・client_id が必須）
  create-work '{...}'              案件登録（name・project_id が必須。due_date は今日以降のみ）
                                   ※ どちらも類似名があると **登録せず** requires_confirmation を返す
                                     （200・成功ではない）。人に確認してから "confirm": true で呼び直す
  update-todo <id> '{...}'         ToDo編集（部分更新。completed_at で完了/未完了）
                                   "work_id": N で案件を付け替え（定期タスク由来は 422・履歴に残る）
  update-note <project_id> '{...}' プロジェクトメモ追加・更新（upsert。visibility=shared|private）
  timer-start --work_id=N [--user_id=N] [--description=メモ]
                                   作業タイマーを開始（案件 work 単位。同時は1人3本まで）
                                   user_id 省略時は .env の既定ユーザー。ToDo 番号は記録されない
                                   ＝どの ToDo かは --description に書く
  timer-stop <timer_id> [--user_id=N]
                                   作業タイマーを停止（id は timers で確認）
                                   ⚠️ 停止に所有者チェックが無いAPIのため、叩く前に実行中一覧で
                                     持ち主を確かめます。他の方のぶんは --user_id の明示が必要
  ⚠️ タイマーの時間は**そのまま実績（損益計算・見積の根拠）**に入ります。
     動作確認は timers（読み取り）で行い、本番でテスト起動しないこと
  timer-update [--dry-run] <timer_id> '{"started_at":"2026-12-02T15:00:00+09:00","stopped_at":"...","work_id":N}'
                                   タイマーの時刻・案件を直す（送った項目だけ・docs §25）
                                   時刻は +09:00 付きの ISO 8601 だけ。未来・終了≦開始は送らない
                                   動いているタイマーに stopped_at は送れない（止めるのは timer-stop）
  timer-delete [--dry-run] <timer_id>
                                   タイマーを消す（🚨戻せない・消す前の値は変更履歴に残る）
  work-rename [--dry-run] <work_id> '{"name":"新しい案件名"}'
                                   案件名を変える（name だけ・1〜255文字）
  🚨 タイマーの修正・削除は**持ち主の確認が無い**＝id は work-logs / timers で確かめ、まず --dry-run
  ⚠️ 応答の warnings（重なり・請求済み・完了済み案件）は標準エラーに目立つ形で出ます＝社長へ伝える
  work-billing <work_id> '{"billing_status":"billed"}'
                                   請求状態の更新（unbilled / billed / not_required）
                                   任意：billed_on（省略時は当日）・billing_note（255字・改行不可）
                                   ⚠️ **一度設定すると未記録(null)には戻せません**＝実行前に社長合意を
  ── 設定項目（サーバー・サイト管理・docs §22）。本文は '{...}' か @本文.json か -（標準入力）──
  🚨 **書き込みは当面すべて社長の確認を経てから流す**。全コマンドが --dry-run を受ける
     （送らずに メソッド・URL・本文 だけ出す）＝確認の材料をその場で作るため
  attr-group-add  [--dry-run] '{"name":"本番サーバー","key_label":"サーバー名"}'
                                   グループ（列のまとまり）を追加。key_label 省略＝キーの無いグループ
  attr-column-add [--dry-run] <group_id> '{"name":"...","type":"version","scope":"shared"}'
                                   列を追加。type=text/number/date/select/version
                                   scope=individual（案件ごと）/shared（キーで共有）
                                   select のときだけ options が必須
                                   ⚠️ 型・持ち方・所属は後から変えられない（変更は管理画面）
  attr-key-add    [--dry-run] <group_id> '{"name":"ycom3"}'
                                   キーを追加＝**サーバー1台につき1つ**（1社だけでも作る）
  attr-key-assign [--dry-run] <project_id> '{"group_id":1,"key_id":100}'
                                   プロジェクトにキーを割り当て（key_id:null で解除）
                                   ⚠️ key_id は項目として必須＝省略は入力漏れと区別できず 422
  attr-cells      [--dry-run] <project_id> @本文.json
                                   individual の列へ書く（cells は1〜100件・全部成功か全部取消）
  attr-key-cells  [--dry-run] <key_id> @本文.json
                                   shared の列へ書く＝**そのキーの全プロジェクトに及ぶ**
                                   🚨 共通の列はここからしか変えられない（取り違え防止の作り）
                                     応答の affected_projects / affected_count を必ず読む
  ⚠️ 追加・書き込みの前に attr-definitions で ID を引く。**名前で照合しない**
  ⚠️ グループ・列・キーの削除と名前・型の変更は API からできない＝綴り違いは人に消してもらう
  🚨 認証情報は値・コメント・名前のどこにも書かない（保管場所だけ）。手元でも機械で落とす
  chatwork '{"message":"..."}'     Chatwork通知送信（外部送信）
USAGE
    exit 1
    ;;
esac
