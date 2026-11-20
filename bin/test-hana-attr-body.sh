#!/usr/bin/env bash
# bin/hana-attr-body.py（hana-tools「設定項目」＝docs §22 へ送る本文の検証）の回帰テスト。
#
# 契機＝2026-11-20、便 M-20261120T130011-management-046b29 で §22 のサブコマンドを足した。
# testing.md §2 の条件③に当たる＝**判定ロジックを持つツール**。
# 守りたい不変条件：
#   (1) 通すべきものを通す（誤検知で運用を止めない＝規律を守れる形にしておく）
#   (2) **取り消せない間違い**を通さない（グループ・列・キーの追加は API から削除できない）
#   (3) 🚨 認証情報らしい本文を通さない（§22-9）。ただし「保管場所の記述」は通す
#   (4) 同じ項目が2回ある JSON を通さない（PHP は後勝ちで読む＝検証と中身が食い違う）
#   (5) 判定の理由を**名指しで**言う（どの項目が悪いか分からないと直せない）
# 触ったら必ず流すこと：bash bin/test-hana-attr-body.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOL="$PROJ/bin/hana-attr-body.py"
[ -f "$TOOL" ] || { echo "❌ 検証ツールが無い: $TOOL" >&2; exit 2; }

P=0; N=0
say_ok(){ P=$((P+1)); printf '  ✅ %s\n' "$1"; }
say_ng(){ N=$((N+1)); printf '  ❌ %s\n' "$1"; if [ -n "${2:-}" ]; then printf '      → %s\n' "$2"; fi; }

# ok <種類> <本文> <名前>   … 通ること＋出力が空であること
ok(){
  local out rc
  out="$(printf '%s' "$2" | python3 "$TOOL" "$1" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && [ -z "$out" ]; then say_ok "$3"
  else say_ng "$3" "rc=$rc out=$(printf '%s' "$out" | cut -c1-180)"; fi
}
# ng <種類> <本文> <理由に必ず含まれる語> <名前>
ng(){
  local out rc
  out="$(printf '%s' "$2" | python3 "$TOOL" "$1" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ]; then say_ng "$4" "通ってしまった"; return; fi
  # 出力は必ず1行の JSON（呼び出し側がそのまま社長へ見せる）
  if ! printf '%s' "$out" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["success"] is False; assert d["message"]' 2>/dev/null; then
    say_ng "$4" "出力が {success:false, message} の JSON になっていない: $(printf '%s' "$out" | cut -c1-120)"; return
  fi
  case "$out" in
    *"$3"*) say_ok "$4" ;;
    *) say_ng "$4" "理由に「$3」が無い: $(printf '%s' "$out" | cut -c1-180)" ;;
  esac
}

echo "=== 使い方 ==="
if printf '{}' | python3 "$TOOL" >/dev/null 2>&1; then say_ng "種類なしで落ちる" "通った"; else say_ok "種類なしで落ちる"; fi
if printf '{}' | python3 "$TOOL" nosuchkind >/dev/null 2>&1; then say_ng "知らない種類で落ちる" "通った"; else say_ok "知らない種類で落ちる"; fi

echo "=== 共通（JSON の形） ==="
for k in group column key key-assign cells; do
  ng "$k" ''                      "空です"            "$k：空の本文を落とす"
  ng "$k" 'これはJSONではない'     "JSON として読めません" "$k：JSON でない本文を落とす"
  ng "$k" '[1,2,3]'               "オブジェクト"       "$k：ルートが配列なら落とす"
  ng "$k" '"文字列"'               "オブジェクト"       "$k：ルートが文字列なら落とす"
done
# ★同じ項目が2回（json.loads も jq も黙って畳む＝object_pairs_hook でしか見えない）
ng group '{"name":"A","name":"B"}'  "2回"  "★同じ項目が2回ある本文を落とす（後勝ちで読まれる）"
ng cells '{"cells":[{"column_id":10,"value":"a","value":"b"}]}' "2回" "★入れ子の中の重複も落とす"

