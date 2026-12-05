#!/usr/bin/env bash
# crontab の控えを git 追跡下に取り直す（A-065② の恒久対処・2026-09-04 社長ご承認）
#
# なぜ要るか＝crontab は VPS の中にしか無い。控えが無いと、VPS を作り直したときに
#   「何が何時に動いていたか」を復元できない（朝礼・解析ループ8サイト・comms 取り込み等 27行）。
# なぜ自動化するか＝手動の控え（data/overseer/）は 8/19 → 9/4 の16日で2本ずれていた。
#
# OUT は BACKUP_CRONTAB_OUT で差し替えられる（テスト用・本番は既定のまま）。
# 外部送信は一切しない。VPS 内の1ファイルを上書きするだけ。
# 秘密情報は書かない＝混入を検出したら書き換えずに異常終了する（下の GUARD）。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${BACKUP_CRONTAB_OUT:-$ROOT/data/ops/crontab.txt}"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

CUR="$(crontab -l 2>/dev/null || true)"
if [ -z "$CUR" ]; then
  echo "crontab が空 or 読めない＝控えを上書きしない（既存を守る）" >&2
  exit 1
fi

# GUARD: 秘密情報が cron 行に紛れ込んだら控えに書かない（automation.md §2）
if printf '%s' "$CUR" | grep -Eiq 'token|secret|passw|bearer|api_key|xox|[A-Za-z_]*key='; then
  echo "⚠️ crontab に秘密情報らしき語を検出＝控えを更新しない。cron 側から .env へ移すこと" >&2
  exit 2
fi

{
  echo "# VPS crontab の控え（git 追跡下）"
  echo "# 目的＝A-065② の解消：VPS を再構築しても朝礼・解析ループの定義を復元できるようにする。"
  echo "# 復元＝ crontab data/ops/crontab.txt （先頭のコメント行はそのまま渡して問題ありません）"
  echo "# 生成＝ bin/backup-crontab.sh（毎朝 6:20 の cron／手動でも可）。手で編集しないこと。"
  echo "# 取得日時: $(date '+%Y-%m-%d %H:%M:%S %Z')  取得元: $(whoami)@$(hostname)"
  echo "#"
  printf '%s\n' "$CUR"
} > "$TMP"

# 中身が同じなら触らない（git の差分を無駄に出さない＝「変わった日」だけが差分に残る）
if [ -f "$OUT" ] && diff -q <(grep -v '^# 取得日時:' "$TMP") <(grep -v '^# 取得日時:' "$OUT") >/dev/null 2>&1; then
  # ★変わらない日も1行出す（K-975・2026-12-05）★＝何も出さないと、外からは
  #   「健全で無変化」と「黙って壊れた」が同じ見た目になる（2026-09-20 に triage が
  #   「9/14 に1回走ってそれきり止まっている」と読んだ＝誤報。道具が読めない形をしていた）。
  #   ファイルは触らない（git の差分を出さない）＝出すのはログの1行だけ。
  echo "$(date '+%Y-%m-%d %H:%M:%S') crontab の控えは最新（$(printf '%s\n' "$CUR" | wc -l) 行・変更なし）"
  exit 0
fi

cp "$TMP" "$OUT"
echo "$(date '+%Y-%m-%d %H:%M:%S') crontab の控えを更新: $OUT （$(printf '%s\n' "$CUR" | wc -l) 行）"
