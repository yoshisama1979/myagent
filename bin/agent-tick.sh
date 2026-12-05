#!/bin/bash
# agent-tick — 無人運用の単一ディスパッチャ（システム cron が回す）。
# 堅牢な番人（多重起動防止 flock / fetch / heartbeat / 失敗通知）として、
# Slack 新着を1回だけ取り込んだあと、mailbox の宛先ごとに必要なエージェントだけを
# ヘッドレス起動する。fetch は last-seen を進めるため「1プロセスが所有」する＝多重 fetch 競合を防ぐ。
#
#   1) slack-poll.py fetch … 社長Slackの新着を mailbox へ取り込む（純シェル・確実・低コスト）
#      ＊メインロックの**外**・専用ロックで実行する（重い解析の完走を待たない＝相談の返事を遅らせない）
#   2) 宛先ごとに振り分け：
#        to: hanasaka-main あり        → claude -p /chat        （社長との会話・スレッド返信）
#      （to: talk ＝相談chは**このスクリプトが扱わない**。bin/talk-tick.sh が別ロック・別cronで捌く
#        ＝重い解析が回っていても会話だけは止めない。2026-08-19 の分離）
#        to: memo あり（反応tick）     → claude -p /memo-triage （#memo の新着メモを軽く点検・曖昧点だけ確認→memo-stock へ退避）
#        daily memo（夜バッチ）        → claude -p /memo-intake （memo-stock の当日メモを notes.html へまとめて整理）
#        to: overseer あり / daily指定 → claude -p /overseer    （統括）
#      （--permission-mode acceptEdits ＝ 編集は自動承認／Bash は settings.local.json の許可リストのみ）
#   3) ハートビート … 毎回 last-tick を記録（沈黙＝不明、を解消。Web からも確認可）
#   4) 失敗時は社長Slackへ通知（1時間スロットル）＝「私が見てない間に壊れてた」を防ぐ
#
# 設計上の「黙って壊れる」対策（Codexレビュー反映 2026-06-18）：
#   - 失敗は1件で握り潰さず FAILURES に積み、heartbeat/status に全て残す
#   - mailbox の new/ 不在・heartbeat 書き込み失敗を「idle/正常」に化けさせず alert
#   - timeout は --kill-after で子プロセス残留を始末／tick.log はサイズ超過で末尾保持に切り詰め
#
# 使い方（cron）:
#   */10 * * * * /home/vpsuser/projects/myagent/bin/agent-tick.sh                # 10分ごと：受信+対応
#   0 1   * * * /home/vpsuser/projects/myagent/bin/agent-tick.sh daily overseer        # 1日1回：overseer 精密診断
#   0 7   * * * /home/vpsuser/projects/myagent/bin/agent-tick.sh daily partner         # 毎朝7:00：経営パートナーの朝礼ブリーフィング（手動テスト＋合意後に有効化）
#   0 2   * * * /home/vpsuser/projects/myagent/bin/agent-tick.sh daily hp-loop-ycom    # HP解析（サイト別。**頻度は案件ごと＝data/hp-loop/config.md の「解析ペース」表・既定5日に1回**。
#                                                                                     #   cron は毎日呼び、走る日は bin/hp-loop-due.py が決める＝2026-09-01 社長決定）
#   0 5   * * * /home/vpsuser/projects/myagent/bin/agent-tick.sh daily blog-loop-ycom  # ブログ診断（B/T提案）
#   30 5  * * 1 /home/vpsuser/projects/myagent/bin/agent-tick.sh daily blog-write-ycom   # ブログ新規記事→WP下書き（週次・月曜＝在庫凍結中の右サイズ化 2026-07-08）
#   0 6   * * 1 /home/vpsuser/projects/myagent/bin/agent-tick.sh daily blog-improve-ycom # ブログ既存記事の改善版（週次・月曜＝同上）
#   0 23  * * * /home/vpsuser/projects/myagent/bin/agent-tick.sh daily memo              # 日常メモ：#memo の当日分を notes.html へまとめて整理（夜バッチ）
#
# automation.md：外部送信は各モードのルールで社長専用チャンネルに限定。raw mv は使わず slack-poll done。
set -uo pipefail

# --- cron 環境対策：claude が内部で使う node 等のため PATH/HOME を明示 ---
export HOME="/home/vpsuser"
export PATH="/home/vpsuser/.local/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

PROJ="/home/vpsuser/projects/myagent"
cd "$PROJ" || exit 1
PY="$PROJ/bin/.venv/bin/python3"
CLAUDE="/home/vpsuser/.local/bin/claude"
# --- メモリ枯渇時に「社長の作業机」を巻き添えにしない（2026-07-31 社長承認・OOM対策①）---
# 契機＝07-30 02:19 と 07-31 10:05 の2回、このVPS（RAM 5.8GB）でメモリが尽き、カーネルが
# user@1000.service（社長のログインセッションを束ねる systemd）を殺した＝配下の tmux が全滅した。
# 実測では claude プロセス2本が計5.3GB を占めており、cron 起動の claude 自身は 90MB＝健全だった。
# oom_score_adj は fork で子に継承されるので、ここで 800 を付けておけば暴走した子孫ごと
# 「カーネルが最初に殺す候補」になり、tmux とログインセッション（adj 100〜200）が生き残る。
# 無人ループは殺されても次の周期で拾えるが、tmux が落ちると社長の手が止まるための優先順位。
# choom は timeout の下で exec して claude 本体になる（プロセスは増えず timeout の kill 対象は同じ）。
# choom が無い環境では黙って素通りする＝起動を止めない。
if command -v choom >/dev/null 2>&1; then CHOOM=(choom -n 800 --); else CHOOM=(); fi

# --- エージェント別のモデル指定（2026-11-15 社長ご指示：統括は fable 5.2）---------------
# 指定が無いエージェントは --model を付けない＝アカウントの既定モデルのまま（従来の挙動）。
# ★エイリアス（'fable'）ではなく完全名で固定する理由：'fable' は常に最新を指すので、
#   5.3 が出た日に黙ってモデルが変わる。どのモデルで回したかを掲示板の履歴と突き合わせられる
#   ようにするため、版まで焼き付けて「変えるのは人の判断」にする。
# 環境変数で上書きできる（テスト・一時的な切り替え用）。存在しない名前は claude 側が
# unrecognized_model で即座に落ちるので、黙って別モデルで回ることはない。
agent_model() {
  case "$1" in
    overseer|overseer-followup) printf '%s' "${OVERSEER_MODEL-claude-fable-5-2}" ;;
    *)        printf '%s' "" ;;
  esac
}
LOG="$PROJ/data/overseer/tick.log"
LOG_MAX_BYTES=1048576                                # 1MB を超えたら末尾512KBに切り詰め
HEARTBEAT_WEB="$PROJ/site/overseer/last-tick.txt"   # Web から生存確認できる場所
LOCK="$PROJ/data/overseer/.tick.lock"
LAST_ALERT="$PROJ/data/overseer/.last-alert"        # Slack通知のスロットル用（既定ch）
PARTNER_ALERT="$PROJ/data/overseer/.last-alert-partner"  # #partner 向け警報のスロットル用（既定chとは独立）
MAILBOX_NEW="$PROJ/data/mailbox/new"                # 受信箱（1ファイル=1メッセージ・JSON）
mkdir -p "$PROJ/data/overseer"

MODE="${1:-normal}"          # normal | daily
FORCE_AGENT="${2:-}"         # daily のとき強制起動するエージェント（既定 overseer）
[ "$MODE" = "daily" ] && [ -z "$FORCE_AGENT" ] && FORCE_AGENT="overseer"
now() { date '+%Y-%m-%d %H:%M:%S %Z'; }

# --- 失敗の蓄積（単値上書きで先の失敗を消さない＝Codex🔴1） ---
# あわせて故障イベントを failures.jsonl に1行追記（切り詰めなし＝system-health.py T-018 の
# 正確な7日集計のソース。tick.log は1MB超で末尾512KBに切り詰められ約1.5日分しか残らないため。
# ローテ（60日）は system-health.py が毎日実施。タグは英数字のみ＝JSON安全）
FAILLOG="$PROJ/data/overseer/failures.jsonl"
FAILURES=()
fail() {
  FAILURES+=("$1")
  printf '{"ts":"%s","fail":"%s"}\n' "$(date -Iseconds)" "$1" >>"$FAILLOG" 2>/dev/null || true
}
status_str() { if [ "${#FAILURES[@]}" -eq 0 ]; then echo "ok"; else echo "${FAILURES[*]}"; fi; }

# --- 失敗を社長Slackへ通知（claude非依存・純シェル経由・1時間スロットル） ---
# 第2引数でスロットル用ファイルを差し替えられる（既定＝$LAST_ALERT）。重要度の違う警報が
# 互いを握り潰さないようにするため＝partner_alert が独立スロットルなのと同じ理由（2026-07-31 追加）。
# 定義位置がメインロックより前なのは、下の OOM 検知がロック外で鳴らす必要があるため（同上）。
alert() {
  local msg="$1"
  local throttle="${2:-$LAST_ALERT}"
  echo "$(now) [ALERT] $msg" >>"$LOG"
  if [ -f "$throttle" ]; then
    local last age
    last=$(cat "$throttle" 2>/dev/null || echo 0)
    [[ "$last" =~ ^[0-9]+$ ]] || last=0          # 壊れた値で算術が落ちないように（Codex🟡6）
    age=$(( $(date +%s) - last ))
    [ "$age" -lt 3600 ] && return 0              # 1時間以内に通知済みなら鳴らさない（スパム防止）
  fi
  # ★送信結果を $LOG へ直接リダイレクトしない（2026-08-20 Codexレビュー）：
  #   リダイレクト先が書けない状況（ディスク満杯・権限異常）では**コマンドそのものが実行されない**。
  #   ところが「ログが書けない」は、まさに警報を出したい場面のひとつ（label-logwrite で検知している）。
  #   つまり最も鳴ってほしいときに鳴らない構造だった。送信を先に済ませ、記録は後から best-effort で行う。
  local out send_rc
  out=$(printf '⚠️ agent-tick 異常\n%s\n（%s）\n生存確認: http://100.123.104.87/overseer/last-tick.txt' \
        "$msg" "$(now)" | "$PY" "$PROJ/bin/slack-poll.py" post 2>&1)
  send_rc=$?
  printf '%s\n' "$out" >>"$LOG" 2>/dev/null || true
  [ "$send_rc" -eq 0 ] && date +%s >"$throttle" 2>/dev/null
}

