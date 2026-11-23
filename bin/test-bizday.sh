#!/usr/bin/env bash
# bin/_bizday.py（営業日＝土日・日本の祝日を除く日の判定）の回帰テスト。
#
# rules/testing.md §2 の必須に該当（判定ロジックを持つ／無人ループから呼ばれる経路にある＝
# todo-post.py の自動起票が期日と作業日をここで決める）。
#
# ★このヘルパーが静かに壊れる形は2つ★
#   ① 祝日表を読めていないのに「祝日でない」と答える（＝11/23 を営業日に数える）
#   ② 表が切れているのに黙っている（＝来年の祝日を全部営業日に数える）
# どちらも「落ちない」ので、テストは**答えの中身**と**警告の文**の両方を見る。
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$PROJ/bin/_bizday.py"
TABLE="$PROJ/config/jp-holidays.txt"
[ -f "$SRC" ] || { echo "❌ _bizday.py が無い" >&2; exit 2; }
[ -f "$TABLE" ] || { echo "❌ 祝日表（config/jp-holidays.txt）が無い" >&2; exit 2; }
P=0; N=0
ok() { P=$((P+1)); echo "  ✅ $1"; }
ng() { N=$((N+1)); echo "  ❌ $1"; [ $# -ge 2 ] && echo "      → $2"; }
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT

# python 側の判定を1行ずつ呼ぶ（実装の文字列を grep するテストにしない＝実際に呼ぶ）
bd() { PYTHONPATH="$PROJ/bin" python3 -c "
import datetime, sys
from _bizday import (is_business_day, is_holiday, next_business_day,
                     coverage_end, table_warning, load_holidays)
d = lambda s: datetime.date.fromisoformat(s)
print($1)
" 2>&1; }

want() {  # $1=式 $2=期待 $3=言い方
  local got; got="$(bd "$1")"
  if [ "$got" = "$2" ]; then ok "$3"; else ng "$3" "期待 $2 ／ 実際 $got（式: $1）"; fi
}

echo "=== 祝日表（内閣府の公式 CSV から生成）==="
want "len(load_holidays()) >= 30" "True" "表が読めている（30件以上）"
want "is_holiday(d('2026-11-23'))" "True" "★勤労感謝の日（2026-11-23）を祝日と答える"
want "is_holiday(d('2026-09-22'))" "True" "★国民の休日（2026-09-22）も祝日に数える"
want "is_holiday(d('2026-03-20'))" "True" "★春分の日（計算では出せない日）が表に入っている"
want "is_holiday(d('2026-11-24'))" "False" "平日は祝日でない"

echo
echo "=== 営業日かどうか ==="
want "is_business_day(d('2026-11-24'))" "True" "火曜は営業日"
want "is_business_day(d('2026-11-21'))" "False" "土曜は営業日でない"
want "is_business_day(d('2026-11-22'))" "False" "日曜は営業日でない"
want "is_business_day(d('2026-11-23'))" "False" "★祝日は営業日でない（ここが抜けると 11/23 に起票される）"

echo
echo "=== 翌営業日（起票した当日は返さない）==="
want "str(next_business_day(d('2026-11-24')))" "2026-11-25" "平日の翌日は翌日"
want "str(next_business_day(d('2026-11-20')))" "2026-11-24" "★金曜＋月曜が祝日 → 土日と祝日を越えて火曜"
want "str(next_business_day(d('2026-11-19')))" "2026-11-20" "木曜の翌日は金曜（寄せない）"
want "str(next_business_day(d('2026-11-21')))" "2026-11-24" "土曜に起票 → 火曜（日曜・祝日を飛ばす）"
want "str(next_business_day(d('2026-11-23')))" "2026-11-24" "祝日に起票 → 翌日"
want "str(next_business_day(d('2026-05-01')))" "2026-05-07" "★連休（5/2土〜5/6休日）をまたぐ"
want "str(next_business_day(d('2026-12-31')))" "2027-01-04" "★年をまたぐ（元日・土日）"
# ★当日は返さない★＝起票した日を期日・作業日にしない（その日はもう手が埋まっている）
want "next_business_day(d('2026-11-24')) > d('2026-11-24')" "True" "★当日は返さない"

echo
echo "=== ★表が古くなったら黙らない（いちばん静かに壊れる経路）==="
printf '# 空の表\n' > "$T/empty.txt"
want "table_warning(d('2026-11-23'), '$T/empty.txt') != ''" "True" "★表が空なら警告する"
want "'読めません' in table_warning(d('2026-11-23'), '$T/nosuch.txt')" "True" "★表が無ければ警告する"
printf '2026-01-01\t元日\n2026-11-23\t勤労感謝の日\n' > "$T/short.txt"
want "'切れています' in table_warning(d('2026-12-01'), '$T/short.txt')" "True" "★今日が表の範囲より後なら警告する"
want "'60 日' in table_warning(d('2026-11-23'), '$T/short.txt') or '日です' in table_warning(d('2026-11-23'), '$T/short.txt')" "True" \
  "★終わりが近いうちに警告する（切れてから気づかないため）"
want "table_warning(d('2026-11-23')) == ''" "True" "本物の表はまだ余裕がある（鳴りっぱなしにしない）"
want "str(coverage_end())" "2027-11-23" "表の終わりを答える"
# ★環境変数で差し替えられる（テストが古い表を見せるため）
got="$(MYAGENT_JP_HOLIDAYS="$T/short.txt" PYTHONPATH="$PROJ/bin" python3 -c "
from _bizday import coverage_end; print(coverage_end())")"
if [ "$got" = "2026-11-23" ]; then ok "MYAGENT_JP_HOLIDAYS で表を差し替えられる"; else ng "表を差し替えられない" "$got"; fi

echo
echo "=== 表が壊れていても全部無効にしない ==="
printf '2026-11-23\t勤労感謝の日\nこれは日付でない行\n2026-12-25\tクリスマス（架空）\n' > "$T/dirty.txt"
want "len(load_holidays('$T/dirty.txt'))" "2" "★読めない行だけ落として残りは使う"
want "is_holiday(d('2026-11-23'), '$T/dirty.txt')" "True" "壊れた行の前の行は生きている"

echo
printf '合計: 合格 %s ／ 不合格 %s\n' "$P" "$N"
[ "$N" -eq 0 ]