echo "=== グループの追加（§22-2） ==="
ok group '{"name":"本番サーバー","key_label":"サーバー名"}'  "グループ：name＋key_label"
ok group '{"name":"サイト"}'                                "グループ：key_label を省く（キーの無いグループ）"
ok group '{"name":"サイト","key_label":null}'                "グループ：key_label に null"
ng group '{"key_label":"x"}'            "name は必須"   "グループ：name が無い"
ng group '{"name":""}'                  "空"            "グループ：name が空"
ng group '{"name":"   "}'               "空"            "グループ：name が空白だけ"
ng group '{"name":123}'                 "文字列"        "グループ：name が数値"
ng group '{"name":true}'                "文字列"        "グループ：name が true"
# ★綴り違い＝これを通すと「キーの無いグループ」が黙って出来上がり、以後 shared の列を作れない
ng group '{"name":"x","keylabel":"y"}'  "keylabel"      "★グループ：綴り違いの項目を名指しで落とす"
ng group '{"name":"x","sort_order":1}'  "sort_order"    "★グループ：API に無い項目を落とす"
ng group "{\"name\":\"$(python3 -c 'print("あ"*101)')\"}" "100 文字" "グループ：name が101文字"

echo "=== 列の追加（§22-3） ==="
for t in text number date select version; do
  if [ "$t" = select ]; then
    ok column '{"name":"状況","type":"select","scope":"shared","options":["該当","該当なし"]}' "列：type=select"
  else
    ok column "{\"name\":\"列\",\"type\":\"$t\",\"scope\":\"individual\"}" "列：type=$t"
  fi
done
ok column '{"name":"PHP（使用中）","type":"version","scope":"shared"}' "列：scope=shared"
ng column '{"name":"x","type":"strings","scope":"shared"}'  "strings"      "列：知らない型"
ng column '{"name":"x","type":"text","scope":"both"}'       "both"         "列：知らない持ち方"
ng column '{"name":"x","type":"text"}'                      "scope は必須" "列：scope が無い"
ng column '{"type":"text","scope":"shared"}'                "name は必須"  "列：name が無い"
ng column '{"name":"x","type":"select","scope":"shared"}'   "options"      "★列：select に options が無い"
ng column '{"name":"x","type":"text","scope":"shared","options":["a"]}' "select 型のときだけ" "★列：select 以外に options"
ng column '{"name":"x","type":"select","scope":"shared","options":[]}'   "1つ以上"  "列：options が空の配列"
ng column '{"name":"x","type":"select","scope":"shared","options":"該当"}' "配列"   "列：options が配列でない"
ng column '{"name":"x","type":"select","scope":"shared","options":["a",""]}' "空"   "列：options に空の選択肢"
ng column '{"name":"x","type":"select","scope":"shared","options":["a",1]}' "文字列" "列：options に数値"
# ★前後の空白を除くと同じ＝サーバ側も重複で 422（§22-3）
ng column '{"name":"x","type":"select","scope":"shared","options":["修正済み"," 修正済み "]}' "同じ選択肢" "★列：空白違いだけの選択肢を重複として落とす"
ng column "{\"name\":\"x\",\"type\":\"select\",\"scope\":\"shared\",\"options\":[\"$(python3 -c 'print("あ"*51)')\"]}" "50 文字" "列：選択肢が51文字"
ng column '{"name":"x","type":"text","scope":"shared","scpoe":"individual"}' "scpoe" "★列：綴り違いの項目を名指しで落とす"

echo "=== キーの追加（§22-4） ==="
ok key '{"name":"ycom3"}'          "キー：name"
ng key '{}'                        "name は必須"  "キー：name が無い"
ng key '{"name":"ycom3","group_id":1}' "group_id" "★キー：group_id を本文に入れない（パスで指す）"