# --- proc 読み取りヘルパー（OOM検知と137判別で共用）---
# 同じ awk を3箇所に散らすと、片方だけ直して静かに食い違う（例：vmstat の項目名が変わったとき）。
# 単調増加の秒（実行時間の計測用）。時刻補正の影響を受けない。
mono_sec() {
  local up
  up=$(cut -d' ' -f1 /proc/uptime 2>/dev/null)
  if [[ "$up" =~ ^([0-9]+) ]]; then echo "${BASH_REMATCH[1]}"; else date +%s; fi
}

oom_kill_count() { awk '/^oom_kill /{print $2; exit}' /proc/vmstat 2>/dev/null || true; }
mem_avail_mb()   { awk '/^MemAvailable/{printf "%dMB", $2/1024}' /proc/meminfo 2>/dev/null; }

# --- OOM kill の検知（2026-07-31 社長承認・Codexレビュー反映でメインロックの外へ）---
# 契機＝07-30/07-31 の2回、メモリ枯渇でカーネルが社長のログインセッションを殺し tmux が全滅したが、
# 誰も気づかず社長が手元で異変に気づくまで分からなかった。/proc/vmstat の oom_kill は起動時0からの
# 単調増加カウンタで sudo 不要＝journal を読む権限が要らない（system-health.py は日次＝翌朝01:15まで
# 気づけないため、通知はここに置く）。
#
# ★メインロックより前に置く理由（Codex🔴）：実際の OOM 2回はどちらも「ヘッドレス claude 実行中」＝
#   メインロックが握られている時間帯に起きた。ロックの内側に置くと、いちばん鳴ってほしい場面で
#   毎回 25分（daily は最大60分）遅れる＝「即時通知」という設計目的を満たさない。
#   代わりに OOM 専用の短いロックで read→通知→write を直列化する（取れなければ他の tick が
#   今まさに同じ判定をしている＝取りこぼしゼロで黙って抜ける）。
# ★通知に失敗したらカウンタを進めない（Codex🔴）：進めてしまうと次回は差分ゼロになり、その OOM は
#   二度と通知されない。Slack 投稿が失敗した回は据え置いて次の tick で再試行する。
# ★カウンタが減ったら再起動＝差分を取らず値だけ更新（負の差分で鳴らさない）。
OOM_COUNT="$PROJ/data/overseer/.oom-count"
oom_now=$(oom_kill_count)
if [[ "${oom_now:-}" =~ ^[0-9]+$ ]]; then
  exec 8>"$PROJ/data/overseer/.oom.lock"
  if flock -n 8; then
    oom_prev=$(cat "$OOM_COUNT" 2>/dev/null || echo "")
    oom_save=1
    if [ -f "$OOM_COUNT" ] && ! [[ "$oom_prev" =~ ^[0-9]+$ ]]; then
      fail "oom-count-broken"                    # 破損を無言で「初回」に化けさせない（Codex🟡）
      oom_prev=""
    fi
    [[ "$oom_prev" =~ ^[0-9]+$ ]] || oom_prev=""
    if [ -n "$oom_prev" ] && [ "$oom_now" -gt "$oom_prev" ]; then
      fail "oom-kill($((oom_now - oom_prev)))"
      # スロットルは独立（fetch失敗等の日常的な警報に最重要の OOM を握り潰させない）
      alert "メモリ枯渇でカーネルがプロセスを $((oom_now - oom_prev)) 件強制終了しました（OOM kill）。tmux やヘッドレス実行が落ちている可能性があります。空きメモリ: $(mem_avail_mb)" \
        "$PROJ/data/overseer/.last-alert-oom" || oom_save=0
    fi
    if [ "$oom_save" -eq 1 ]; then
      # 原子的に更新（直接上書きだと途中終了で空ファイル化し、次回「初回」に化ける＝Codex🟡）
      if ! { printf '%s\n' "$oom_now" >"$OOM_COUNT.tmp" && mv -f "$OOM_COUNT.tmp" "$OOM_COUNT"; }; then
        fail "oom-count-write"                   # 保存できない＝以後ずっと検知できないので黙らない
        rm -f "$OOM_COUNT.tmp" 2>/dev/null || true
      fi
    else
      echo "$(now) [warn] OOM を検知しましたが通知に失敗＝カウンタを据え置き、次の tick で再通知します" >>"$LOG"
    fi
  fi
  exec 8>&-
fi

# --- 1) 新着取り込み（純シェル・LLM不要）---
# ★メインロックより前に置く理由（2026-08-19 社長決定「会話と日1回の重い処理を分ける」）：
#   取り込みをメインロックの内側に置くと、hp-loop 等が最大25分回っている間ずっと Slack の
#   新着が mailbox に入らない＝相談チャンネルに書いても最悪25分返事が来ない。会話の価値は
#   速さなので、重い処理の完走を待たせない。OOM 通知を先に出しているのと同じ判断
#   （「いちばん効いてほしい場面で毎回25分遅れる」を避ける）。
# ★専用ロックで直列化する：fetch は last-seen を進めるので同時に2本走らせてはいけない。
#   取れなければ他の tick が今まさに取り込み中＝取りこぼしゼロで黙って抜ける。
# 出力は「» 」接頭辞つきで記録（Slack本文由来の改行が偽の制御マーカー行になるのを防ぐ＝claude出力と同じ理由）
exec 7>"$PROJ/data/overseer/.fetch.lock"
if flock -n 7; then
  "$PY" bin/slack-poll.py fetch 2>&1 | sed 's/^/» /' >>"$LOG"
  if [ "${PIPESTATUS[0]}" -ne 0 ]; then
    echo "$(now) [warn] fetch失敗" >>"$LOG"
    fail "fetch-fail"
    alert "Slack新着の取り込み(fetch)に失敗しました。トークン/ネットワークを確認してください。"
  fi
fi
exec 7>&-

# daily がロックを待ち切れずに諦めたときの記録（K-977・2026-12-05）。
# ★なぜ要るか★＝それまでは tick.log に1行出して exit 0 するだけだった。tick.log は約1.5日ぶんしか
#   残らないので、**その日の解析が丸ごと消えたことを誰も知らないまま**次の解析日（5日後）まで空く。
#   flock は同時実行と重複を防ぐが、取りこぼしは防がない。
#   failures.jsonl に残す＝system-health の毎日の診断（7日集計）に必ず出る。
#   Slack の警報は足していない（新しい自動送信は社長合意の後＝automation.md）。
DAILY_LOCK_WAIT=3600     # 反応tickの最悪保持時間（複数エージェント×各~930s）を上回る余裕
daily_lock_missed() {    # $1=対象（daily の第2引数。無ければ空）
  local who="${1//[^a-zA-Z0-9_-]/_}"
  echo "$(now) [skip] daily: $((DAILY_LOCK_WAIT / 60))分待ってもロックを取得できずスキップ${who:+（$who）}＝今日の分は走っていません" >>"$LOG"
  fail "daily-lock-timeout${who:+($who)}"
}

# --- 多重起動防止 ---
# normal（反応ティック）は前回が走っていれば静かにスキップ（取りこぼしても次の */N で拾える）。
# daily（強制起動）は取りこぼすと「毎日忘れず解析」の規律が崩れるので、ロックを最大15分待つ。
# （同時刻の */N ティックと衝突しても skip させない＝mode=daily が 0回になっていたバグ対策。2026-06-19）
exec 9>"$LOCK"
if [ "$MODE" = "daily" ]; then
  # 待ち時間は「反応tickの最悪保持時間（複数エージェント×各~930s）」を上回る余裕を取る。
  if ! flock -w "$DAILY_LOCK_WAIT" 9; then
    daily_lock_missed "$FORCE_AGENT"
    exit 0
  fi
else
  if ! flock -n 9; then
    echo "$(now) [skip] 前回の tick がまだ実行中。今回はスキップ" >>"$LOG"
    exit 0
  fi
fi

# --- tick.log の肥大防止（末尾を残して切り詰め＝Codex🟢7） ---
if [ -f "$LOG" ]; then
  sz=$(wc -c <"$LOG" 2>/dev/null || echo 0)
  if [ "${sz:-0}" -gt "$LOG_MAX_BYTES" ]; then
    tail -c 524288 "$LOG" >"$LOG.tmp" 2>/dev/null && mv -f "$LOG.tmp" "$LOG"
    echo "$(now) [log] tick.log が ${sz}B を超えたため末尾512KBに切り詰め" >>"$LOG"
  fi
fi

