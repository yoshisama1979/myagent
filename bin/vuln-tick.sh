#!/bin/bash
# 毎朝の脆弱性チェックの cron 入口（comms-tick.sh・followup-tick.sh と同じ形）。
#
# なぜラッパーにするか＝crontab の1行に環境変数とパスを詰めると長くなり、
# 直すときに crontab を触ることになる。入口はここだけにして、crontab は1行で済ませる。
#
# 使い方（cron）: 40 6 * * * /home/vpsuser/projects/myagent/bin/vuln-tick.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG="$ROOT/data/vuln-check/check.log"
mkdir -p "$ROOT/data/vuln-check"

# VULN_LOG を渡すと、256KB を超えたぶんを道具自身が切り詰める（inode は保つ）。
export VULN_LOG="$LOG"

# critical を起票する案件（2026-11-23 社長ご指示）。
#   243 ＝ 株式会社はなさか > クライアント作業 > 運用管理保守
# なぜ .env ではなくここに直書きするか＝秘密値ではなく「どこへ起票するか」の決め事で、
# 目に見えてレビューできる場所に置きたい（todo-post.py の FALLBACK_WORK_ID と同じ扱い）。
# ★ToDo は Slack も受信箱も開かれない日のための最後の経路★＝critical のときだけ起こる。
export VULN_TODO_WORK_ID="${VULN_TODO_WORK_ID:-243}"

{
  echo "=== $(date '+%F %T') 脆弱性チェック ==="
  python3 "$ROOT/bin/vuln-check.py" fetch
  # ★`&&` でつながないこと★＝取得元が1つ落ちただけで突き合わせを飛ばすと、
  #   「その日は該当が無かった」のと区別が付かない。取得の不調は check 側が
  #   自分で見つけて受信箱に言う（取得が48時間止まったら黙らない）。
  python3 "$ROOT/bin/vuln-check.py" check --mailbox --slack --todo
  RC=$?
  # ★動かなかった朝を黙らない★（2026-11-28・読み先を hana-tools の設定項目へ替えたのに合わせて）
  #   「該当なしの日は黙る」が仕様なので、**チェックが落ちた朝も同じ沈黙に見える**。
  #   読み先がローカルのファイルから API になり、認証切れ・停止で落ちる朝が現実に起こりうる。
  #   落ちたら Slack（社長だけが見るチャンネル）へ一言だけ出す。本文に台帳の中身は入れない。
  if [ "$RC" -ne 0 ]; then
    echo "⚠️ チェックが異常終了しました（rc=$RC）＝今朝は突き合わせていません"
    printf '%s\n' "⚠️ 今朝の脆弱性チェックが動きませんでした（rc=$RC）。「該当なし」ではありません。dev で data/vuln-check/check.log を確認してください" \
      | bash "$ROOT/bin/slack.sh" || echo "⚠️ その知らせも Slack へ送れませんでした"
  fi
} >> "$LOG" 2>&1