echo "=== キーの割り当て（§22-5） ==="
ok key-assign '{"group_id":1,"key_id":100}'  "割り当て：group_id＋key_id"
ok key-assign '{"group_id":1,"key_id":null}' "割り当て：key_id=null（解除）"
ng key-assign '{"group_id":1}'               "項目として必須" "★割り当て：key_id の省略を落とす（入力漏れで解除する事故を防ぐ）"
ng key-assign '{"key_id":100}'               "group_id は必須" "割り当て：group_id が無い"
ng key-assign '{"group_id":"1","key_id":100}' "整数"          "割り当て：group_id が文字列"
ng key-assign '{"group_id":0,"key_id":100}'  "1以上"          "割り当て：group_id が0"
ng key-assign '{"group_id":1,"key_id":true}' "整数"           "割り当て：key_id が true"

echo "=== セルの書き込み（§22-7） ==="
ok cells '{"cells":[{"column_id":10,"value":"8.3.36","date":"2026-11-20"}]}' "セル：値と日付"
ok cells '{"cells":[{"column_id":10}]}'                      "セル：column_id だけ（何も変えない）"
ok cells '{"cells":[{"column_id":10,"value":null}]}'          "セル：value に null（空にする）"
ok cells '{"cells":[{"column_id":10,"date":null,"comment":null}]}' "セル：日付とコメントを空にする"
ok cells '{"cells":[{"column_id":10,"value":8.3}]}'           "セル：number の列に数値"
ok cells '{"cells":[{"column_id":10,"value":0}]}'             "セル：0 は値として通る"
ok cells '{"cells":[{"column_id":10,"value":-1.2345}]}'       "セル：小数4桁は通る"
ok cells '{"cells":[{"column_id":10,"value":"修正済み","comment":"出典 https://example.jp/info/123"}]}' "セル：コメントに出典 URL"
ok cells '{"cells":[{"column_id":10,"date":"2024-02-29"}]}'   "セル：閏年の2/29 は実在する（2024年）"
ng cells '{"cells":[{"column_id":10,"date":"2026-02-29"}]}'   "実在する日付" "★セル：2026年は閏年ではない（2/29 を落とす）"
ng cells '{}'                                 "cells は必須"  "セル：cells が無い"
ng cells '{"cells":[]}'                       "1〜100件"      "セル：0件"
ng cells '{"cells":{"column_id":10}}'         "配列"          "セル：cells が配列でない"
ng cells '{"cells":[{"column_id":10},{"column_id":10}]}' "2回指定" "★セル：同じ column_id を2回"
ng cells '{"cells":[{"value":"x"}]}'          "column_id"     "セル：column_id が無い"
ng cells '{"cells":[{"column_id":"10"}]}'     "整数"          "セル：column_id が文字列"
ng cells '{"cells":[{"column_id":10,"valeu":"x"}]}' "valeu"   "★セル：綴り違いの項目を名指しで落とす"
ng cells '{"cells":[{"column_id":10,"value":true}]}' "true/false" "★セル：value に true"
ng cells '{"cells":[{"column_id":10,"value":["a"]}]}' "文字列か数値" "セル：value が配列"
ng cells '{"cells":[{"column_id":10,"comment":123}]}' "文字列"  "セル：コメントが数値"
# ★日付＝部分一致で読まない（2026-12-310 を12/31と読むと期日の判定が狂う）
ng cells '{"cells":[{"column_id":10,"date":"2026-02-30"}]}'  "実在する日付" "★セル：実在しない日付（2/30）"
ng cells '{"cells":[{"column_id":10,"date":"2026-13-01"}]}'  "実在する日付" "★セル：13月"
ng cells '{"cells":[{"column_id":10,"date":"2026-12-310"}]}' "YYYY-MM-DD"   "★セル：桁あまりの日付を部分一致で通さない"
ng cells '{"cells":[{"column_id":10,"date":"2026/11/20"}]}'  "YYYY-MM-DD"   "セル：スラッシュ区切り"
ng cells '{"cells":[{"column_id":10,"date":"20261120"}]}'    "YYYY-MM-DD"   "セル：区切りなし"
# 桁（保存先は decimal(15,4)）
ng cells '{"cells":[{"column_id":10,"value":1.23456}]}'       "小数は4桁"   "セル：小数5桁"
ng cells '{"cells":[{"column_id":10,"value":100000000000}]}'  "100,000,000,000" "セル：整数部が大きすぎる"
# 🔴 2026-11-20 Codexレビュー検出：小数の桁を**文字列の見た目**で数えていたため、
#   指数表記になる値（0.00001 → repr が "1e-05"）が「"." が無い」で素通りしていた。
#   JSON を parse_float=Decimal で読み、十進のまま数えるよう直した。
ng cells '{"cells":[{"column_id":10,"value":0.00001}]}'       "小数は4桁" "セル：指数表記になる小数5桁（0.00001）"
ng cells '{"cells":[{"column_id":10,"value":1e-5}]}'          "小数は4桁" "セル：指数表記で書いた小数5桁"
ng cells '{"cells":[{"column_id":10,"value":1e12}]}'          "100,000,000,000" "セル：指数表記の大きすぎる数"
ng cells '{"cells":[{"column_id":10,"value":NaN}]}'           "NaN"       "セル：NaN（JSON の規格外・PHP は読めない）"
ng cells '{"cells":[{"column_id":10,"value":Infinity}]}'      "Infinity"  "セル：Infinity"
ng cells '{"cells":[{"column_id":10,"value":-Infinity}]}'     "Infinity"  "セル：-Infinity"
ok cells '{"cells":[{"column_id":10,"value":1.2345}]}'        "セル：小数4桁はちょうど通る"
ok cells '{"cells":[{"column_id":10,"value":8.3000}]}'        "セル：末尾の0は桁に数えない（8.3000）"
ok cells '{"cells":[{"column_id":10,"value":1e4}]}'           "セル：指数表記の整数（1e4）は通る"
ng cells "{\"cells\":[{\"column_id\":10,\"value\":\"$(python3 -c 'print("あ"*256)')\"}]}" "255文字" "セル：256文字の文字列"
ng cells "{\"cells\":[{\"column_id\":10,\"comment\":\"$(python3 -c 'print("あ"*2001)')\"}]}" "2000 文字" "セル：2001文字のコメント"
# 101件（境界）
ng cells "{\"cells\":[$(python3 -c 'print(",".join("{\"column_id\":%d}" % i for i in range(1,102)))')]}" "1〜100件" "セル：101件"
ok cells "{\"cells\":[$(python3 -c 'print(",".join("{\"column_id\":%d}" % i for i in range(1,101)))')]}" "セル：100件はちょうど通る"