# --- 朝礼(partner)の失敗を #partner にも通知（社長合意 2026-07-24・#2「今日いちばん効く」） ---
# 従来 alert() は既定ch（ウェブ解析）だけに出るため、社長は #partner で朝礼が「無い」ことで
# しか気づけなかった。伴走の中核なので、失敗を社長が普段見る #partner へ届ける（既定chの警報は
# 従来どおり残す＝systemic な失敗ストリームを消さない）。スロットルは既定chと独立（互いに握り潰さない）。
partner_alert() {
  local msg="$1"
  echo "$(now) [ALERT:partner] $msg" >>"$LOG"
  if [ -f "$PARTNER_ALERT" ]; then
    local last age
    last=$(cat "$PARTNER_ALERT" 2>/dev/null || echo 0)
    [[ "$last" =~ ^[0-9]+$ ]] || last=0
    age=$(( $(date +%s) - last ))
    [ "$age" -lt 3600 ] && return 0
  fi
  printf '⚠️ 朝礼ブリーフィングが正常に完了しませんでした\n%s\n（%s）\n※自動警報です（次の実行で自動再試行します）。\n生存確認: http://100.123.104.87/overseer/last-tick.txt' \
    "$msg" "$(now)" | "$PY" "$PROJ/bin/slack-poll.py" post --as partner --channel report >>"$LOG" 2>&1 \
    && date +%s >"$PARTNER_ALERT"
}

# --- 受信箱の健全性（new/ 不在・権限異常を「idle」に化けさせない＝Codex🔴3） ---
MAILBOX_OK=1
if [ ! -d "$MAILBOX_NEW" ]; then
  MAILBOX_OK=0
  fail "mailbox-missing"
  alert "mailbox の new/ がありません（$MAILBOX_NEW）。受信処理をスキップします。"
fi

# --- 連続タイムアウトのクールダウン（2026-07-31 社長承認）---
# 契機＝07-31 12:19〜13:10。hp-loop:ycom が25分でタイムアウトし、その13秒後に同じ処理を再実行して
# また25分でタイムアウト＝51分間サーバが高負荷になり、その最中に OOM が2回起きた（空きメモリ262MB）。
# 25分かけて終わらなかった処理を同じ条件ですぐ回しても結果は同じ＝待ってから再挑戦する。
#   1回目 → 30分待つ／2回目以降（連続）→ 6時間待つ（同じ処理を1日中回し続けない）。完走でリセット。
# 状態＝data/overseer/.cooldown-<label>（「連続回数 解除時刻(epoch)」の1行）。壊れていたら捨てて通常運転に戻す
# ＝クールダウンの誤動作で無人ループが永久に止まる方が、多少重いより悪い。
#
# ★daily（定時の強制起動）も冷却を尊重する（Codex🔴1）：当初は「1日1回だから増幅しない」として迂回させたが、
#   「01:36に反応tickが起動→02:01タイムアウト→ロック待ちの02:00 daily が即起動」で今日の事故がそのまま
#   再現する。ただし単純にスキップすると日次解析を失うので、見送った daily は .daily-due-<label> に印を残し、
#   冷却明けの normal tick が一度だけ肩代わりする（下の dispatch 参照）。
# ★タイムアウト以外の異常終了にも冷却をかける（Codex🔴4）：「24分走って exit 1」を繰り返せば負荷は同じ。
COOLDOWN_1ST=1800     # 30分（★提案既定値）
COOLDOWN_NTH=21600    # 6時間（★提案既定値）
COOLDOWN_RESET=86400  # 前回の冷却明けからこれ以上経っていれば「連続」とみなさず1回目に戻す（★提案既定値）

# 「claude が仕事を始める前に落ちた」を、文言に頼らず見分けるための境目。
#
# ⚠️ 2026-08-20、最初は「60秒未満なら異常」だけで出して**その晩に誤報を出した**。
#    /memo-intake が「本日のメモは0件」を正しく確認して 43秒で正常終了したのを異常として
#    社長へ通知した（ts 1787234443）。「正常なサイクルは必ず分単位かかる」という前提が
#    実データで誤りだった＝検証せずに書いた。狼少年になれば通知そのものが無価値になる。
#
# 実測（tick.log から集計・2026-08-20）:
#   認証切れ 3回     … 4〜6秒 /  200〜202バイト / 2行
#   正常・入力0件    …   43秒 /    1,342バイト / 22行   ← これを鳴らしてしまった
#   正常・通常17回   … 60秒〜 / 1,606バイト以上
# 時間だけでは 6秒と43秒が近すぎる。**出力量（＝仕事の形跡）のほうが差がはっきりしている**。
# そこで「速すぎる」と「何も書いていない」の**両方が揃ったときだけ**鳴らす（片方では鳴らさない）。
QUICK_SEC=30      # 認証切れ最大6秒／正常最小43秒 の間。どちらからも5倍以上の余裕
QUICK_BYTES=600   # 認証切れ最大202B／正常最小1342B の間。どちらからも2倍以上の余裕

# ★「長時間かけて何も出力しない」も異常（2026-08-25 実測で追加）★
#   8/24・8/25 の定時の朝礼は、claude が**1行も出力せずに25分の制限時間まで居座って**いた。
#   速すぎる判定（上の QUICK_*）は形が逆なので捕まえられず、しかも当時は fetch のログが
#   同じファイルに混ざって「5,278バイト書いた」ように見えていた＝二重に見逃していた。
#   完走・タイムアウトのどちらでも、**出力がこれ未満なら仕事をしていない**とみなす。
SILENT_SEC=300     # 5分以上かけて
SILENT_BYTES=200   # 200バイト未満しか出していない（認証切れの回でも202B出ている）

# ★★ 出力量だけで測ってはいけない（2026-08-27 社長報告で判明・誤報13/13）★★
#   comms は **わざと何も出力しない**よう設計されている（rules/modes/comms.md＝クライアント名が
#   tick.log に残るのを防ぐため「標準出力にも出さない・最終報告は件数のみの固定形式1行」）。
#   その1行は 45〜66バイト＝SILENT_BYTES=200 に必ず引っかかる。**機密のための「黙る」を
#   故障として通報していた**。導入から3日で鳴った13件は全部これで、本物は1件も無い。
#   → モードが「完了しました」の署名を持つなら、**量ではなく署名の有無**で判定する。
#     署名があれば量が少なくても正常。署名を持つモードで署名が無ければ量が多くても未完了。
done_signature() {   # done_signature <label> → そのモードが完了時に必ず出す文字列（無ければ空）
  case "${1%%:*}" in
    comms) printf 'comms done:' ;;
    overseer-followup) printf 'followup done:' ;;
    *)     printf '' ;;
  esac
}

# 実行が「仕事を始める前に落ちた」形かどうか。テストから直接呼べるように関数にしてある
# （閾値やコードの文字列を grep するだけのテストでは、判定そのものが壊れても気づけない）。
# 「長くかかったのに何も出していない」形。完走・タイムアウトのどちらでも使う。
run_looks_silent() {   # run_looks_silent <経過秒> <claude出力バイト数> [署名 1=あり/0=無い/空=モードが署名を持たない]
  local sec="${1-}" bytes="${2-}" signed="${3-}"
  [[ "$sec" =~ ^[0-9]+$ ]] || return 1
  [[ "$bytes" =~ ^[0-9]+$ ]] || return 1
  # 完了署名が出ている＝量にかかわらず仕事を終えている（comms の 45〜66バイトはこれ）
  [ "$signed" = "1" ] && return 1
  # 署名を持つモードなのに署名が無い＝量が多くても終わっていない（量で見るより厳しい）
  if [ "$signed" = "0" ]; then
    [ "$sec" -ge "$SILENT_SEC" ]
    return
  fi
  # 署名を持たないモードは従来どおり量で見る
  [ "$sec" -ge "$SILENT_SEC" ] && [ "$bytes" -lt "$SILENT_BYTES" ]
}

# ★ タイムアウトした実行が「途中まで進んでいた」のかを、成果物の更新で測る（2026-08-27）★
#   `claude -p` は**終わるまで標準出力に1バイトも書かない**（同日 30秒サンプリングで実測＝
#   5/10/15/20/25/30秒すべて0バイト）。つまり打ち切られた実行は**必ず0バイト**になり、
#   出力量からは進捗を何も読み取れない。「0バイト＝そもそも何も出していない」と伝えていたのは
#   常に誤りだった（実際 8/27 のタイムアウト4本は全部、台帳・掲示板を更新してから切られていた）。
work_touched() {   # work_touched <基準ファイル> → 実行中に更新された成果物の件数（最大50で打ち切り）
  [ -e "${1-}" ] || { printf 0; return; }
  find "$PROJ/data" "$PROJ/site" -type f -newer "$1" \
       ! -name '*.log' ! -name '*.lock' ! -name '.*' 2>/dev/null | head -50 | wc -l | tr -d ' '
}

run_looks_broken() {   # run_looks_broken <経過秒> <claude出力バイト数>
  # ⚠️ ${1:-0} と書いてはいけない：値が取れなかったとき 0 に化けて「0秒・0バイト」＝
  #    必ず鳴る側に倒れる（2026-08-20 テストが検出）。空のまま下の数値検査で弾く。
  local sec="${1-}" bytes="${2-}"
  # 測れなかったときは鳴らさない（誤報より見逃しを選ぶ）。
  # ※この2行を外しても結果は同じ（空値なら [ "" -lt N ] が bash 側でエラーになり非0を返す）＝
  #   変異テストでは検知できない。意図の明示と、ログにエラーを吐かせないために残している。
  [[ "$sec" =~ ^[0-9]+$ ]] || return 1
  [[ "$bytes" =~ ^[0-9]+$ ]] || return 1
  [ "$sec" -lt "$QUICK_SEC" ] && [ "$bytes" -lt "$QUICK_BYTES" ]
}

