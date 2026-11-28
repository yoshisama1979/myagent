#!/usr/bin/env bash
# bin/todo-board.py（常時表示のテキストダッシュボードのデータ）の回帰テスト。
#
# rules/testing.md §2 の必須に該当（判定ロジックを持つ）。
# ★この道具が静かに壊れる形★
#   ① 取得に失敗したのに「期限切れ 0件」と出す（片づいたのか壊れたのか区別が付かない）
#   ② UTC の日付をそのまま切って1日ずらす（[:10]＝過去に2度実害）
#   ③ 毎朝の記録（todo-count-log.py）と数が食い違う（画面と推移の線が別の定義になる）
#   ④ 名前の取れない行を黙って落とし、合計と内訳が合わなくなる
# ネットワークには出ない（--todos-json で架空の応答を渡す）。本番の data/ にも書かない。
#
# 触ったら必ず流すこと：bash bin/test-todo-board.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$PROJ/bin/todo-board.py"
[ -f "$SRC" ] || { echo "❌ todo-board.py が無い" >&2; exit 2; }
P=0; N=0
ok() { P=$((P+1)); echo "  ✅ $1"; }
ng() { N=$((N+1)); echo "  ❌ $1"; [ $# -ge 2 ] && echo "      → $2"; }
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
TODAY=2026-11-28

# 架空の応答（実在の会社名・案件名を使わない）
python3 - "$T" <<'PY'
import json, sys
T = sys.argv[1]
def todo(i, wid, wname, pid, pname, cname, nwd=None, due=None, done=None, content=None):
    return {"id": i, "work_id": wid, "content": content or ("やること%d" % i),
            "next_work_date": nwd, "due_date": due, "completed_at": done,
            "work": {"id": wid, "name": wname, "project_id": pid,
                     "project": {"id": pid, "project_name": pname,
                                 "client": {"company": {"company_name": cname}}}}}
Z = "T15:00:00.000000Z"          # UTC 15:00 ＝ JST では翌日の 0:00
data = [
    # アルファ商事／サイト改修（案件2つ）
    todo(1, 10, "保守", 100, "サイト改修", "アルファ商事", nwd="2026-11-17" + Z),            # JST 11/18 → 10日
    todo(2, 10, "保守", 100, "サイト改修", "アルファ商事", due="2026-11-24" + Z),            # JST 11/25 → 3日（期限）
    todo(3, 11, "追加開発", 100, "サイト改修", "アルファ商事",
         nwd="2026-11-20" + Z, due="2026-10-28" + Z),                                        # 両方過ぎ：古い方＝期限 10/29 → 30日
    # ベータ工業／サイト改修（★同じプロジェクト名・別の会社）
    todo(4, 20, "制作", 200, "サイト改修", "ベータ工業", nwd="2026-11-26" + Z),              # JST 11/27 → 1日
    # ★境目：UTC 11/27 15:00 ＝ JST 11/28（今日）＝期限切れではない
    todo(5, 20, "制作", 200, "サイト改修", "ベータ工業", nwd="2026-11-27" + Z),
    # 数えないもの
    todo(6, 20, "制作", 200, "サイト改修", "ベータ工業", nwd="2026-11-01" + Z, done="2026-11-02T01:00:00Z"),  # 完了
    todo(7, 20, "制作", 200, "サイト改修", "ベータ工業"),                                    # 日付なし
    todo(8, 20, "制作", 200, "サイト改修", "ベータ工業", nwd="2026-12-10" + Z),              # まだ先
    # 同じ超過日数（並びが毎回同じになるか）
    todo(21, 30, "運用", 300, "社内ツール", "ガンマ社", nwd="2026-11-17" + Z),
    todo(20, 30, "運用", 300, "社内ツール", "ガンマ社", nwd="2026-11-17" + Z),
]
# 名前が取れない行（work が無い）
data.append({"id": 40, "work_id": None, "content": "迷子", "next_work_date": "2026-11-10" + Z,
             "due_date": None, "completed_at": None, "work": None})
json.dump({"success": True, "data": data}, open(T + "/todos.json", "w"), ensure_ascii=False)
json.dump(data, open(T + "/todos-bare.json", "w"), ensure_ascii=False)
json.dump({"success": False, "message": "Unauthenticated."}, open(T + "/fail.json", "w"))
json.dump({"message": "なにか"}, open(T + "/nodata.json", "w"), ensure_ascii=False)
json.dump({"success": True, "data": {"oops": 1}}, open(T + "/notlist.json", "w"))
open(T + "/broken.json", "w").write("{ not json")
json.dump({"success": True, "data": []}, open(T + "/empty.json", "w"))
PY

run() { python3 "$SRC" json --todos-json "$1" --today "$TODAY" --counts "${2:-$T/nosuch.csv}" 2>&1; }
q() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }

OUT="$(run "$T/todos.json")"

echo "=== 期限切れの判定（JST）==="
[ "$(printf '%s' "$OUT" | q "d['ok']")" = "True" ] && ok "正常に作れる" || ng "作れない" "$OUT"
[ "$(printf '%s' "$OUT" | q "d['totals']['todos']")" = "7" ] \
  && ok "★期限切れは7件（完了・日付なし・まだ先・今日が作業日 を数えない）" \
  || ng "件数が違う" "$(printf '%s' "$OUT" | q "d['totals']")"
ids="$(printf '%s' "$OUT" | q "sorted(t['id'] for p in d['projects'] for w in p['works'] for t in w['todos'])")"
case "$ids" in *" 5,"*|*" 5]"*) ng "★UTC 15:00（JST では今日）を期限切れに数えた＝1日早い" "$ids" ;;
  *) ok "★UTC 11/27 15:00 は JST 11/28＝今日なので期限切れにしない（[:10] で切ると1日早くなる）" ;; esac
