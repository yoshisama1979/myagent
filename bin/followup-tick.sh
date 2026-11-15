#!/bin/bash
# followup-tick.sh — 統括の「追跡tick」を毎日起こす前段（2026-11-15 社長ご承認・案A）。
#
# 役割は2つだけ：
#   ① 社長が見る1枚（site/overseer/followups.html）を**機械で作り直す**（毎日・LLM 不使用＝無料）
#   ② やることがある日だけ claude を起こす（overseer-followup.py check の終了コードで判断）
#
# ★なぜ前段を挟むか★（comms-tick.sh と同じ考え方）
#   crontab を毎日のままにしておくと「ペースの正」が1箇所に保たれる。そのうえで、
#   宛先・期日が全部埋まって期日内の日は claude を起動しない＝**その日のトークンは0**。
#   「必要がないときは機能させない／必要なら普通に起動」（社長のご方針）に揃えている。
#
# 使い方:
#   bash bin/followup-tick.sh            # cron から（毎日）
#   bash bin/followup-tick.sh --dry-run  # 画面の作り直しと判定だけ（claude を起こさない）
set -uo pipefail
export HOME="${HOME:-/home/vpsuser}"
export PATH="/home/vpsuser/.local/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

PROJ="${MYAGENT_PROJ:-/home/vpsuser/projects/myagent}"
TOOL="$PROJ/bin/overseer-followup.py"
TICK="$PROJ/bin/agent-tick.sh"
LOG="$PROJ/data/overseer/followup-tick.log"
DRY=0
[ "${1:-}" = "--dry-run" ] && DRY=1

now() { TZ=Asia/Tokyo date '+%Y-%m-%d %H:%M:%S'; }
log() { echo "$(now) $*" >>"$LOG"; echo "$(now) $*"; }

[ -f "$TOOL" ] || { log "ERROR: $TOOL が無い"; exit 2; }

# ① 画面の作り直し（台帳が無い＝exit 2 のときは黙って飛ばす）
if out=$(python3 "$TOOL" html 2>&1); then
  log "view: $out"
else
  log "view: 作り直せませんでした（$out）"
fi

# ② やることがあるか。rc=1＝ある／0＝ない／2＝読めない／3＝ほかの処理が書いている
#    ★1 のときだけ起動する★（Codex🔴 2026-11-15）。未知のコードで起動すると、
#      Python が壊れている日に毎朝 claude を起こしてしまう（「壊れている」を「仕事がある」と誤読）。
chk=$(python3 "$TOOL" check 2>&1); rc=$?
log "check rc=$rc: $(echo "$chk" | head -1)"

case "$rc" in
  0) log "やることなし＝claude を起動しません（トークン0）"; exit 0 ;;
  1) : ;;   # ここだけが起動する道
  2) log "台帳が読めません（または想定外のエラー）＝claude を起動しません"; exit 2 ;;
  3) log "ほかの処理が台帳を書いています＝今回は見送ります"; exit 0 ;;
  *) log "ERROR: check が未知の終了コード $rc を返しました＝起動しません"; exit "$rc" ;;
esac

if [ "$DRY" = "1" ]; then
  log "--dry-run のため claude は起動しません"
  python3 "$TOOL" today
  exit 0
fi

log "追跡tick を起動します"
# ★rc を明示回収する★ set -e に任せると、非0のときに終了ログへ到達しない（Codex🟡）
if "$TICK" daily overseer-followup; then rc=0; else rc=$?; fi
log "追跡tick 終了 rc=$rc"
exit "$rc"