# 待ち時間の決定はここ1箇所。cooldown_set（実際の待ち）と cooldown_note（通知文）が同じ分岐を
# 各自に持つと、片方だけ直したとき「30分待つのに6時間と通知する」ような食い違いが静かに生まれる。
cooldown_wait_for() { [ "${1:-1}" -ge 2 ] && echo "$COOLDOWN_NTH" || echo "$COOLDOWN_1ST"; }
cooldown_file()   { printf '%s/data/overseer/.cooldown-%s'   "$PROJ" "${1//[^a-zA-Z0-9]/_}"; }

# 状態ファイルの書き込みはここ1箇所（設定・丸め直し・hold の3箇所が同じことをしていた）。
# 直接上書きすると途中終了で空ファイル化し、次回「冷却なし」に化けるため必ず tmp→mv で置き換える。
# 散らばったまま片方だけ直すと、そこだけ非原子的に戻る。
cooldown_write() {   # ラベル / 連続回数 / 解除時刻(epoch)
  local f; f=$(cooldown_file "$1")
  if ! { printf '%s %s\n' "$2" "$3" >"$f.tmp" && mv -f "$f.tmp" "$f"; } 2>/dev/null; then
    rm -f "$f.tmp" 2>/dev/null || true
    return 1
  fi
}
daily_due_file()  { printf '%s/data/overseer/.daily-due-%s'  "$PROJ" "${1//[^a-zA-Z0-9]/_}"; }
# 実行中の印（Codex🔴6）：クールダウンは「終了後」にしか書けないため、監督している側（この
# スクリプトの bash 自体・timeout・パイプライン）が OOM で殺されたり VPS が落ちたりすると、
# 何も記録されないまま次の tick が即再実行できてしまう。起動の【前】に印を置き、メインロックを
# 取れたのに印が残っていたら「前回は最後まで走れなかった」と判断する（ロックがある以上、
# 他の tick が実行中という可能性はない）。印を書けないときは起動しない＝fail-closed。
inflight_file()   { printf '%s/data/overseer/.inflight-%s'   "$PROJ" "${1//[^a-zA-Z0-9]/_}"; }

# 残り秒を返す（0＝待ち不要）。壊れたファイルは削除して0＝止めっぱなしにしない
cooldown_remain() {
  local f count until now_s max
  f=$(cooldown_file "$1")
  [ -f "$f" ] || { echo 0; return 0; }
  read -r count until <"$f" 2>/dev/null || true
  if ! [[ "${until:-}" =~ ^[0-9]+$ ]]; then
    rm -f "$f" 2>/dev/null || true
    echo 0; return 0
  fi
  now_s=$(date +%s)
  # 解除時刻が上限を超えて未来＝値の破損かシステム時刻の巻き戻り。捨てると即再実行、信じると長期停止に
  # なるため、6時間へ丸めて記録し直す（Codex🔴7）。どちらの事故にも倒れない側に寄せる。
  max=$((COOLDOWN_NTH + 600))
  if [ $((until - now_s)) -gt "$max" ]; then
    [[ "${count:-}" =~ ^[0-9]+$ ]] || count=2
    until=$((now_s + COOLDOWN_NTH))
    cooldown_write "$1" "$count" "$until" || true
    echo "$(now) [warn] $1 のクールダウン解除時刻が異常（上限超え）＝6時間に丸めました" >>"$LOG"
  fi
  if [ "$now_s" -ge "$until" ]; then echo 0; else echo $((until - now_s)); fi
}

# 異常終了（タイムアウト・OOM・その他）のときに呼ぶ＝連続回数を1つ進めて次回まで待たせる。
# 標準出力に連続回数（通知文で使う）。$LOG への出力は標準出力を汚さないよう必ずリダイレクトする。
cooldown_set() {
  local f count prev_until until wait_s now_s
  f=$(cooldown_file "$1")
  count=""; prev_until=""
  [ -f "$f" ] && read -r count prev_until <"$f" 2>/dev/null || true
  [[ "${count:-}" =~ ^[0-9]+$ ]] || count=0
  now_s=$(date +%s)
  # 前回の冷却明けから十分に間が空いていれば「連続」ではない＝1回目に戻す（Codex🟡8）。
  # これが無いと、1か月前の1回目を引きずって次の1回目が6時間停止になる。
  if [[ "${prev_until:-}" =~ ^[0-9]+$ ]] && [ $((now_s - prev_until)) -gt "$COOLDOWN_RESET" ]; then
    count=0
  fi
  count=$((count + 1))
  wait_s=$(cooldown_wait_for "$count")
  until=$((now_s + wait_s))
  if ! cooldown_write "$1" "$count" "$until"; then
    echo "$(now) [warn] クールダウンの記録に失敗＝$1 は次の tick で即再実行されます" >>"$LOG"
  fi
  echo "$count"
}

# 削除失敗を黙殺しない（Codex🟡10）＝残ると次の失敗が不当に「連続2回目」になる
# 原因がこちらに無い（待っても直らないが、毎分叩いても無駄）ときに、連続回数を進めずに冷ます。
# クレジット切れがこれ＝失敗回数として数えて6時間ロックすると、補充後も長く止まったままになる。
cooldown_hold() {
  # 連続回数 0 で書く＝次に本当の失敗が起きたとき 0+1=1 回目からやり直す
  cooldown_write "$1" 0 "$(( $(date +%s) + ${2:-$COOLDOWN_1ST} ))" \
    || echo "$(now) [warn] $1 の冷却を記録できませんでした" >>"$LOG"
}

cooldown_clear() {
  local f; f=$(cooldown_file "$1")
  [ -e "$f" ] || return 0
  rm -f "$f" 2>/dev/null && return 0
  echo "$(now) [warn] $1 のクールダウン解除に失敗＝次の失敗が連続扱いになります（$f）" >>"$LOG"
  return 1
}

# 通知文で使う待ち時間の表記（待ち時間そのものは cooldown_wait_for が正＝定義を二重に持たない）
cooldown_note() {
  local w; w=$(cooldown_wait_for "${1:-1}")
  [ "$w" -ge 3600 ] && printf '%d時間' "$((w / 3600))" || printf '%d分' "$((w / 60))"
}

# 冷却を1つ進め、通知文に添える一文を返す。失敗の種類ごとに同じ組み立てを書き写すと、
# ある経路だけ「冷やしたのに通知に書き忘れる／通知したのに冷やしていない」がすり抜ける。
# ★状態を進める副作用がある＝1回の失敗につき1回だけ呼ぶこと（表示用の関数ではない）。
cooldown_apply() {
  local n; n=$(cooldown_set "$1")
  printf '連続%d回目＝%s冷ましてから再挑戦します' "$n" "$(cooldown_note "$n")"
}

# --- 反応起動の対象を数える（2026-07-31 社長承認）---
# 従来は「自分宛の未読が1通でもあれば起動」＝中身を見ずに鳴る呼び鈴だった。実際 07-31 は開発
# エージェントからの受領確認（type=ack「了解しました」）2通で25分のフル解析が2本走り、サーバが
# 50分間高負荷になって OOM が2回起きた。全期間の実績でも、解析ループ宛の便の約2/3は
# report/ack/fyi＝「本番はもう直っている」「受け取りました」の事後連絡で、待っている人がいない。
#
# 判断軸は「社長が待っているか」の一点にする（社長の指示 2026-07-31）：
#   ・社長からの便 → 反応tickで即起動（従来どおりフルに動く。仕事は削らない）
#   ・それ以外     → 起動しない。定時（daily）の解析でまとめて処理する
# 起動しなかった便は消さず new/ に残るので、次の daily がそのまま拾う＝取りこぼさない。
#
# ★受領確認（type=ack）は宛先を問わず反応起動させない（Codex🟡13）：絞り込みを適用していない
#   エージェント（chat/partner/overseer/rally/konjaku）では、今も ack だけで25分の処理が起動しうる。
#   ack は定義上「受け取りました」で、応答も分析も要らない。ただし社長からの便は type によらず
#   起動対象に残す＝取りこぼす側でなく余分に起動する側へ倒す。
# 数えるだけの純粋な関数にしてあるのは、この判定を単体でテストできるようにするため。
#
# ★JSON は grep でなく実際にパースする（Codex🔴2）：grep だと (a)`"to" : "x"`（コロン前の空白）や
#   タブ・改行での整形を取りこぼし、(b)本文に `"from": "president"` という文字列が含まれるだけで
#   社長便と誤認する。実際 07-31 は dispatch が pending=1 で起動したのにエージェント本人は
#   「実ファイル0件」と記録しており、数え方が食い違っていた。python3 で1tickに1回だけ全便を読み、
#   「宛先 送り主 種別 パス」のタブ区切り索引にしてから awk で引く（プロセスは毎分1つ・誤認ゼロ）。
#   壊れた／書き込み途中の JSON は件数だけ数えて通知する＝黙って無視しない。
MAILBOX_INDEX="$PROJ/data/overseer/.mailbox-index"
MAILBOX_INVALID=0