one() { printf '%s' "$OUT" | q "[t for p in d['projects'] for w in p['works'] for t in w['todos'] if t['id']==$1][0]$2"; }
[ "$(one 1 "['date']")" = "2026-11-18" ] && ok "日付は JST に直して出す（UTC 11/17 15:00 → 11/18）" || ng "日付が JST でない" "$(one 1 "['date']")"
[ "$(one 1 "['days']")" = "10" ] && ok "超過日数は JST の日付で数える（10日）" || ng "超過日数が違う" "$(one 1 "['days']")"
[ "$(one 4 "['days']")" = "1" ] && ok "昨日が作業日なら 1日超過" || ng "1日超過にならない" "$(one 4 "['days']")"
[ "$(one 2 "['kind']")" = "期限" ] && ok "期限だけ過ぎていれば「期限」と出す" || ng "種類が違う" "$(one 2 "['kind']")"
[ "$(one 1 "['kind']")" = "作業日" ] && ok "作業日が過ぎていれば「作業日」と出す" || ng "種類が違う" "$(one 1 "['kind']")"
[ "$(one 3 "['kind']+str(t['days']) if False else [t for p in d['projects'] for w in p['works'] for t in w['todos'] if t['id']==3][0]['kind']")" = "期限" ] \
  && [ "$(one 3 "['days']")" = "30" ] \
  && ok "★両方過ぎていれば古い方を基準にする（期限 10/29・30日）" || ng "古い方を基準にしていない" "$(one 3 "")"

echo
echo "=== 3段のまとめ方と並び ==="
[ "$(printf '%s' "$OUT" | q "d['totals']['projects']")" = "4" ] && ok "プロジェクトは4つ（同名でも ID が違えば別）" \
  || ng "プロジェクト数が違う" "$(printf '%s' "$OUT" | q "d['totals']")"
[ "$(printf '%s' "$OUT" | q "sum(p['count'] for p in d['projects'])==d['totals']['todos']==sum(w['count'] for p in d['projects'] for w in p['works'])")" = "True" ] \
  && ok "★合計＝プロジェクトの合計＝案件の合計（保存則）" || ng "合計と内訳が合わない"