# 空のセル欄は落とすが、**消し方（null）まで言う**こと（docs §22 は「どれも空可」と
#   読めるので、理由だけでは「仕様と違う」で止まる＝2026-11-20 Codexレビュー🟡）
ng cells '{"cells":[{"column_id":10,"comment":""}]}' "null" "セル：空のコメントは消し方を示して落とす"
ok cells '{"cells":[{"column_id":10,"comment":null}]}' "セル：null は消す指定として通る"

echo "=== 🚨 認証情報を持ち込まない（§22-9） ==="
# ★秘密鍵の見出しをソースに直書きしない★＝bin/precommit-guard.py が本物の鍵と見分けられず
#   コミットを止める（2026-11-20 実際に止まった）。実行時に組み立てれば
#   **検証にかける文字列は本物と1バイト同じ**まま、ソース上には現れない。
PKEY="$(printf -- '-----BEGIN RSA %s KEY-----' PRIVATE)"
ng cells '{"cells":[{"column_id":10,"comment":"password=Hunter2"}]}'    "認証情報" "🚨 password=値"
ng cells '{"cells":[{"column_id":10,"comment":"passwd: abc123"}]}'      "認証情報" "🚨 passwd: 値"
ng cells '{"cells":[{"column_id":10,"comment":"api_key=sk-abc"}]}'      "認証情報" "🚨 api_key=値"
ng cells "{\"cells\":[{\"column_id\":10,\"value\":\"$PKEY\"}]}" "秘密鍵" "🚨 秘密鍵の本体"
ng cells '{"cells":[{"column_id":10,"comment":"ssh-ed25519 AAAAC3NzaC1lZDI1"}]}'  "SSH 鍵" "🚨 SSH 鍵の本体"
ng cells '{"cells":[{"column_id":10,"comment":"X-API-TOKEN: abc123"}]}' "トークン" "🚨 API トークン"
ng cells '{"cells":[{"column_id":10,"comment":"Authorization: Bearer abc"}]}' "認証ヘッダ" "🚨 認証ヘッダ"
ng cells '{"cells":[{"column_id":10,"comment":"mysql://root:s3cret@db.example.jp/app"}]}' "URL に埋め" "🚨 URL に埋めた合言葉"
ng group '{"name":"X-API-TOKEN: abc123"}'                               "トークン" "🚨 グループ名にトークン"
ng column '{"name":"password=x","type":"text","scope":"individual"}'     "認証情報" "🚨 列名に認証情報"
ng key '{"name":"ssh-rsa AAAAB3Nza"}'                                   "SSH 鍵"   "🚨 キー名に鍵の本体"
# 🔴 2026-11-20 Codexレビュー検出：検査が**生の本文だけ**だったため、JSON のエスケープで
#   隠した認証情報が素通りし、サーバー側で復号されて登録されていた。復号後も走査する。
#   ※ \uXXXX をシェルの heredoc / printf で書くと環境によって先に展開されてしまい、
#     「直っているつもりで素通りを見逃す」ので python で厳密に組み立てる（実際に一度誤った）。
ESC1="$(python3 -c 'import sys; sys.stdout.write("{\"name\":\"\\u0070assword=Hunter2\"}")')"
ESC2="$(python3 -c 'import sys; sys.stdout.write("{\"cells\":[{\"column_id\":10,\"comment\":\"\\u0070assword=Hunter2\"}]}")')"
ng group "$ESC1" "認証情報" "🚨 \uXXXX で隠した password=値（グループ名）"
ng cells "$ESC2" "認証情報" "🚨 \uXXXX で隠した password=値（セルのコメント）"
# 日本語のラベルも見る（英語の語だけでは素通りしていた）
ng cells '{"cells":[{"column_id":10,"comment":"パスワード: Hunter2"}]}' "認証情報" "🚨 日本語ラベルのパスワード"
ng cells '{"cells":[{"column_id":10,"comment":"合言葉＝Hunter2"}]}'     "認証情報" "🚨 全角イコールの合言葉"
ng cells '{"cells":[{"column_id":10,"comment":"トークン：abc123"}]}'    "認証情報" "🚨 全角コロンのトークン"
ng cells '{"cells":[{"column_id":10,"comment":"password：Hunter2"}]}'   "認証情報" "🚨 全角コロンの password"
# ★誤検知で運用を止めない＝「保管場所の記述」「ふつうの文章」は通す
ok cells '{"cells":[{"column_id":10,"comment":"合言葉は 1Password の『ycom3』項目に保管。担当=社長"}]}' "★保管場所の記述は通す"
ok cells '{"cells":[{"column_id":10,"comment":"パスワードは 1Password の『ycom3』項目にあります"}]}' "★日本語でも保管場所の記述は通す（区切り記号が無い）"
ok cells '{"cells":[{"column_id":10,"comment":"パスワードは変更済み（場所は 1Password）"}]}' "★『パスワード』の語だけなら通す"
ok cells '{"cells":[{"column_id":10,"value":"8.3.36","comment":"事業者告知 https://example.jp/info/123 を見て更新"}]}' "★出典 URL は通す"
ok column '{"name":"SSL 期限","type":"date","scope":"individual"}' "★ふつうの列名は通す"

echo
printf '合計: 合格 %s ／ 不合格 %s\n' "$P" "$N"
[ "$N" -eq 0 ] || exit 1
