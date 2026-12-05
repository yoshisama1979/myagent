#!/usr/bin/env bash
# bin/backup-crontab.sh（crontab の控えを毎朝取り直す）の回帰テスト（K-975・2026-12-05）。
#
# 守りたい不変条件：
#   (1) 変わらない日は控えを触らない（git の差分を出さない）が、**ログには1行出す**
#       ＝「健全で無変化」と「黙って壊れた」を外から区別できる（2026-09-20 の誤報の原因）
#   (2) crontab が空・読めないとき、既存の控えを上書きしない
#   (3) 秘密らしい語が cron 行にあったら控えに書かない
# ⚠️ 本物の crontab は読まない・書かない（crontab コマンドは代役）。控えの出力先も一時ディレクトリ。
# 触ったら必ず流すこと：bash bin/test-backup-crontab.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$PROJ/bin/backup-crontab.sh"
[ -f "$SRC" ] || { echo "❌ 起動位置がおかしい: $PROJ" >&2; exit 2; }
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/fakebin"
cat > "$T/fakebin/crontab" <<'C'
#!/usr/bin/env bash
# 代役：-l のときだけ FAKE_CRON の中身を返す。それ以外（書き込み）は呼ばれたら記録して失敗する。
if [ "${1:-}" = "-l" ]; then
  [ "${FAKE_CRON_FAIL:-}" = "1" ] && exit 1
  cat "$FAKE_CRON"; exit 0
fi
echo "called: $*" >> "$FAKE_CRON.writes"; exit 1
C
chmod +x "$T/fakebin/crontab"
export PATH="$T/fakebin:$PATH" FAKE_CRON="$T/cron.txt" BACKUP_CRONTAB_OUT="$T/out/crontab.txt"
mkdir -p "$T/out"
P=0; N=0
ok(){ P=$((P+1)); printf '  ✅ %s\n' "$1"; }
ng(){ N=$((N+1)); printf '  ❌ %s\n' "$1"; [ -n "${2:-}" ] && printf '      → %s\n' "$(printf '%s' "$2" | tr '\n' ' ' | cut -c1-220)"; }
run(){ OUT="$(bash "$SRC" 2>&1)"; RC=$?; }
has(){ case "$2" in *"$1"*) return 0 ;; *) return 1 ;; esac; }

echo "=== 初回：控えを作る ==="
printf '0 5 * * * /opt/x/a.sh\n30 6 * * 1 /opt/x/weekly.sh >> /tmp/weekly.log 2>&1\n' > "$FAKE_CRON"
run
if [ "$RC" -eq 0 ] && [ -f "$BACKUP_CRONTAB_OUT" ]; then ok "控えが作られる"; else ng "控えが作られる" "rc=$RC $OUT"; fi
if grep -q '^0 5 \* \* \* /opt/x/a.sh$' "$BACKUP_CRONTAB_OUT" && grep -q '/opt/x/weekly.sh' "$BACKUP_CRONTAB_OUT"; then ok "cron の行がそのまま入る"; else ng "cron の行がそのまま入る"; fi
if has "控えを更新" "$OUT" && has "2 行" "$OUT"; then ok "更新したことと行数を言う"; else ng "更新したことと行数を言う" "$OUT"; fi
if printf '%s' "$OUT" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9:]{8} '; then ok "ログの行に日時が付く（いつ走ったかが残る）"; else ng "ログの行に日時が付く" "$OUT"; fi
if crontab "$BACKUP_CRONTAB_OUT" 2>/dev/null; then ng "（代役の確認）"; else ok "（代役の crontab は書き込みを受け付けない）"; fi
rm -f "$FAKE_CRON.writes"

echo "=== 変わらない日 ==="
sum1="$(md5sum < "$BACKUP_CRONTAB_OUT")"; sleep 1
run
if [ "$RC" -eq 0 ]; then ok "変わらない日も正常終了"; else ng "変わらない日も正常終了" "rc=$RC"; fi
if [ "$(md5sum < "$BACKUP_CRONTAB_OUT")" = "$sum1" ]; then ok "★変わらない日は控えを1バイトも触らない（取得日時も進めない＝git の差分を出さない）"; else ng "★変わらない日は控えを触らない"; fi
if has "控えは最新" "$OUT" && has "変更なし" "$OUT" && has "2 行" "$OUT"; then ok "★変わらない日もログに1行出す（沈黙を故障と同じ見た目にしない）"; else ng "★変わらない日もログに1行出す" "[$OUT]"; fi
if [ "$(printf '%s\n' "$OUT" | grep -c .)" -eq 1 ]; then ok "出すのは1行だけ"; else ng "出すのは1行だけ" "$OUT"; fi

echo "=== 変わった日 ==="
printf '0 5 * * * /opt/x/a.sh\n' > "$FAKE_CRON"
run
if grep -q '/opt/x/weekly.sh' "$BACKUP_CRONTAB_OUT"; then ng "消えた行が控えからも消える"; else ok "消えた行が控えからも消える"; fi
if has "控えを更新" "$OUT" && has "1 行" "$OUT"; then ok "変わった日は「更新」と言う（「最新」と言わない）"; else ng "変わった日は「更新」と言う" "$OUT"; fi

echo "=== 既存の控えを守る ==="
sum2="$(md5sum < "$BACKUP_CRONTAB_OUT")"
: > "$FAKE_CRON"; run
if [ "$RC" -ne 0 ] && [ "$(md5sum < "$BACKUP_CRONTAB_OUT")" = "$sum2" ]; then ok "★crontab が空なら上書きせず異常終了"; else ng "★crontab が空なら上書きしない" "rc=$RC"; fi
if has "控えは最新" "$OUT"; then ng "空のとき「最新」と言わない" "$OUT"; else ok "空のとき「最新」と言わない"; fi
printf '0 5 * * * /opt/x/a.sh\n' > "$FAKE_CRON"; FAKE_CRON_FAIL=1 run
if [ "$RC" -ne 0 ] && [ "$(md5sum < "$BACKUP_CRONTAB_OUT")" = "$sum2" ]; then ok "★crontab を読めないときも上書きしない"; else ng "★crontab を読めないときも上書きしない" "rc=$RC"; fi
for w in 'API_TOKEN=abc' 'X_SECRET=1' 'password=1' 'Authorization: Bearer zzz' 'MYKEY=1'; do
  printf '0 5 * * * %s /opt/x/a.sh\n0 9 * * * /opt/x/new.sh\n' "$w" > "$FAKE_CRON"; run
  if [ "$RC" -eq 2 ] && [ "$(md5sum < "$BACKUP_CRONTAB_OUT")" = "$sum2" ] && ! grep -q 'new.sh' "$BACKUP_CRONTAB_OUT"; then ok "★秘密らしい語（${w%%=*}…）があれば控えに書かない"; else ng "★秘密らしい語があれば書かない: ${w%%=*}" "rc=$RC"; fi
done
if [ -e "$FAKE_CRON.writes" ]; then ng "★本体は crontab へ書き込まない" "$(cat "$FAKE_CRON.writes")"; else ok "★本体は crontab へ書き込まない（読むだけ）"; fi
if [ "$(ls "$T/out" | wc -l)" -eq 1 ]; then ok "出力先に余計なファイルを残さない"; else ng "出力先に余計なファイルを残さない" "$(ls "$T/out")"; fi

echo
printf '合計: 合格 %s ／ 不合格 %s\n' "$P" "$N"
[ "$N" -eq 0 ] || exit 1