[ "$(printf '%s' "$OUT" | q "[p['max_days'] for p in d['projects']]==sorted([p['max_days'] for p in d['projects']], reverse=True)")" = "True" ] \
  && ok "プロジェクトは最も長く過ぎている順" || ng "プロジェクトの並びが違う" "$(printf '%s' "$OUT" | q "[(p['name'],p['max_days']) for p in d['projects']]")"
[ "$(printf '%s' "$OUT" | q "d['projects'][0]['max_days']")" = "30" ] && ok "先頭は 30日超過のプロジェクト" || ng "先頭が違う"
[ "$(printf '%s' "$OUT" | q "[w['max_days'] for w in d['projects'][0]['works']]")" = "[30, 10]" ] \
  && ok "案件も超過日数の大きい順" || ng "案件の並びが違う" "$(printf '%s' "$OUT" | q "[w['max_days'] for w in d['projects'][0]['works']]")"
[ "$(printf '%s' "$OUT" | q "[t['days'] for t in [w for w in d['projects'][0]['works'] if w['id']==10][0]['todos']]")" = "[10, 3]" ] \
  && ok "ToDo も超過日数の大きい順" || ng "ToDo の並びが違う"
[ "$(printf '%s' "$OUT" | q "[t['id'] for p in d['projects'] if p['id']==300 for w in p['works'] for t in w['todos']]")" = "[20, 21]" ] \
  && ok "同じ日数なら ID 順＝更新のたびに行が入れ替わらない" || ng "同じ日数の並びが定まらない"
[ "$(printf '%s' "$OUT" | q "sorted(p['client'] for p in d['projects'] if p['name']=='サイト改修')")" = "['アルファ商事', 'ベータ工業']" ] \
  && ok "★会社名を添える（同じプロジェクト名が別の会社にあっても区別が付く）" || ng "会社名が付かない"
[ "$(printf '%s' "$OUT" | q "[p['count'] for p in d['projects'] if p['name']=='（プロジェクト不明）']")" = "[1]" ] \
  && ok "★名前の取れない行を落とさず「（プロジェクト不明）」に入れる（合計を合わせる）" || ng "名前の無い行が消えた"

echo
echo "=== ★毎朝の記録（todo-count-log.py）と同じ数になる ==="
if [ -f "$PROJ/bin/todo-count-log.py" ]; then
  python3 "$PROJ/bin/todo-count-log.py" --todos-json "$T/todos.json" --today "$TODAY" --out "$T/c.csv" >/dev/null 2>&1
  cl="$(python3 -c "import csv; r=list(csv.DictReader(open('$T/c.csv')))[-1]; print(r['overdue'], r['overdue_works'])")"
  me="$(printf '%s' "$OUT" | q "str(d['totals']['todos'])+' '+str(d['totals']['works'])")"
  [ "$cl" = "$me" ] && ok "★期限切れの件数・案件数が毎朝の記録と一致する（$me）" || ng "★記録と食い違う" "記録=$cl 画面=$me"
else ok "（todo-count-log.py が無い環境＝照合を飛ばす）"; fi

echo
echo "=== ★取れなかったことを「0件」と言わない ==="
for f in fail nodata notlist broken; do
  o="$(run "$T/$f.json")"; python3 "$SRC" json --todos-json "$T/$f.json" --today "$TODAY" >/dev/null 2>&1; rc=$?
  if [ "$(printf '%s' "$o" | q "d['ok']" 2>/dev/null)" = "False" ] && [ "$rc" != "0" ] \
     && [ "$(printf '%s' "$o" | q "'totals' in d")" = "False" ]; then
    ok "★$f：ok:false・終了コード≠0・件数を出さない"
  else ng "★$f：失敗を件数つきで返した" "rc=$rc $o"; fi
