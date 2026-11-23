#!/bin/bash
# 朝の期日シグナルを Slack へ流す cron 入口（2026-11-23 社長ご指示・便 cbaa7a）。
#
# 使い方（cron）: 55 6 * * * /home/vpsuser/projects/myagent/bin/todo-signal-tick.sh
#   ＝SSL（6:30）・脆弱性（6:40）のあと、朝礼（7:00）の前。
#   手で試すとき: bash bin/todo-signal-tick.sh --dry-run   （送らずに本文だけ出す）
#
# ★AI を通さない★ これがこの入口の要点（社長ご指示 11/20「AIに任せて漏れがあるなら
#   仕組みで解決しましょう」）。claude を起動せず、todo-brief.py の出力をそのまま Slack へ
#   流す＝並べ替え・省略・要約が入る余地が無い。信号の選び方は日付と前回の控えだけで決まる。
#
# ★控え（--record）は送信に成功したときだけ更新する★
#   控えを先に更新すると、送信が失敗した日の「今日から期日を過ぎた件」が**翌日には
#   『前からあった件』に化けて二度と鳴らない**（check-ssl.sh の警報間引きと同じ規律）。
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG="$ROOT/data/todo-manager/signal.log"
mkdir -p "$ROOT/data/todo-manager"

DRY=""
[ "${1:-}" = "--dry-run" ] && DRY=1

# ★題名を出すかどうかは1語で切り替える★（2026-11-23 社長ご判断＝Slack を見るのは社長だけ
#   なので題名を出す。チャンネルに人が入ったら `--mask` を足すだけで止まる＝
#   [[rules/automation.md]] §2 の「顧客名を外部チャンネルへ送らない」へ戻せる）。
MASK=""   # ← 社長以外も見るチャンネルになったら MASK="--mask" にする
BODY="$(cd "$ROOT" && timeout 300 python3 bin/todo-brief.py overdue --signal $MASK 2>&1)"
RC=$?
if [ "$RC" -ne 0 ]; then
  # ★取れなかったことを黙らない★＝「今日は何も無い」と区別が付かなくなる
  BODY="⚠️ 朝の期日シグナルを作れませんでした（rc=$RC）。dev で確認してください
$(printf '%s' "$BODY" | tail -5)"
fi

{
  echo "=== $(date '+%F %T') 朝の期日シグナル ==="
  if [ -n "$DRY" ]; then
    printf '%s\n' "$BODY"
    echo "（--dry-run なので送らず・控えも更新しません）"
  elif printf '%s' "$BODY" | bash "$ROOT/bin/slack.sh"; then
    echo "Slack へ送りました"
    if [ "$RC" -eq 0 ]; then
      # 送れた日だけ控えを更新する（次回の「今日から／消えた」の基準）
      (cd "$ROOT" && timeout 300 python3 bin/todo-brief.py overdue --record >/dev/null) \
        && echo "控えを更新しました" || echo "⚠️ 控えを更新できませんでした"
    else
      echo "（本文が作れていないので控えは更新しません）"
    fi
  else
    echo "⚠️ Slack へ送れませんでした＝控えは更新しません（明日もう一度同じ信号が出ます）"
  fi
} >> "$LOG" 2>&1

# ログは中身だけ切り詰める（cron が >> で開いている fd を生かすため inode を替えない）
if [ -f "$LOG" ] && [ "$(stat -c %s "$LOG")" -gt 262144 ]; then
  tail -c 131072 "$LOG" > "$LOG.keep" && cat "$LOG.keep" > "$LOG" && rm -f "$LOG.keep"
fi