build_mailbox_index() {
  local out rc
  out=$("$PY" - "$MAILBOX_NEW" <<'PYEOF'
import json, os, sys
d = sys.argv[1]
rows, bad = [], 0
try:
    names = sorted(os.listdir(d))
except OSError:
    sys.exit(3)
for n in names:
    if not n.endswith(".json"):
        continue
    p = os.path.join(d, n)
    if not os.path.isfile(p):
        continue
    if "\t" in p or "\n" in p:      # 索引の区切りを壊す名前は扱わない（無視でなく不正として数える）
        bad += 1
        continue
    try:
        with open(p, encoding="utf-8") as f:
            o = json.load(f)
        if not isinstance(o, dict):
            raise ValueError("not an object")
    except Exception:
        bad += 1                    # 書き込み途中・破損。宛先が読めない以上ここでは振り分けられない
        continue
    rows.append("\t".join(str(o.get(k, "")) for k in ("to", "from", "type")) + "\t" + p)
# 1行目は必ず不正件数。宛先名と衝突しない印にしてあるので、以降の awk では素通りする
print("#invalid\t%d\t\t" % bad)
sys.stdout.write("\n".join(rows) + ("\n" if rows else ""))
PYEOF
) ; rc=$?
  [ "$rc" -eq 0 ] || return 1       # 呼び出し側が MAILBOX_OK=0 にする（idle に化けさせない）
  if ! { printf '%s\n' "$out" >"$MAILBOX_INDEX.tmp" && mv -f "$MAILBOX_INDEX.tmp" "$MAILBOX_INDEX"; }; then
    rm -f "$MAILBOX_INDEX.tmp" 2>/dev/null || true
    return 1
  fi
  MAILBOX_INVALID=$(awk -F'\t' '$1=="#invalid" {print $2; exit}' "$MAILBOX_INDEX" 2>/dev/null)
  [[ "${MAILBOX_INVALID:-}" =~ ^[0-9]+$ ]] || MAILBOX_INVALID=0
  return 0
}

# 宛先 to の便すべて（件数表示用）
mailbox_all() { awk -F'\t' -v t="$1" '$1==t {print $4}' "$MAILBOX_INDEX" 2>/dev/null; }

# 反応起動の引き金になる便のパス（改行区切り）。無進捗の検知でも同じ集合を使う＝判定を食い違わせない
mailbox_triggers() {
  local to="$1" urgent_only="${2:-0}"
  if [ "$urgent_only" = "1" ]; then
    awk -F'\t' -v t="$to" '$1==t && $2=="president" {print $4}' "$MAILBOX_INDEX" 2>/dev/null
  else
    awk -F'\t' -v t="$to" '$1==t && ($3!="ack" || $2=="president") {print $4}' "$MAILBOX_INDEX" 2>/dev/null
  fi
}

# 返り値＝「起動対象の件数 待機に回した件数」（スペース区切り1行）
count_pending() {
  local to="$1" urgent_only="${2:-0}" n u
  n=$(mailbox_all "$to" | grep -c '[^[:space:]]')
  u=$(mailbox_triggers "$to" "$urgent_only" | grep -c '[^[:space:]]')
  printf '%s %s\n' "$u" "$((n - u))"
}