done
o="$(run "$T/nosuchfile.json")"
[ "$(printf '%s' "$o" | q "d['ok']" 2>/dev/null)" = "False" ] && ok "ファイルが無くても JSON で失敗を返す（画面が理由を出せる）" || ng "失敗が JSON でない" "$o"
o="$(run "$T/empty.json")"
[ "$(printf '%s' "$o" | q "(d['ok'], d['totals']['todos'], d['projects'])")" = "(True, 0, [])" ] \
  && ok "本当に0件のときは ok:true で 0件（失敗とは別に表せる）" || ng "0件の表し方が違う" "$o"
o="$(run "$T/todos-bare.json")"
[ "$(printf '%s' "$o" | q "d['totals']['todos']")" = "7" ] && ok "配列だけの応答も読める" || ng "配列だけの応答を読めない" "$o"

echo
echo "=== 推移（毎朝の記録から）==="
[ "$(printf '%s' "$OUT" | q "d['trend']['available']")" = "False" ] && ok "記録が無ければ available:false（0 で埋めない）" || ng "記録が無いのに available"
printf 'date,open,overdue,overdue_works,no_date,closed_prev_day\n2026-11-21,10,4,2,1,0\n2026-11-27,10,9,2,1,0\nこれは壊れた行\n2026-11-28,10,7,2,1,0\n2026-10-01,10,99,2,1,0\n' > "$T/counts.csv"
O2="$(run "$T/todos.json" "$T/counts.csv")"
[ "$(printf '%s' "$O2" | q "(d['trend']['d1'], d['trend']['d7'])")" = "(-2, 3)" ] \
  && ok "前日比・7日前比を出す（7件：前日 9 → −2／7日前 4 → +3）" || ng "差が違う" "$(printf '%s' "$O2" | q "d['trend']")"
[ "$(printf '%s' "$O2" | q "[s['date'] for s in d['trend']['series']]")" = "['2026-11-21', '2026-11-27', '2026-11-28']" ] \
  && ok "系列は直近30日だけ・日付順（10/1 は入れない・壊れた行は落とす）" || ng "系列が違う" "$(printf '%s' "$O2" | q "d['trend']['series']")"
printf 'date,open,overdue,overdue_works,no_date,closed_prev_day\n2026-11-28,10,7,2,1,0\n' > "$T/one.csv"
O3="$(run "$T/todos.json" "$T/one.csv")"
[ "$(printf '%s' "$O3" | q "(d['trend']['d1'], d['trend']['d7'])")" = "(None, None)" ] \
  && ok "★比べる相手の日が無ければ差は None（0 と書かない＝変わっていないのとは別）" || ng "相手が無いのに差を出した"

echo
echo "=== 受け口と画面の約束（判定を持たせない・トークンを出さない）==="
PHPF="$PROJ/site/tools/todo-board/data.php"; HTML="$PROJ/site/todo-board/index.html"
if [ -f "$PHPF" ] && [ -f "$HTML" ]; then
  grep -v '^\s*\(\*\|//\|/\*\)' "$PHPF" | grep -qi 'API_TOKEN\|\.env\|Authorization' \
    && ng "★受け口がトークンに触れている" || ok "★受け口はトークンを読まない（取得は bin/ 側だけ）"
  grep -q "'stale' => true" "$PHPF" && ok "失敗したとき古い版を「古い」と明示して返す" || ng "stale の明示が無い"
  grep -q "http_response_code(503)" "$PHPF" && ok "古い版も無ければ 503＋ok:false（0件を返さない）" || ng "失敗時の応答が無い"
  grep -v '^\s*//' "$HTML" | grep -q 'innerHTML' \
    && ng "★画面が innerHTML を使っている（ToDo の題を HTML として解釈させない）" \
    || ok "★画面は人が書いた文字を textContent でしか入れない"
  grep -q "取得できませんでした" "$HTML" && ok "画面は失敗時に件数を出さずエラーを出す" || ng "画面に失敗時の表示が無い"
else ng "受け口か画面のファイルが無い"; fi

echo
printf '合計: 合格 %s ／ 不合格 %s\n' "$P" "$N"
[ "$N" -eq 0 ]
