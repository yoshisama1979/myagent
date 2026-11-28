#!/usr/bin/env bash
# bin/ga4-fetch.py の回帰テスト（オフライン＝BigQuery へは出ない）。
#
# 契機＝2026-09-14 hp-loop rally Cycle 051。`params` モード（T-032＝イベントパラメータ別の集計）を
# 足したとき、ga4-fetch.py にテストが1本も無かったため、引数検証の不変条件だけを先に固定する。
#
# 守りたい不変条件：
#   (1) 引数の検証は認証・BigQuery 接続より**前**に終わる（壊れた引数で課金クエリを投げない）
#   (2) `params` モードは --event 必須。イベント名・パラメータキーは英数字と _ だけ
#       （クエリパラメータで束縛するが、入口でも弾く＝多重防御）
#   (3) 既存モードの検証（--limit・日付）は変わらない＝他サイトの読みを壊さない
#
# ⚠️ 認証JSONのパスは存在しない値に固定する＝万一検証をすり抜けても接続前に exit 2 で止まる。
# 触ったら必ず流すこと：bash bin/test-ga4-fetch.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PY="$PROJ/bin/.venv/bin/python3"
[ -x "$PY" ] || PY="python3"
TOOL="$PROJ/bin/ga4-fetch.py"
[ -f "$TOOL" ] || { echo "❌ 起動位置がおかしい: $TOOL" >&2; exit 2; }

export GSC_SA_JSON="/tmp/__ga4_fetch_test_no_such_file__.json"

P=0; N=0
say_ok(){ P=$((P+1)); printf '  ✅ %s\n' "$1"; }
say_ng(){ N=$((N+1)); printf '  ❌ %s\n' "$1"; if [ -n "${2:-}" ]; then printf '      → %s\n' "$2"; fi; }

run(){ OUT="$("$PY" "$TOOL" "$@" 2>&1)"; CODE=$?; }
want_code_msg(){ # 期待コード 期待文言 ラベル
  if [ "$CODE" = "$1" ] && printf '%s' "$OUT" | grep -q -- "$2"; then say_ok "$3"
  else say_ng "$3" "exit=$CODE / $(printf '%s' "$OUT" | tr '\n' '|' | cut -c1-200)"; fi
}

echo "■ ga4-fetch.py"

run --help
if [ "$CODE" = 0 ] && printf '%s' "$OUT" | grep -q "params"; then say_ok "help に params モードが出る"
else say_ng "help に params モードが出る" "exit=$CODE"; fi

run params
want_code_msg 2 "--event" "params は --event なしで止まる（接続前）"

run params --event "stamp_get'; DROP"
want_code_msg 2 "--event" "params は不正なイベント名を弾く"

run params --event stamp_get --param "visit count"
want_code_msg 2 "--param" "params は不正なパラメータキーを弾く"

run params --event stamp_get --param visit_count
want_code_msg 2 "認証JSONが見つかりません" "正しい引数なら検証を通り、認証の段で止まる（＝検証が接続より前）"

run summary --limit 0
want_code_msg 2 "--limit" "既存：--limit 0 は弾く"

run pages --start 2026-09-10 --end 2026-09-01
want_code_msg 2 "より後" "既存：start > end は弾く"

run summary --event stamp_get
want_code_msg 2 "params モード" "--event は params 以外では受け付けない（黙って無視しない）"

echo "---"
echo "合計: 合格 $P ／ 不合格 $N"
[ "$N" = 0 ]