# --- 振り分け：宛先 mailbox に未読があれば（または daily で強制されていれば）当該モードを起動 ---
# 引数：表示ラベル / スラッシュコマンド / mailbox 宛先(to) / [社長便だけで起動するか(1)]
#       → 行った action 文字列を ACTIONS に積む
declare -a ACTIONS=()
dispatch() {
  local label="$1" slash="$2" to="$3" urgent_only="${4:-0}"
  local pending defer force action rc
  local cadence_bypass=0   # ペース外なのに未読があって起動した日＝完走後の検査を全未読に切り替える
  # daily（強制）モードでは強制対象だけ動かす。他エージェントの pending 処理は反応tickに任せ、
  # daily の保持時間を最短にして取りこぼし／横入りを防ぐ（Codex指摘：daily中に全dispatchが走る問題）。
  if [ "$MODE" = "daily" ] && [ "$FORCE_AGENT" != "$to" ]; then
    ACTIONS+=("$label:-:skip(daily)")
    return 0
  fi
  # new/ が健全な時だけ数える。find なので glob 非展開や空ディレクトリでも誤検知しない
  defer=0
  if [ "$MAILBOX_OK" -eq 1 ]; then
    read -r pending defer <<<"$(count_pending "$to" "$urgent_only")"
  else
    pending=0
  fi
  [[ "${pending:-}" =~ ^[0-9]+$ ]] || pending=0
  [[ "${defer:-}"   =~ ^[0-9]+$ ]] || defer=0
  force=0; [ "$FORCE_AGENT" = "$to" ] && force=1
  action="idle"
  # --- 解析ペースのゲート（2026-09-01 社長決定・同日 Codexレビュー反映）-------------
  # 契機＝実装（開発）は「業務の合間に1案件おおむね週1回」で動いており、毎日6サイトを解析しても
  # 消化されない＝在庫が増えるだけで前に進まず、費用だけかかる（週42回の起動・そのうち25回が時間切れ）。
  # 頻度は案件ごとに data/hp-loop/config.md の「解析ペース」表で設定し、対象外の日は
  # **claude を起動せずに終わる＝トークン消費ゼロ**（crontab は毎日のまま＝ペースの正を1箇所に保つ）。
  #
  # ★ここに置く理由：この下の due_file（冷却で見送った daily の肩代わり）より前に判定する。
  #   肩代わりは「走ると既に決まった実行」の再試行なので、ペースに二重に掛けない。
  # ★判定は **1回だけ呼んで $? を保存する**（Codex🔴 2026-09-01）。`! cmd` で真偽だけ見る書き方は
  #   exit 1（ペース外）と exit 2（設定破損・未登録）を同じ「真」に潰してしまい、**未読がある間は
  #   設定破損を fail() せず「ペース外」と誤記したまま fail-open する**＝黙って壊れる経路そのものだった。
  # ★判定不能（exit 2 以上）は **起動する**（fail-open）＋ failures へ記録。
  #   設定ミスで解析が黙って止まる方が、余分に1回走るより危険（この repo の事故はほぼ全部その形）。
  # ★基準日は shell 側から --date で渡す＝python の date.today() との基準ズレを構造的に無くす。
  if [ "$force" -eq 1 ] && [[ "$to" == hp-loop-* ]]; then
    local due_rc
    "$PY" "$PROJ/bin/hp-loop-due.py" "${to#hp-loop-}" --date "$(date +%F)" -q >/dev/null 2>&1
    due_rc=$?
    if [ "$due_rc" -ge 2 ]; then
      fail "$label-cadence-unreadable"
      echo "$(now) [warn] $label の解析ペースを判定できませんでした（exit=$due_rc）＝安全側に倒して起動します" >>"$LOG"
    elif [ "$due_rc" -eq 1 ]; then
      # 「新着」は pending（社長便）だけでなく defer（実装担当の報告等）も含める。
      # これらのレーンは urgent_only=1＝社長便しか *反応起動* しない設計なので、実装報告は
      # pending でなく defer に入る。ペースのゲートで defer を見落とすと、実装が本番に入った日に
      # 効果検証が最大3日遅れる（＝このゲートを入れた目的そのものと矛盾する）。
      if [ "$((pending + defer))" -eq 0 ]; then
        force=0
        action="skip(ペース外)"
        echo "$(now) [cadence] $label は今日は解析日ではありません（data/hp-loop/config.md の解析ペース表）＝起動しません" >>"$LOG"
        ACTIONS+=("$label:$pending:$action")
        return 0
      fi
      # ペース外なのに未読があるので走る日。**理由を必ず残す**（下の action 上書きも抑止する）。
      # 未読が処理されないまま溜まり続けると毎日走る状態へ戻るが、その場合は
      # cadence_bypass=1 が完走後の無進捗検査を「全未読」に切り替えるので、警報が鳴る（Codex🔴1）。
      cadence_bypass=1
      action="daily(新着$((pending + defer)))"
      echo "$(now) [cadence] $label は今日はペース外ですが未読 $((pending + defer)) 件のため起動します" >>"$LOG"
    fi
  fi
  # ---------------------------------------------------------------------------
  # 冷却で見送った daily の後追い（上部の定義参照）。冷却が明けた最初の normal tick が一度だけ肩代わりする。
  # 印が今日のものでなければ捨てる＝その日の daily cron が自分で来るので、古い借金を溜め込まない。
  local due_file; due_file=$(daily_due_file "$label")
  if [ "$force" -eq 0 ] && [ -f "$due_file" ]; then
    if [ "$(cat "$due_file" 2>/dev/null)" != "$(date +%F)" ]; then
      rm -f "$due_file" 2>/dev/null || true
    elif [ "$(cooldown_remain "$label")" -eq 0 ]; then
      force=1
      echo "$(now) [daily-due] $label ＝冷却で見送った定時実行を肩代わりします" >>"$LOG"
    fi
  fi
  if [ "$pending" -gt 0 ] || [ "$force" -eq 1 ]; then
    # 直前が異常終了していたら、冷ます時間を置いてから再挑戦する（上部の定義参照）。
    # pending は消費せず残す＝待つだけで、仕事そのものは取りこぼさない。
    local cd_left; cd_left=$(cooldown_remain "$label")
    if [ "$cd_left" -gt 0 ]; then
      local cd_min=$(( (cd_left + 59) / 60 ))   # 切り上げ。表示とログで同じ値を使う
      action="cooldown(${cd_min}分)"
      # daily は「後で必ずやる」印を残してから見送る＝その日の解析を落とさない（Codex🔴1）
      if [ "$force" -eq 1 ]; then
        action="$action(daily順延)"
        printf '%s\n' "$(date +%F)" >"$due_file" 2>/dev/null \
          || echo "$(now) [warn] $label の daily順延の記録に失敗＝今日の定時実行が落ちます" >>"$LOG"
      fi
      echo "$(now) [cooldown] $label は直前が異常終了＝あと ${cd_min}分 待ってから再挑戦します（pending=$pending・仕事は消していません）" >>"$LOG"
      ACTIONS+=("$label:$pending:$action")
      return 0
    fi
    # ゲートが既に理由を書いていれば（daily(新着N)）上書きしない＝heartbeat に理由が残る（Codex🔴 2026-09-01）
    if [ "$action" = "idle" ]; then
      [ "$force" -eq 1 ] && action="daily" || action="handle($pending)"
    fi
    # 前回の実行が「終了処理まで到達できずに消えた」痕跡（上部の定義参照）
    local inflight; inflight=$(inflight_file "$label")
    if [ -f "$inflight" ]; then
      rm -f "$inflight" 2>/dev/null || true
      fail "$label-died"; action="$action(DIED)"
      alert "ヘッドレス $label は前回、終了処理まで到達せずに消えていました（監督プロセスごと OOM で殺された・強制終了・再起動などの可能性）。$(cooldown_apply "$label")。"
      ACTIONS+=("$label:$pending:$action")
      return 0
    fi
    if ! printf '%s %s\n' "$$" "$(now)" >"$inflight" 2>/dev/null; then
      # 状態を保存できないまま重い処理を始めると、失敗しても記録が残らず毎分再実行になる
      fail "$label-inflight-write"; action="$action(NOSTATE)"
      alert "ヘッドレス $label の実行中マーカーを書けませんでした（$inflight）。記録できない状態で重い処理は始めないため、今回は起動を見送ります。"
      ACTIONS+=("$label:$pending:$action")
      return 0
    fi
    # 起動の引き金になった便を控えておく＝完走後に1件も減っていなければ「無進捗」として冷やす（Codex🔴5）。
    # これが無いと、exit 0 で返しつつ受信箱を処理しないループが毎分25分ジョブを起動し続ける。
    # ★ペース外を未読で押し切って起動した日は、検査対象を **全未読** にする（Codex🔴 2026-09-01）。
    #   これらのレーンは urgent_only=1＝triggers に社長便しか入らないため、defer だけで起動した回は
    #   trig_before が空になり、下の無進捗検査が丸ごとスキップされる（progressed=1 のまま）。
    #   その結果「報告を処理しないまま正常終了」が毎日続いても警報が鳴らない＝ゲートを入れた効果が
    #   黙って消え、日次運転に戻る。起動の理由と検査の対象は同じ集合でなければならない。
    local trig_before
    if [ "$cadence_bypass" -eq 1 ]; then
      trig_before=$(mailbox_all "$to")
    else
      trig_before=$(mailbox_triggers "$to" "$urgent_only")
    fi
    # 制限時間は全エージェント25分（社長合意 2026-07-24・15分→25分に統一）。
    # 契機＝07-24 朝礼が15分タイムアウトで黙って落ちた件。台帳/掲示板を読む重いセッションは
    # どのエージェントでも起こり得るため、朝礼だけの延長でなく一律に。暴走時も --kill-after で
    # 25分で確実に止まる。反応tickは前回実行中スキップのため、重い実行中の新着処理は最大25分待ち。
    local tmo=1500
    # hp-loop だけ40分（2026-09-01 社長承認）。契機＝7日で25回が25分の時間切れで殺されていた
    # （hp-loop 42回中の約6割）。時間切れは「使い切ってから殺される」＝最も高い形の消費で、
    # しかも仕事が途中。解析ペースを3日に1回へ落として1日6本→2本になり時間枠に余裕ができたため、
    # 1本あたりを延ばす。他モード（partner/comms 等）は25分のまま＝上限を上げた分だけ費用も増えるので、
    # 実際に時間切れが多いレーンだけに当てる。
    [[ "$to" == hp-loop-* ]] && tmo=2400
    echo "$(now) [run] claude -p $slash 起動（label=$label pending=$pending force=$force timeout=${tmo}s）" >>"$LOG"
    # --kill-after：SIGTERM を無視されても30秒後に SIGKILL（子プロセス残留を始末＝Codex🔴4）
    # MYAGENT_UNATTENDED=1：無人実行の目印。PreToolUse フック（guard-unattended-edits.py）が
    # この時だけ社長ゲート対象ファイル（SYSTEM.md・CLAUDE.md・ルール/コマンド/設定）への
    # Edit/Write を拒否する＝acceptEdits でも勝手に書けない（2026-06-26 地図自動編集の再発防止）。
    # 出力は「» 」接頭辞つきで記録：制御マーカー（[run]/[tick]等の行頭タイムスタンプ行）を
    # このスクリプトだけが書ける形にし、claude出力による状態偽装を防ぐ（Codex🔴 2026-07-17）
    # MYAGENT_AGENT：エージェント別の追加制限用（comms＝外部入力を読むため書き込み先を
    # data/comms/・site/comms/ に限定し外部送信系 Bash を拒否＝2026-07-28 Codexレビュー反映）
    # choom -n 800：OOM時にカーネルがこの claude（と子孫）を優先的に殺す＝社長の tmux を守る（上部の定義参照）
    # 実行前後の oom_kill 差分で「タイムアウトの137」と「OOM で殺された137」を見分ける（Codex🟡）。
    # choom -n 800 を付けた結果、この claude は OOM の第一候補になった＝137=OOM の経路が現実的になり、
    # 素朴に 137=タイムアウトと決め打つと「25分でタイムアウト」と誤報して原因調査を誤らせる。
    local oom_pre oom_post log_off started elapsed
    oom_pre=$(oom_kill_count)
    # 壁時計だと実行中の時刻補正で経過が負になり、長い正常処理まで「速すぎる」と誤判定する。
    # /proc/uptime は単調増加。無い環境では壁時計に落とす。
    started=$(mono_sec)
    log_off=$(stat -c%s "$LOG" 2>/dev/null || echo 0)   # この実行が書いた分だけを後で読むための目印
    # ★claude の出力は**いったん専用ファイルへ**捕まえる（2026-08-25）。
    #   取り込み(fetch)をメインロックの外へ出したため、claude の実行中に fetch が同じ $LOG へ
    #   並行して書き込む。すると「この実行が書いた分」に fetch のログが混ざり、
    #   **claude が1行も出していないのに 5,278バイト書いたように見える**（8/24・8/25 の朝礼で実際に発生）。
    #   仕事の形跡を出力量で測る判定が、他人のログで水増しされていた。
    local ctmp; ctmp=$(mktemp "${TMPDIR:-/tmp}/agent-tick-out.XXXXXX")
    # 進捗を測る基準時刻。この後に更新された成果物＝この実行が進めた分
    local wstamp; wstamp=$(mktemp "${TMPDIR:-/tmp}/agent-tick-stamp.XXXXXX")
    # モデル指定（agent_model が空なら --model を付けない＝既定モデル）
    local -a model_args=(); local _m; _m=$(agent_model "$label")
    [ -n "$_m" ] && model_args=(--model "$_m")
    [ -n "$_m" ] && echo "$(now) [run] model=$_m （label=$label）" >>"$LOG"
    MYAGENT_UNATTENDED=1 MYAGENT_AGENT="$to" timeout --kill-after=30s "${tmo}s" "${CHOOM[@]}" "$CLAUDE" -p "$slash" --permission-mode acceptEdits "${model_args[@]}" >"$ctmp" 2>&1
    # ログ側（sed >>$LOG）の失敗も拾う（Codex🟡11）＝ログが書けない状況ではクールダウンの記録も
    # 書けない可能性が高く、この安全機構そのものが効かなくなる。ログに書けないので Slack で鳴らす。
    rc=$?
    elapsed=$(( $(mono_sec) - started ))
    # claude 自身の出力量（fetch のログは混ざらない）
    local out_bytes; out_bytes=$(stat -c%s "$ctmp" 2>/dev/null || echo 0)
    # 完了署名の有無（署名を持たないモードは空＝従来どおり量で見る）
    local sig signed=""; sig=$(done_signature "$label")
    if [ -n "$sig" ]; then
      if grep -qF -- "$sig" "$ctmp" 2>/dev/null; then signed=1; else signed=0; fi
    fi
    # この実行中に更新された成果物の件数（タイムアウト時の「進んでいたか」の判断材料）
    local touched; touched=$(work_touched "$wstamp")
    rm -f "$wstamp" 2>/dev/null || true
    # 記録へ流す（「» 」接頭辞つき＝claude 出力による制御マーカーの偽装を防ぐ）
    local -a pipe_rc
    sed 's/^/» /' "$ctmp" >>"$LOG"; pipe_rc=(0 $?)
    rm -f "$ctmp" 2>/dev/null || true
    rm -f "$inflight" 2>/dev/null || true   # ここまで来た＝終了処理に到達した（結果の良し悪しは以降で判定）
    # --- サイクル末：このエージェントの成果物をコミットする（O-040・2026-08-17 社長判断）---
    # 無人ループはコミット権を持たず、成果物が git 外に溜まり続けていた（最大146件・最古47日）。
    # **claude に叩かせず、ここシェルから呼ぶ**＝許可リスト4形の片形欠けによる無言停止を
    # 原理的に避ける（[[reference_allowlist-bash-prefix-gap]]＝実害5日の前例）。LLM が忘れることもない。
    # rc に関わらず実行する＝タイムアウトした回でも「書けたところまで」を保存する方が損失が小さい。
    # 失敗しても tick は落とさない（次サイクルで再試行される）。対象パスは agent-commit.sh が
    # precommit-guard.py --paths-for から引く＝許可パスの表は1箇所だけ。
    if [ -x "$PROJ/bin/agent-commit.sh" ]; then
      "$PROJ/bin/agent-commit.sh" "$to" 2>&1 | sed 's/^/» /' >>"$LOG" || true
    fi
    if [ "${pipe_rc[1]:-0}" -ne 0 ]; then
      fail "$label-logwrite"
      alert "ヘッドレス $label の実行ログを記録できませんでした（ディスク満杯・権限などの可能性）。クールダウン等の状態も書けない恐れがあります。"
    fi
    # --- クレジット切れの判定（2026-08-03 社長承認）---
    # 契機＝08-03、社長が partner へ投函した2通に半日返事が返らなかった。原因は claude 側の
    # クレジット枯渇で、この場合 claude は「エラー」ではなく exit 0 を返し、案内を1行出して4秒で終わる。
    # つまり無進捗として検知はできたが、通知文が「便が処理されていません」だったため
    # 社長には原因が分からず、そのうえ連続2回目として6時間ロックされていた。
    #   ・原因をそのまま通知に出す（ログには出ていたのに伝えていなかった＝静かに壊れるのと同じ）
    #   ・連続回数に数えない（こちらの不具合ではない。補充後に長く止まったままにしない）
    #   ・ただし毎分叩いても無駄なので30分だけ冷ます＝補充されれば30分以内に自力で復帰する
    if grep -qiE "out of usage credits|/usage-credits|usage limit reached|reached your usage limit" \
         <(tail -c "+$((log_off + 1))" "$LOG" 2>/dev/null); then
      fail "$label-nocredit"; action="$action(NOCREDIT)"
      cooldown_hold "$label" "$COOLDOWN_1ST"
      alert "ヘッドレス $label が実行できません＝**クレジットが尽きています**（claude が案内だけ出して終了）。補充するまで無人処理は動きません。仕事は消していません（未処理 $pending 件は残置）。$((COOLDOWN_1ST / 60))分おきに自動で再挑戦するので、補充すれば自然に再開します。" \
        "$PROJ/data/overseer/.last-alert-nocredit"
      [ "$to" = "partner" ] && partner_alert "クレジットが尽きているため朝礼・返信ができません。補充をお願いします（お預かりした用件は消えていません）。"
      ACTIONS+=("$label:$pending:$action")
      return 0
    fi
    # --- 認証切れの判定（2026-08-20 社長承認）---
    # 契機＝08-19 20:10〜08-20 10:10 の約14時間、claude の OAuth が失効して**全ループが全滅**した。
    # ところが claude は exit 0 で終わるため rc では分からず、上のクレジット判定は文言が違って
    # 素通りし、朝礼のような定時実行は「処理すべき便が0」なので無進捗判定も効かない
    # ＝**14時間 status=ok を出し続け、社長には一度も通知されなかった**（08-03 のクレジット切れと同型の再発）。
    #   ・クレジット切れと違い**自然回復しない**＝社長が再ログインするまで動かない。だから
    #     「補充を待つ」ではなく「あなたの操作が要ります」と伝える。
    #   ・連続回数に数えない（こちらの不具合ではない）。冷却だけ入れて、再ログインされれば自力で復帰する。
    #   ・通知は claude を通さない（alert は Slack の Bot トークンを使う）＝認証が死んでいても届く。
    #   ・**行頭に固定する**：ログ行は「» 」接頭辞つきで記録される。固定しないと、統括が
    #     「認証が切れていました」と報告を書いただけで誤検知する（その本文もログに載るため）。
    if grep -qiE "^» *(Failed to authenticate|OAuth session expired|Not logged in|Please run /login|Invalid API key)" \
         <(tail -c "+$((log_off + 1))" "$LOG" 2>/dev/null); then
      fail "$label-noauth"; action="$action(NOAUTH)"
      cooldown_hold "$label" "$COOLDOWN_1ST"
      alert "ヘッドレス $label が実行できません＝**claude の認証が切れています**（OAuth セッションの期限切れ）。**社長の再ログインが必要です**（VPS で \`claude\` を起動して認証）。クレジット切れと違い、待っていても直りません。仕事は消していません（未処理 $pending 件は残置）。再ログインされれば $((COOLDOWN_1ST / 60))分以内に自動で再開します。" \
        "$PROJ/data/overseer/.last-alert-noauth"
      [ "$to" = "partner" ] && partner_alert "claude の認証が切れているため朝礼を出せません。VPS で再ログインをお願いします（お預かりした用件は消えていません）。"
      ACTIONS+=("$label:$pending:$action")
      return 0
    fi
    if [ "$rc" -ne 0 ]; then
      oom_post=$(oom_kill_count)
      # タイムアウト以外の異常終了にも冷却をかける（Codex🔴4）＝「24分走って exit 1」の繰り返しも
      # タイムアウトと同じ負荷になる。ここで一度だけ進め、分岐は通知文の出し分けに専念する。
      local cd_msg; cd_msg=$(cooldown_apply "$label")
      if [ "$rc" -eq 137 ] && [[ "${oom_pre:-}" =~ ^[0-9]+$ ]] && [[ "${oom_post:-}" =~ ^[0-9]+$ ]] \
         && [ "$oom_post" -gt "$oom_pre" ]; then
        fail "$label-oomkill"; action="$action(OOMKILL)"
        alert "ヘッドレス $label がメモリ不足で強制終了されました（OOM kill・実行中に oom_kill が $((oom_post - oom_pre)) 件増加）。タイムアウトではありません。空きメモリ: $(mem_avail_mb)（$cd_msg）" \
          "$PROJ/data/overseer/.last-alert-oom"
        [ "$to" = "partner" ] && partner_alert "朝礼がメモリ不足で強制終了されました（OOM kill）。時間切れではなくメモリ側の問題です。"
      elif [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; then
        fail "$label-timeout"; action="$action(TIMEOUT${touched}f)"
        # ★出力量では進捗を測れない（claude -p は終わるまで1バイトも出さない＝打ち切られた実行は
        #   必ず0バイト）。代わりに**実行中に更新された成果物の件数**で「進んでいたか」を伝える。
        local prog_note
        if [ "$touched" -gt 0 ]; then
          prog_note="実行中に成果物が **${touched}件** 更新されています＝**途中までは進んでいました**（時間が足りていない側の問題）。"
        else
          prog_note="⚠️ 実行中に更新された成果物が**1件もありません**＝重くて終わらなかったのではなく、動き出せていない可能性があります。"
        fi
        alert "ヘッドレス $label が$((tmo/60))分でタイムアウトしました（pending=$pending force=$force）。${prog_note}$cd_msg（すぐ再実行すると同じ結果になり負荷だけ倍になるため）。"
        [ "$to" = "partner" ] && partner_alert "朝礼が制限時間（$((tmo/60))分）内に終わりませんでした（実行中の成果物の更新 ${touched}件）。"
      else
        fail "$label-fail($rc)"; action="$action(ERR$rc)"
        alert "ヘッドレス $label が異常終了しました（exit=$rc pending=$pending force=$force）。$cd_msg。設定・認証の誤りなら、間を置いても直りません＝ログをご確認ください。"
        [ "$to" = "partner" ] && partner_alert "朝礼が異常終了しました（終了コード $rc）。生存確認リンクとログをご確認ください。"
      fi
    else
      # 完走。ただし「起動の引き金になった便が1件も減っていない」＝無進捗なら冷やす（Codex🔴5）。
      # exit 0 を返しつつ受信箱を処理しないループは、毎分25分ジョブを起動し続ける最悪の形になる。
      local progressed=1
      if [ -n "$trig_before" ]; then
        progressed=0
        local tf
        while IFS= read -r tf; do
          [ -n "$tf" ] || continue
          [ -e "$tf" ] || { progressed=1; break; }
        done <<<"$trig_before"
      fi
      if [ "$progressed" -eq 0 ]; then
        fail "$label-noprogress"; action="$action(NOPROG)"
        alert "ヘッドレス $label は正常終了しましたが、起動の引き金になった便が1件も処理されていません（new/ に残ったまま＝このままだと次の tick で同じ処理が再起動します）。$(cooldown_apply "$label")。"
      elif run_looks_silent "$elapsed" "$out_bytes" "$signed"; then
        # 起動して長く居座ったのに、claude が何も出していない（2026-08-25 の朝礼で実在）。
        # 冷却はかける＝毎分この形を繰り返すと1回$70級の処理が空回りし続ける。
        fail "$label-silent"; action="$action(SILENT${elapsed}s/${out_bytes}B/${touched}f)"
        cooldown_hold "$label" "$COOLDOWN_1ST"
        alert "ヘッドレス $label が**${elapsed}秒 動いたのに完了の形跡がありません**（出力${out_bytes}バイト／実行中に更新された成果物 ${touched}件${sig:+／完了行「$sig」が出ていません}）。モードの中で止まっている可能性があります。ログをご確認ください: $LOG" \
          "$PROJ/data/overseer/.last-alert-silent-$label"
        [ "$to" = "partner" ] && partner_alert "朝礼が${elapsed}秒動いたのに何も出力していません（中身が空のまま終了）。"
      elif run_looks_broken "$elapsed" "$out_bytes"; then
        # --- 文言に頼らない見張り（2026-08-20 社長承認・同日 誤報を受けて作り直し）---
        # 認証切れは exit 0・数秒で終わるため rc でも無進捗でも捕まらなかった（08-19 の14時間の全滅）。
        # 文言判定だけだと**次に別の文言が来ればまた素通りする**ので、形そのものを見る層を置く。
        # 判定基準は run_looks_broken（上部）＝「速すぎる」かつ「何も書いていない」の両方。
        # 冷却はかけない（原因が分からないので止めるより回して様子を見る）。
        # スロットルは**ラベル別**＝あるループの通知が、別のループの本物の異常を握り潰さない。
        fail "$label-tooquick"; action="$action(QUICK${elapsed}s/${out_bytes}B)"
        alert "ヘッドレス $label が**${elapsed}秒・出力${out_bytes}バイトで終了しました**（正常終了扱いですが、仕事をした形跡がありません）。認証・設定・クレジットなど、claude が動き出す前に止まっている可能性があります。ログの該当箇所をご確認ください: $LOG" \
          "$PROJ/data/overseer/.last-alert-tooquick-$label"
      else
        # 一度こけただけの重い日を、以後ずっと引きずらない
        cooldown_clear "$label" || true
        rm -f "$due_file" 2>/dev/null || true   # 肩代わりした daily はここで完了扱い
      fi
    fi
  fi
  # 待機に回した便は「idle」に化けさせない＝定時待ちが何通あるかを毎tickの1行で見えるようにする
  [ "$defer" -gt 0 ] && [ "$action" = "idle" ] && action="defer($defer)"
  ACTIONS+=("$label:$pending:$action")
}

# --- 索引を作る。作れなければ受信箱を不健全として扱う＝「未読ゼロ」に化けさせない（Codex🔴3） ---
if [ "$MAILBOX_OK" -eq 1 ]; then
  if ! build_mailbox_index; then
    MAILBOX_OK=0
    fail "mailbox-index"
    alert "mailbox の索引を作成できませんでした（$MAILBOX_NEW）。今回の tick は受信処理をスキップします。"
  elif [ "$MAILBOX_INVALID" -gt 0 ]; then
    # 宛先が読めない便は誰にも振り分けられない＝黙って消えるのを防ぐため必ず鳴らす
    fail "mailbox-invalid($MAILBOX_INVALID)"
    alert "mailbox に読めない便が $MAILBOX_INVALID 件あります（JSON の破損か書き込み途中）。宛先が判定できないため、どのエージェントにも振り分けられていません。"
  fi
fi

# --- 2) 各エージェントを振り分け（会話→メモ→統括の順。pending か daily 強制のときだけ起動） ---
dispatch "chat"     "/chat"     "hanasaka-main"
# メモ窓口は2層（社長決定 2026-06-24）。どちらも mailbox to: memo を見るが役割が違う：
#  ・日中（反応tick=normal）：/memo-triage が新着メモを軽く点検し、曖昧点だけ #memo の当該メモの
#    スレッドへ確認→点検済みは memo-stock/ へ退避（new/ が空に戻り再起動・再質問しない）。notes は書かない。
#    → 「届いたその場で・社長が在席の日中に」確認して、ストックされる情報の質を上げる。小さな単位＝低トークン。
#  ・夜（daily memo）：/memo-intake が memo-stock/ の当日分をまとめて notes.html へ清書＋#memo に要約1本。
# normal 限定にして daily 実行中（overseer 等）に triage が誤起動しないようにする。
[ "$MODE" = "normal" ] && dispatch "memo-triage" "/memo-triage" "memo"
[ "$MODE" = "daily" ]  && dispatch "memo"        "/memo-intake" "memo"
dispatch "overseer" "/overseer" "overseer"
# 追跡tick（毎日・2026-11-15 社長ご承認「案A」）＝統括が出した指摘が入ったかだけを追う。
# 新しい綻びは探さない（それは週1の精密診断の仕事）。起動の可否は followup-tick.sh が
# overseer-followup.py check の終了コードで決めるので、やることが無い日は claude を起動しない。
dispatch "overseer-followup" "/overseer-followup" "overseer-followup"
# 経営パートナー（右腕）：社長が #partner に渡した情報（mailbox to: partner）を反応tickで取り込み
# その用件にスレッド返信する。毎朝の「朝礼ブリーフィング」は daily partner（07:00）で投稿する。
dispatch "partner"  "/partner"  "partner"
# HP分析ループはサイト別に独立（mailbox to: hp-loop-<site> 新着 or daily hp-loop-<site> 強制で起動）
# 第4引数の 1 ＝反応tickでは社長からの便だけで起動する（上の count_pending の注記を参照）。
# 開発からの report/ack/fyi は待機に回し、定時の解析でまとめて処理する＝本番はもう直っており急がない。
# 2026-10-18 HP解析は site-analyzer（Mac mini）へ移設＝myagent 側の hp-loop は止めた（社長ご了承）。
# 下の dispatch は戻せるように # で残す。blog-loop 系は移設していないので動かす。
# 2026-10-19 ycom（自社サイト）だけは myagent で回す（社長決定＝web-hanasaka の便を blog-loop-ycom と同じ受け口に揃える）。
# 2026-11-28 ycom のサイト解析も止めた（社長ご指示＝「移行先のサーバーで動いているので、こちらは止めて
#   大丈夫」）。10/19 の「ycom だけは myagent で回す」はサイト解析について取り下げ。
#   ★blog-loop／blog-write／blog-improve（ycom）は止めていない★＝下の dispatch はそのまま動かす。
#   あわせて crontab の `0 2 * * * … daily hp-loop-ycom` も外す（外さないと毎日「対象外」で空振りする）。
# dispatch "hp-loop:ycom"     "/hp-loop ycom"     "hp-loop-ycom"     1
# dispatch "hp-loop:yoshida"  "/hp-loop yoshida"  "hp-loop-yoshida"  1
# dispatch "hp-loop:fujisaka" "/hp-loop fujisaka" "hp-loop-fujisaka" 1
# dispatch "hp-loop:yokohawaii" "/hp-loop yokohawaii" "hp-loop-yokohawaii" 1
# dispatch "hp-loop:shigatoyota" "/hp-loop shigatoyota" "hp-loop-shigatoyota" 1
# rally / konjaku も他4サイトと揃えて urgent_only＝社長からの便だけで反応起動する
# （O-034・2026-09-27 社長ご決定／2026-10-11 適用）。
# 代償＝開発からの便は待機(defer)に回り、**その日の毎分の反応起動では走らなくなる**。
# ⚠️ ただし「解析日まで最大5日待つ」ではない（Codex🔴 2026-10-11 の指摘で実装を再確認）。
#    上の cadence ゲートは `pending + defer > 0` ならペース外でも起動するので、**翌日の
#    daily cron（最大およそ24時間後）で拾われる**。triage 便の「最大3日待ちます」も同じ誤り。
#    ＝止めた代償は「即時 → 翌日の定時」であって、ペース日数ぶんではない。
# 社長はこの代償をご承知のうえで止めることを選ばれた＝理由は「反応して動くこと自体ではなく、
# 便1通でフル解析 約25分が走ること」。軽い反応経路ができたら、ここは作り直す対象になる。
# 履歴：旧コメントの「月曜だけ＝最大7日」は 2026-08-15 の日次復帰で失効し、2026-09-01 の
# 解析ペース導入（3日）で「最大3日」に書き替え、2026-10-04 社長ご決定の5日化で現在の値になった。
# dispatch "hp-loop:rally"    "/hp-loop rally"    "hp-loop-rally"    1
# dispatch "hp-loop:konjaku"  "/hp-loop konjaku"  "hp-loop-konjaku"  1
# hikita は手動運転（cron 登録なし＝費用の関係・2026-08-19 社長決定）。起動は
# 手動 `agent-tick.sh daily hp-loop-hikita` か mailbox 便のみ。待機(defer)にすると
# 拾う定時が存在せず永久に眠るため、第4引数なし＝全便で起動する
# dispatch "hp-loop:hikita"   "/hp-loop hikita"   "hp-loop-hikita"
# ブログ：診断(blog-loop)→執筆/下書き投稿(blog-write)。HP解析とは別時刻の daily で回す（05:00/05:30）。
# blog-loop-ycom は web-hanasaka の事実回答等で反応tick起動もする。blog-write-ycom は daily強制専用キー（mailbox受信なし）。
dispatch "blog-loop:ycom"    "/blog-loop ycom"    "blog-loop-ycom"    1
dispatch "blog-write:ycom"   "/blog-write ycom"   "blog-write-ycom"
# 既存記事の改善（B）：元記事は触らず改善版を下書き複製で作る。新規(blog-write)とは別ループ・別時刻。
dispatch "blog-improve:ycom" "/blog-improve ycom" "blog-improve-ycom"
# Chatwork蒸留：daily強制専用キー（mailbox受信なし）。起動は bin/comms-tick.sh の新着ガード経由
# （2hおき 6-22時・前回蒸留以降の raw 新着ゼロなら claude を起動しない＝2026-07-27 社長合意）
dispatch "comms" "/comms" "comms"

# --- 3) ハートビート（毎回・Web可視・書き込み失敗も検知＝Codex🔴2） ---
HB_LINE="agent-tick alive: $(now) | mode=$MODE force=${FORCE_AGENT:-none} | ${ACTIONS[*]:-none} | status=$(status_str)"
mkdir -p "$(dirname "$HEARTBEAT_WEB")" 2>/dev/null
if ! { printf '%s\n' "$HB_LINE" >"$HEARTBEAT_WEB.tmp" && mv -f "$HEARTBEAT_WEB.tmp" "$HEARTBEAT_WEB"; }; then
  fail "heartbeat-write"
  alert "ハートビートの書き込みに失敗しました（$HEARTBEAT_WEB）。ディスク/権限を確認してください。"
fi

# --- ログ（heartbeat 失敗も反映した最終 status を記録） ---
echo "$(now) [tick] mode=$MODE force=${FORCE_AGENT:-none} | ${ACTIONS[*]:-none} | status=$(status_str)" >>"$LOG"
