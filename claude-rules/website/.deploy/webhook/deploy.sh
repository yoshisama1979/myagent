#!/bin/sh
# push された内容を、サーバーが自分で取りに行って公開フォルダへ反映する（自動デプロイの本体）。
# サーバーの「公開フォルダの外」に、設定ファイル site.conf と並べて置く。例：
#   /home/<user>/deploy/<site>/deploy.sh ・ site.conf
# このフォルダに、取得したリポジトリ・記録・バックアップも作る。
#
# 使い方：sh deploy.sh <コマンド>
#   check                 条件と設定を調べる（公開フォルダは変えない）
#   backup [--db FILE]    公開フォルダ全体のバックアップを取り、展開して戻せるかを確かめる
#   plan                  次に何が変わるかを見せる（公開フォルダは変えない）。確認番号が出る
#   accept <確認番号>     plan の内容を人が認めて反映する（初回と、止まったとき）。人の端末だけで動く
#   run                   自動の反映（GitHub からの通知・cron が呼ぶ）。accept が済むまでは動かない
#   status                いまの状態
#   stop                  自動の反映を止める（緊急時。再開は backup → plan → accept）
#   notify-test           知らせ（Slack・メール）を試しに送る
#
# 終了コード：0 完了・変更なし・順番待ち／1 設定や環境の誤り／2 止めた（公開フォルダは変えていない）／
#             3 書き込みの途中で失敗（次の run が続きからやり直す）
#
# 約束：公開フォルダで触るのは、リポジトリから上げたファイルだけ。知らないファイルは読むだけで触らない。
#       前回の反映のあとに本番で直接変えられたファイルがあれば、何も変えずに止めて知らせる。
set -u
PATH=${DEPLOY_PATH_PREFIX:-}${DEPLOY_PATH_PREFIX:+:}/usr/local/bin:/usr/bin:/bin:/usr/local/sbin:/usr/sbin:/sbin:${PATH:-}
LC_ALL=C
export PATH LC_ALL
umask 077

BASE=$(cd "$(dirname "$0")" && pwd -P) || exit 1
CONF=$BASE/site.conf
STATE=$BASE/state
REPO=$BASE/repo.git
BACKUPS=$BASE/backups
WORK=$BASE/work/$$
LOCK=$BASE/lock
TAB=$(printf '\t')
NL='
'
HAVE_LOCK=
LOCK_ID=
SHA=
CMD=${1:-}

say()  { printf '%s\n' "$*"; }
die() { # 自動の実行（run）なら、知らせてから終わる＝設定の書き間違いで黙って止まり続けない
  if [ "$CMD" = run ] && [ -f "$STATE/active" ]; then
    # 設定が読めないことがあるので、前に読めたときの知らせ先を使う
    if [ -f "$STATE/notify-last" ]; then
      { IFS= read -r SITE_NAME; IFS= read -r SLACK_WEBHOOK_URL; IFS= read -r MAIL_TO; } < "$STATE/notify-last"
    fi
    mkdir -p "$WORK" 2>/dev/null; halt 1 "設定か環境の誤りです" "$*"
  else printf 'エラー: %s\n' "$*" >&2; fi
  exit 1
}
log()  { printf '%s\t%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$BASE/deploy.log"; }
count() { if [ -f "$1" ]; then wc -l < "$1" | tr -d ' '; else echo 0; fi; }
newid() { printf '%s-%s' "$(date -u '+%Y%m%dT%H%M%SZ')" "$$"; }

cleanup() {
  rm -rf "${BASE:?}/work/$$"
  unlock
}
# 自分のロックだけを外す（持ち主の印が一致するときだけ）
unlock() {
  [ -n "$HAVE_LOCK" ] || return 0
  HAVE_LOCK=
  [ "$(cat "$LOCK/owner" 2>/dev/null)" != "$LOCK_ID" ] || rm -rf "${BASE:?}/lock"
}
trap cleanup EXIT
trap 'exit 3' HUP INT TERM

# ---------------------------------------------------------------- 設定
SITE_NAME= REPO_URL= BRANCH= SOURCE_DIR=. DOCROOT= WEBHOOK_SECRET= SLACK_WEBHOOK_URL= MAIL_TO=
NOTIFY_SUCCESS=no MAX_DELETE=20 BACKUP_KEEP=10
# いつも対象外（上げない・消さない・比べない）。site.conf の EXCLUDE はここに足される
EXCLUDES='.git*
*/.git*
.deploy
.claude
.vscode
.env
.env.*
*/.env
*/.env.*
*.md
*.sh
.htaccess
*/.htaccess
.htpasswd
*/.htpasswd
.user.ini
*/.user.ini
php.ini
*/php.ini
php.cgi
*/php.cgi
wp-config.php
*/wp-config.php
deploy-webhook.php'

disk_of() { df -Pk "$1" | awk 'NR == 2 { print $1, $NF }'; }

load_conf() {
  [ -f "$CONF" ] || die "設定ファイルがありません: $CONF"
  # 合言葉や Slack の URL が入るので、ほかの利用者から読めないことを確かめる
  case $(ls -ld "$CONF") in -r[w-]-------*) ;; *) die "設定ファイルがほかの利用者から読めます。打ってください: chmod 600 $CONF" ;; esac
  _cr=$(printf '\r'); _seen=' '
  while IFS= read -r _l || [ -n "$_l" ]; do
    _l=${_l%"$_cr"}
    case $_l in ''|'#'*) continue ;; *=*) ;; *) die "site.conf に「名前=値」の形でない行があります" ;; esac
    _k=${_l%%=*}; _v=${_l#*=}
    case $_v in *CHANGE_ME*) die "site.conf の $_k が未記入です" ;; esac
    if [ "$_k" != EXCLUDE ]; then
      case $_seen in *" $_k "*) die "site.conf に $_k が2回あります" ;; esac
      _seen="$_seen$_k "
    fi
    case $_k in
      SITE_NAME) SITE_NAME=$_v ;; REPO_URL) REPO_URL=$_v ;; BRANCH) BRANCH=$_v ;; SOURCE_DIR) SOURCE_DIR=$_v ;;
      DOCROOT) DOCROOT=$_v ;; WEBHOOK_SECRET) WEBHOOK_SECRET=$_v ;; SLACK_WEBHOOK_URL) SLACK_WEBHOOK_URL=$_v ;;
      MAIL_TO) MAIL_TO=$_v ;; NOTIFY_SUCCESS) NOTIFY_SUCCESS=$_v ;; MAX_DELETE) MAX_DELETE=$_v ;; BACKUP_KEEP) BACKUP_KEEP=$_v ;;
      EXCLUDE) _v=${_v%/}; _v=${_v%/\*}; case $_v in ''|/*|'*') die "site.conf の EXCLUDE が使えません: $_v" ;; esac
               EXCLUDES="$EXCLUDES$NL$_v" ;;
      *) die "site.conf に知らない名前があります: $_k" ;;
    esac
  done < "$CONF"

  [ -n "$SITE_NAME" ] || die "site.conf の SITE_NAME が空です"
  [ -n "$REPO_URL" ] || die "site.conf の REPO_URL が空です"
  [ -n "$BRANCH" ] || die "site.conf の BRANCH が空です"
  case $BRANCH in -*|*[!A-Za-z0-9._/-]*|*..*) die "BRANCH が使えません: $BRANCH" ;; esac
  case $REPO_URL in -*|*::*) die "REPO_URL が使えません" ;; esac
  case $SOURCE_DIR in /*|-*|*..*) die "SOURCE_DIR はリポジトリの中の相対パスにしてください" ;; esac
  SOURCE_DIR=${SOURCE_DIR%/}
  case $NOTIFY_SUCCESS in yes|no) ;; *) die "NOTIFY_SUCCESS は yes か no です" ;; esac
  case $MAX_DELETE in ''|*[!0-9]*) die "MAX_DELETE は数字です" ;; esac
  case $BACKUP_KEEP in ''|0|*[!0-9]*) die "BACKUP_KEEP は1以上の数字です" ;; esac
  case $SLACK_WEBHOOK_URL in ''|https://*) ;; *) die "SLACK_WEBHOOK_URL は https:// で始まる URL です" ;; esac
  case $SLACK_WEBHOOK_URL in *[\"\\\ ]*) die "SLACK_WEBHOOK_URL に使えない文字があります" ;; esac
  case $MAIL_TO in -*|*[!A-Za-z0-9@._+-]*) die "MAIL_TO が使えません（1件だけ書けます）" ;; esac

  case $DOCROOT in /*) ;; *) die "DOCROOT は / で始まる場所を書いてください" ;; esac
  [ -d "$DOCROOT" ] || die "DOCROOT がありません: $DOCROOT"
  DOCROOT=$(cd "$DOCROOT" && pwd -P) || die "DOCROOT に入れません"
  case $DOCROOT in ''|/|"${HOME:-/}") die "DOCROOT が広すぎます: $DOCROOT" ;; esac
  case "$BASE/" in "$DOCROOT/"*) die "このフォルダが公開フォルダの中にあります。外へ移してください: $BASE" ;; esac
  case "$DOCROOT/" in "$BASE/"*) die "公開フォルダがこのフォルダの中にあります: $DOCROOT" ;; esac
  mkdir -p "$STATE" "$BACKUPS" "$WORK" || die "記録の置き場を作れません: $BASE"
  # 外で完成させたファイルを一瞬で差し替えるために、同じディスクにあることが要る
  [ "$(disk_of "$BASE")" = "$(disk_of "$DOCROOT")" ] || die "このフォルダと公開フォルダは、同じディスクに置いてください（$BASE ／ $DOCROOT）"
  if [ -n "$SLACK_WEBHOOK_URL$MAIL_TO" ]; then
    printf '%s\n' "$SITE_NAME" "$SLACK_WEBHOOK_URL" "$MAIL_TO" > "$WORK/notify" && mv -f "$WORK/notify" "$STATE/notify-last" || die "記録を書けません（空き容量と権限を確かめてください）: $STATE"
  else [ "$CMD" = check ] || die "知らせ先がありません（SLACK_WEBHOOK_URL か MAIL_TO を書いてください）"; fi
  # 途中で強制終了した実行の作業フォルダ（展開したバックアップを含みうる）を残さない
  find "${BASE:?}/work" -mindepth 1 -maxdepth 1 -type d -mtime +1 -exec rm -rf {} + 2>/dev/null
}

# ---------------------------------------------------------------- 知らせ
notify() { # $1=本文（複数行可）。送れなくても反映の結果は変えない
  _m=$(printf '【%s】%s' "$SITE_NAME" "$1"); _sent=
  if [ -n "$SLACK_WEBHOOK_URL" ]; then
    _j=$(printf '%s' "$_m" | tr '\011' ' ' | tr -d '\000-\010\013-\037' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/&/\&amp;/g' \
      -e 's/</\&lt;/g' -e 's/>/\&gt;/g' | awk '{ printf "%s%s", (NR>1 ? "\\n" : ""), $0 }')
    printf '{"text":"%s"}' "$_j" > "$WORK/slack.json"
    # URL は秘密なので、ほかの利用者から見えるコマンドの引数には載せない
    if printf 'url = "%s"\n' "$SLACK_WEBHOOK_URL" | curl -K - -sS -f -m 15 -o /dev/null \
        -H 'Content-Type: application/json' --data-binary "@$WORK/slack.json" 2>/dev/null; then _sent=1
    else log "知らせを Slack へ送れませんでした"; fi
  fi
  if [ -z "$_sent" ] && [ -n "$MAIL_TO" ]; then
    if { printf 'To: %s\nSubject: deploy notice\nMIME-Version: 1.0\nContent-Type: text/plain; charset=UTF-8\nContent-Transfer-Encoding: 8bit\n\n' "$MAIL_TO"
      printf '%s\n' "$_m"; } | sendmail -t 2>/dev/null; then _sent=1; else log "知らせをメールで送れませんでした"; fi
  fi
  [ -n "$_sent" ]
}

# 止めた・失敗したときの出口。同じ理由では1回だけ知らせる（cron で毎回鳴らさない）
halt() { # $1=終了コード $2=短い理由 $3=詳しい説明
  _kind=止めました; _live='公開中のサイトは変わっていません。'
  if [ "$1" = 3 ]; then _kind=途中で失敗しました; _live='公開中のサイトは、新旧のファイルが混ざっているおそれがあります。'
  elif [ -f "$STATE/in-progress" ]; then _live='前回の反映が途中のままです。新旧のファイルが混ざっているおそれがあります。'; fi
  _text="自動反映を${_kind}：$2$NL$_live$NL$3"
  printf '%s\n' "$_text" >&2
  if [ "$CMD" = run ]; then
    log "$_kind: $2"
    printf '%s\n' "$_text" > "$STATE/halted"
    # 途中の失敗（3）の説明には毎回変わる控えの名前が入るので、理由だけで見分ける
    _why=$2; [ "$1" = 3 ] || _why="$2$3"
    _key=$(printf '%s\n%s\n%s' "${SHA:-}" "$1" "$_why" | cksum)
    if [ "$(cat "$STATE/halted.key" 2>/dev/null)" != "$_key" ]; then
      if notify "$_text"; then printf '%s\n' "$_key" > "$STATE/halted.key"; fi
    fi
  fi
  return "$1"
}

# ---------------------------------------------------------------- 排他（同時に2つ動かさない）
# 動いている実行からは、どれだけ長くかかっていても奪わない。
# 番号（PID）は使い回されるので、その番号の開始時刻も一緒に控えて、同じ実行かどうかを見分ける
started() { ps -o lstart= -p "$1" 2>/dev/null | tr -s ' '; }
lock_is_dead() {
  _p=$(cat "$LOCK/pid" 2>/dev/null)
  if [ -z "$_p" ]; then [ -n "$(find "$LOCK" -prune -mmin +5 2>/dev/null)" ]; return; fi
  kill -0 "$_p" 2>/dev/null || return 0
  _s=$(cat "$LOCK/started" 2>/dev/null); [ -n "$_s" ] && [ -n "$(started "$_p")" ] && [ "$_s" != "$(started "$_p")" ]
}
take_lock() {
  mkdir "$LOCK" 2>/dev/null || return 1
  HAVE_LOCK=1; LOCK_ID=$(newid)
  printf '%s\n' "$LOCK_ID" > "$LOCK/owner"; started $$ > "$LOCK/started"; echo $$ > "$LOCK/pid"
}
try_lock() {
  take_lock && return 0
  lock_is_dead || return 1
  # 持ち主が死んでいる。引き継ぎも1つだけが行い、権利を得てからもう一度確かめる
  [ -z "$(find "$LOCK.takeover" -prune -mmin +10 2>/dev/null)" ] || rmdir "$LOCK.takeover" 2>/dev/null
  mkdir "$LOCK.takeover" 2>/dev/null || return 1
  _got=1
  if lock_is_dead; then
    rm -rf "${BASE:?}/lock"
    if take_lock; then _got=0; log "前回の実行が途中で切れていたので引き継ぎました"; fi
  fi
  rmdir "$LOCK.takeover" 2>/dev/null
  return $_got
}
need_lock() { try_lock || { say "ほかの反映が動いています。少し待ってからやり直してください"; exit 2; }; }

# ---------------------------------------------------------------- ファイルの一覧と比較
excluded() { # $1=相対パス
  _ifs=$IFS; IFS=$NL; set -f
  for _pat in $EXCLUDES; do
    # 模様として比べるので、ここは引用符で囲まない
    case $1 in $_pat|$_pat/*) IFS=$_ifs; set +f; return 0 ;; esac
  done
  IFS=$_ifs; set +f; return 1
}

hash_files() { # 標準入力=相対パス $1=起点 → 「ハッシュ<TAB>パス」。1つでも読めなければ失敗
  cat > "$WORK/h.in"
  [ -s "$WORK/h.in" ] || return 0
  ROOT=$1 awk '{ print ENVIRON["ROOT"] "/" $0 }' "$WORK/h.in" > "$WORK/h.abs"
  if ! git --git-dir="$REPO" hash-object --no-filters --stdin-paths < "$WORK/h.abs" > "$WORK/h.out" 2>/dev/null; then
    # 古い git は --no-filters と --stdin-paths を一緒に使えないので、1つずつ
    : > "$WORK/h.out"
    while IFS= read -r _hf; do
      git --git-dir="$REPO" hash-object --no-filters "$_hf" >> "$WORK/h.out" 2>/dev/null || return 1
    done < "$WORK/h.abs"
  fi
  [ "$(count "$WORK/h.in")" = "$(count "$WORK/h.out")" ] || return 1
  paste "$WORK/h.out" "$WORK/h.in"
}

parents_ok() { # $1=相対パス。途中のフォルダがリンクやファイルなら失敗（公開フォルダの外へ書かない）
  _rest=$1; _dir=$DOCROOT
  while :; do
    case $_rest in */*) ;; *) return 0 ;; esac
    _dir=$_dir/${_rest%%/*}; _rest=${_rest#*/}
    if [ -L "$_dir" ]; then return 1; fi
    [ -e "$_dir" ] || return 0
    [ -d "$_dir" ] || return 1
  done
}

scan() { # $1=パスの一覧 $2=出力。公開フォルダの今の姿（- =無い／X=フォルダやリンクで上書きできない）
  : > "$WORK/s.files"; : > "$2"
  while IFS= read -r _f; do
    if ! parents_ok "$_f" || [ -L "$DOCROOT/$_f" ]; then printf 'X\t%s\n' "$_f" >> "$2"
    elif [ -f "$DOCROOT/$_f" ]; then printf '%s\n' "$_f" >> "$WORK/s.files"
    elif [ -e "$DOCROOT/$_f" ]; then printf 'X\t%s\n' "$_f" >> "$2"
    else printf -- '-\t%s\n' "$_f" >> "$2"; fi
  done < "$1"
  hash_files "$DOCROOT" < "$WORK/s.files" > "$WORK/s.hash" || return 1
  cat "$WORK/s.hash" >> "$2"
}

paths() { cut -f2- "$@" | sort -u; }
drop_excluded() { while IFS= read -r _line; do excluded "${_line#*"$TAB"}" || printf '%s\n' "$_line"; done; }
head_list() { # $1=一覧 → 先頭10件
  sed -n '1,10s/^/  ・/p' "$1"; _hn=$(count "$1"); [ "$_hn" -le 10 ] || say "  ほか $((_hn-10)) 件"; }

make_repo() {
  [ -d "$REPO" ] || { git init -q --bare "$REPO" && git --git-dir="$REPO" config core.autocrlf false; }
}
fetch_repo() {
  make_repo || return 1
  # 枝を名指しして取るのは、古い git でも確実に更新するため
  GIT_TERMINAL_PROMPT=0 git --git-dir="$REPO" fetch -q "$REPO_URL" "+refs/heads/$BRANCH:refs/heads/deploy-target" </dev/null 2> "$WORK/fetch.err"
}

# 取得 → 上げる中身を作る → 本番と比べる。結果は $WORK の new.manifest / cur / plan / 各 .lst
prepare() {
  rm -rf "${BASE:?}/work/$$/new"; mkdir -p "$WORK/new" || { halt 1 "作業場所を作れません" "空き容量と権限を確かめてください。"; return; }
  SHA=
  fetch_repo || { halt 1 "リポジトリから取得できません" "鍵・REPO_URL・BRANCH（$BRANCH）・通信を確かめてください。次の push か定期実行でやり直します。"; return; }
  SHA=$(git --git-dir="$REPO" rev-parse --verify -q 'refs/heads/deploy-target^{commit}') || { halt 1 "枝 $BRANCH が読めません" ""; return; }
  SHORT=$(printf '%.7s' "$SHA")
  _tree=$SHA; case $SOURCE_DIR in .|'') ;; *) _tree=$SHA:$SOURCE_DIR ;; esac
  if ! git --git-dir="$REPO" archive --format=tar "$_tree" > "$WORK/new.tar" 2>/dev/null || ! (cd "$WORK/new" && tar xf "$WORK/new.tar"); then
    halt 1 "上げる中身を取り出せません" "SOURCE_DIR（$SOURCE_DIR）と空き容量を確かめてください。"; return
  fi
  rm -f "${WORK:?}/new.tar"
  if [ -n "$(find "$WORK/new" \( -name "*$NL*" -o -name "*$TAB*" \) | sed -n 1p)" ]; then
    halt 2 "名前に改行かタブを含むファイルがあります" "名前を変えて push してください。"; return
  fi
  (cd "$WORK/new" && find . ! -type d | sed 's|^\./||' | sort) > "$WORK/all.lst"
  drop_excluded < "$WORK/all.lst" > "$WORK/new.lst"
  while IFS= read -r _f; do
    if [ -L "$WORK/new/$_f" ] || [ ! -f "$WORK/new/$_f" ]; then halt 2 "リンクは上げられません" "  ・$_f$NL実体のファイルに変えるか、EXCLUDE に足してください。"; return; fi
  done < "$WORK/new.lst"
  [ -s "$WORK/new.lst" ] || { halt 2 "上げるファイルが1つもありません" "BRANCH・SOURCE_DIR・EXCLUDE を確かめてください。"; return; }
  hash_files "$WORK/new" < "$WORK/new.lst" > "$WORK/new.manifest" || { halt 1 "中身を調べられません" ""; return; }

  # あとから EXCLUDE に足したものは「前回上げたもの」からも外す（外さないと本番から消してしまう）
  : > "$WORK/old.manifest"; : > "$WORK/prog.manifest"
  [ ! -f "$STATE/manifest" ] || drop_excluded < "$STATE/manifest" > "$WORK/old.manifest"
  [ ! -f "$STATE/in-progress" ] || drop_excluded < "$STATE/in-progress" > "$WORK/prog.manifest"
  paths "$WORK/old.manifest" "$WORK/new.manifest" "$WORK/prog.manifest" > "$WORK/union.lst"
  scan "$WORK/union.lst" "$WORK/cur" || { halt 2 "本番に読めないファイルがあります" "持ち主や権限を確かめてください。"; return; }

  # o=前回上げた姿 m=途中で切れた反映が変えようとした分だけの目標（- =消す。複数回ぶん） n=これから上げる姿 c=いまの本番
  # 出力：種類（add/mod/del/same/conflict）<TAB>食い違い（1/0）<TAB>パス
  awk -F '\t' '
    { h = $1; p = substr($0, length($1) + 2) }
    FILENAME == ARGV[1] { o[p] = h; next }
    FILENAME == ARGV[2] { m[p, h] = 1; next }
    FILENAME == ARGV[3] { n[p] = h; next }
    { N = (p in n) ? n[p] : "-"; O = (p in o) ? o[p] : "-"
      if (h == "X") { print "conflict\t0\t" p; next }
      if (h == N) { print "same\t0\t" p; next }
      kind = (h == "-") ? "add" : (N == "-") ? "del" : "mod"
      known = (h == O) || ((p, h) in m)
      print kind "\t" (known ? 0 : 1) "\t" p }
  ' "$WORK/old.manifest" "$WORK/prog.manifest" "$WORK/new.manifest" "$WORK/cur" > "$WORK/plan" || { halt 1 "比べられません" ""; return; }
  for _k in add mod del conflict; do
    awk -F '\t' -v k="$_k" '$1 == k { print substr($0, length($1) + length($2) + 3) }' "$WORK/plan" | sort > "$WORK/$_k.lst"
  done
  awk -F '\t' '$2 == 1 { print substr($0, length($1) + length($2) + 3) }' "$WORK/plan" | sort > "$WORK/drift.lst"
  if [ -s "$WORK/conflict.lst" ]; then
    halt 2 "ファイルとフォルダ（またはリンク）の名前がぶつかっています" "$(head_list "$WORK/conflict.lst")${NL}本番側を人が確かめて、片方の名前を変えるか動かしてください。"; return
  fi
  return 0
}

# ---------------------------------------------------------------- 公開フォルダへ書く
# 公開フォルダの外（同じディスク）で、中身も権限も完成させてから、名前の付け替えで一瞬で差し替える。
# 公開フォルダに仮のファイルを作ると、途中で切れたときに PHP の中身がそのまま読めてしまう
write_one() { # $1=相対パス
  _dst=$DOCROOT/$1; _tmp=$WORK/put; rm -f "${_tmp:?}"
  case $1 in */*) _d=$DOCROOT/${1%/*} ;; *) _d=$DOCROOT ;; esac
  parents_ok "$1" && [ ! -L "$_dst" ] || { WHY="書き込む直前に、フォルダかファイルがリンクに変わりました: $1"; return 1; }
  if [ -f "$_dst" ]; then
    cmp -s "$_dst" "$BK/files/$1" 2>/dev/null || { WHY="書き込む直前に本番で変えられました: $1"; return 1; }
    cp -p "$_dst" "$_tmp" || { WHY="書けません: $1"; return 1; }      # いまの権限を引き継ぐ
    if [ -w "$_tmp" ]; then cat "$WORK/new/$1" > "$_tmp"; else chmod u+w "$_tmp" && cat "$WORK/new/$1" > "$_tmp" && chmod u-w "$_tmp"; fi \
      || { WHY="書けません: $1"; return 1; }
  else
    cp "$WORK/new/$1" "$_tmp" && if [ -x "$WORK/new/$1" ]; then chmod 755 "$_tmp"; else chmod 644 "$_tmp"; fi || { WHY="書けません: $1"; return 1; }
    (umask 022; mkdir -p "$_d") || { WHY="フォルダを作れません: $1"; return 1; }
  fi
  mark_step "$(P=$1 awk -F '\t' 'substr($0, length($1) + 2) == ENVIRON["P"] { print $1; exit }' "$WORK/new.manifest")" "$1" || return 1
  mv -f "$_tmp" "$_dst" || { WHY="差し替えられません: $1"; undo_step "$1"; return 1; }
  WROTE=$((WROTE+1))
}

mark_step() { # $1=目標（ハッシュ。- =消す） $2=相対パス
  printf '%s\t%s\n' "$1" "$2" >> "$STATE/in-progress" || { WHY="途中の記録を書けません: $2"; return 1; }
}

# 失敗が確定し、本番のファイルが元のままなら、いま書いた印を取り消す（残すと、あとで人がした変更を自分のものと取り違える）。
# 中身が変わっていれば残す＝強制終了のときと同じく、続きからやり直せるようにする
undo_step() { # $1=相対パス
  if [ -f "$BK/files/$1" ]; then cmp -s "$DOCROOT/$1" "$BK/files/$1" 2>/dev/null || return 0
  else [ ! -e "$DOCROOT/$1" ] || return 0; fi
  sed '$d' "$STATE/in-progress" > "$STATE/in-progress.new" && mv -f "$STATE/in-progress.new" "$STATE/in-progress" || WHY="$WHY（途中の記録も直せませんでした）"
}

commit_state() {
  sort "$WORK/new.manifest" > "$STATE/manifest.new" && mv -f "$STATE/manifest.new" "$STATE/manifest" &&
  printf '%s\n' "$SHA" > "$STATE/deployed.new" && mv -f "$STATE/deployed.new" "$STATE/deployed" && rm -f "${STATE:?}/in-progress" || return 1
  # 途中の失敗が続いたときの控え（最初の1つにだけ元の中身がある）は、次の反映が済むまで残す
  if [ -f "$STATE/series" ]; then mv -f "$STATE/series" "$STATE/series-last"; else rm -f "${STATE:?}/series-last"; fi
}

apply_plan() {
  _a=$(count "$WORK/add.lst"); _m1=$(count "$WORK/mod.lst"); _d1=$(count "$WORK/del.lst"); _all=$((_a+_m1+_d1))
  if [ "$_all" -gt 0 ]; then
    ID=$(newid)-$SHORT; BK=$BACKUPS/$ID
    mkdir -p "$BK/files" && cp "$WORK/add.lst" "$WORK/mod.lst" "$WORK/del.lst" "$WORK/drift.lst" "$BK/" &&
    printf 'commit=%s\nprevious=%s\n' "$SHA" "$(cat "$STATE/deployed" 2>/dev/null)" > "$BK/meta" || { halt 2 "控えを作れません" "空き容量を確かめてください。"; return; }
    cat "$WORK/mod.lst" "$WORK/del.lst" > "$WORK/save.lst"
    cat "$WORK/add.lst" "$WORK/mod.lst" > "$WORK/put.lst"     # 足す → 直す → 消す の順
    while IFS= read -r _f; do
      case $_f in */*) mkdir -p "$BK/files/${_f%/*}" ;; esac
      cp -p "$DOCROOT/$_f" "$BK/files/$_f" || { halt 2 "控えを作れません" "  ・$_f"; return; }
    done < "$WORK/save.lst"
    # 控えの中身が、比べたときの本番と同じか（比べたあとに変えられていないか）
    hash_files "$BK/files" < "$WORK/save.lst" > "$WORK/bk.raw" || { halt 2 "控えを読めません" ""; return; }
    sort "$WORK/bk.raw" > "$WORK/bk.hash"
    awk -F '\t' 'FILENAME == ARGV[1] { w[$0] = 1; next } { p = substr($0, length($1) + 2); if (p in w) print }' "$WORK/save.lst" "$WORK/cur" | sort > "$WORK/bk.want"
    cmp -s "$WORK/bk.hash" "$WORK/bk.want" || { halt 2 "確認している間に本番が変わりました" "もう一度反映してください。"; return; }

    # 公開フォルダの中に別のディスクがつながっていると、一瞬での差し替えができない
    while IFS= read -r _f; do case $_f in */*) printf '%s\n' "${_f%/*}" ;; esac; done < "$WORK/put.lst" | sort -u > "$WORK/dirs"
    while IFS= read -r _f; do
      _up=$_f       # まだ無いフォルダなら、いま在るいちばん近い親で確かめる
      while [ ! -d "$DOCROOT/$_up" ]; do case $_up in */*) _up=${_up%/*} ;; *) _up=. ;; esac; done
      [ "$(disk_of "$DOCROOT/$_up")" = "$(disk_of "$BASE")" ] || { halt 2 "公開フォルダの中に別のディスクがあります" "  ・$_f${NL}この仕組みでは反映できません。EXCLUDE に足してください。"; return; }
    done < "$WORK/dirs"

    # ここから公開フォルダが変わる。途中で切れても、次の実行がこの印を見て続きをやる（前の印にも足す）
    _resume=; [ ! -f "$STATE/in-progress" ] || _resume=1
    # 印には、1件ずつ手を付ける直前に「そのファイルの目標」を書き足す＝まだ触っていないものを、自分の変更と取り違えない
    cp "$WORK/prog.manifest" "$STATE/in-progress.new" && printf '%s\n' "$ID" >> "$STATE/series" && mv -f "$STATE/in-progress.new" "$STATE/in-progress" \
      || { halt 2 "記録を書けません" ""; return; }
    WROTE=0; WHY=
    while IFS= read -r _f; do write_one "$_f" || break; done < "$WORK/put.lst"
    if [ -z "$WHY" ]; then
      while IFS= read -r _f; do
        parents_ok "$_f" && [ ! -L "$DOCROOT/$_f" ] && cmp -s "$DOCROOT/$_f" "$BK/files/$_f" 2>/dev/null || { WHY="消す直前に本番で変えられました: $_f"; break; }
        mark_step - "$_f" || break
        rm -f "${DOCROOT:?}/${_f:?}" || { WHY="消せません: $_f"; undo_step "$_f"; break; }
        WROTE=$((WROTE+1))
        _up=$_f; while :; do case $_up in */*) _up=${_up%/*} ;; *) break ;; esac; rmdir "${DOCROOT:?}/${_up:?}" 2>/dev/null || break; done
      done < "$WORK/del.lst"
    fi
    if [ -z "$WHY" ]; then
      scan "$WORK/union.lst" "$WORK/after" || WHY="反映のあとの確認ができません"
      awk -F '\t' '{ p = substr($0, length($1) + 2) } FILENAME == ARGV[1] { n[p] = $1; next } $1 != ((p in n) ? n[p] : "-") { print p }' \
        "$WORK/new.manifest" "$WORK/after" > "$WORK/wrong.lst"
      [ ! -s "$WORK/wrong.lst" ] || WHY="書いた中身が一致しません: $(sed -n 1p "$WORK/wrong.lst")"
    fi
    if [ -n "$WHY" ] && [ "$WROTE" = 0 ]; then
      # 1つも書いていない。失敗のたびに控えが増えてディスクを埋めないよう、今回の控えは片づける
      rm -rf "${BACKUPS:?}/${ID:?}"
      ID=$ID awk '$0 != ENVIRON["ID"]' "$STATE/series" > "$STATE/series.new" && mv -f "$STATE/series.new" "$STATE/series" || WHY="$WHY（控えの記録を直せませんでした）"
      if [ -n "$_resume" ]; then cp "$WORK/prog.manifest" "$STATE/in-progress.new" && mv -f "$STATE/in-progress.new" "$STATE/in-progress" || WHY="$WHY（途中の記録も戻せませんでした）"; fi
      [ -n "$_resume" ] || { rm -f "${STATE:?}/in-progress" "${STATE:?}/series"; halt 2 "$WHY" "権限や空き容量を確かめてください。"; return; }
      halt 3 "$WHY" "前回の続きができません。変える前の控え: $(sed "s|^|$BACKUPS/|" "$STATE/series" | sed -n 1p)${NL}原因を直してから「sh $BASE/deploy.sh run」でやり直せます。"; return
    fi
    if [ -n "$WHY" ]; then
      halt 3 "$WHY" "書き換えた数: ${WROTE}／${_all}。変える前の控え: $BK${NL}原因を直してから「sh $BASE/deploy.sh run」で続きをやり直せます。"; return
    fi
  fi
  commit_state || { halt 3 "反映は済みましたが、記録を書けません" "空き容量を確かめてください。"; return; }
  date '+%Y-%m-%d %H:%M:%S' > "$STATE/last-ok"
  _was=; [ ! -f "$STATE/halted" ] || _was=1
  rm -f "${STATE:?}/halted" "${STATE:?}/halted.key"
  # 最上位に初めて出るフォルダは、開発用のものが混ざっていないか人に見てもらう
  sed -n 's|/.*||p' "$WORK/new.lst" | sort -u > "$WORK/top"; _newtop=
  [ ! -f "$STATE/top" ] || _newtop=$(comm -13 "$STATE/top" "$WORK/top" | sed -n '1,10s/^/  ・/p')
  cp "$WORK/top" "$STATE/top"
  if [ "$_all" -gt 0 ]; then
    log "反映しました $SHORT 追加$_a 変更$_m1 削除$_d1 控え=$ID"
    say "反映しました: $SHORT（追加 $_a・変更 $_m1・削除 $_d1）"
    prune_backups
  else say "変更はありません: $SHORT"; fi
  if [ "$CMD" = run ]; then
    if [ -n "$_newtop" ]; then notify "反映しました（$SHORT）。新しいフォルダが公開されました。公開してよいものか確かめてください。$NL$_newtop"
    elif [ -n "$_was" ]; then notify "止まっていた自動反映は、元に戻りました（$SHORT）。"
    elif [ "$_all" -gt 0 ] && [ "$NOTIFY_SUCCESS" = yes ]; then notify "反映しました（$SHORT）。追加 $_a・変更 $_m1・削除 $_d1"; fi
  fi
  return 0
}

prune_backups() {
  printf '%s\n' "$ID" > "$WORK/keep"; [ ! -f "$STATE/series-last" ] || cat "$STATE/series-last" >> "$WORK/keep"
  ls -1 "$BACKUPS" | grep -vxF -f "$WORK/keep" | sort > "$WORK/bks"; _over=$(( $(count "$WORK/bks") - BACKUP_KEEP + 1 ))
  [ "$_over" -gt 0 ] || return 0
  sed -n "1,${_over}p" "$WORK/bks" | while IFS= read -r _b; do rm -rf "${BACKUPS:?}/${_b:?}"; done
}

# ---------------------------------------------------------------- コマンド
deploy_once() {
  prepare || return
  _old=$(cat "$STATE/deployed" 2>/dev/null)
  if [ -n "$_old" ] && ! git --git-dir="$REPO" merge-base --is-ancestor "$_old" "$SHA" 2>/dev/null; then
    halt 2 "前回より古いか、枝分かれした版です" "強制 push や枝の取り違えがないか確かめてください。このまま進めるなら、人が plan → accept で認めてください。"; return
  fi
  if [ -s "$WORK/drift.lst" ]; then
    halt 2 "本番で直接変えられたファイルがあります" "$(head_list "$WORK/drift.lst")${NL}残すなら、本番の中身をリポジトリに取り込んで push してください。${NL}捨てるなら、人が plan → accept で認めてください（控えは残ります）。"; return
  fi
  if [ "$(count "$WORK/del.lst")" -gt "$MAX_DELETE" ]; then
    halt 2 "一度に $(count "$WORK/del.lst") 件のファイルが消えます（上限 $MAX_DELETE 件）" "$(head_list "$WORK/del.lst")${NL}正しければ、人が plan → accept で認めてください。"; return
  fi
  apply_plan
}

cmd_run() {
  [ -f "$STATE/active" ] || { say "まだ始めていません。人が backup → plan → accept を済ませてください"; return 2; }
  # 先に印を置く。いま別の反映が動いていても、その反映がこの印を見てもう一度やる＝push を取りこぼさない
  : > "$STATE/requested" || die "記録を書けません"
  RC=0
  while [ -e "$STATE/requested" ]; do
    if ! try_lock; then
      if [ -n "$(find "$LOCK" -prune -mmin +60 2>/dev/null)" ]; then
        halt 2 "1時間以上終わらない反映があります" "PID $(cat "$LOCK/pid" 2>/dev/null)。サーバーで動きを確かめてください。"; return
      fi
      say "ほかの反映が動いています。終わりしだい続けて反映されます"; return 0
    fi
    # stop されたら、続きの反映に入らない
    while [ -e "$STATE/requested" ] && [ -f "$STATE/active" ]; do rm -f "${STATE:?}/requested"; RC=0; deploy_once || RC=$?; done
    unlock
    [ -f "$STATE/active" ] || { say "自動反映は止められています"; return 2; }
  done
  return $RC
}

plan_token() {
  { printf '%s\n' "$SHA" "$DOCROOT" "$SOURCE_DIR" "$EXCLUDES"; sort "$WORK/new.manifest"; sort "$WORK/cur"; sort "$WORK/plan"; } \
    | git --git-dir="$REPO" hash-object --stdin | cut -c1-8
}

cmd_plan() {
  need_lock; prepare || return
  say "== これから反映する内容（まだ何も変えていません） =="
  say "サイト : $SITE_NAME"; say "場所   : $DOCROOT"; say "版     : $(git --git-dir="$REPO" log -1 --format='%h %s' "$SHA")"
  say "いま   : $(cat "$STATE/deployed" 2>/dev/null || echo 初めて)"
  say "一致 $(grep -c '^same' "$WORK/plan") ／ 追加 $(count "$WORK/add.lst") ／ 変更 $(count "$WORK/mod.lst") ／ 削除 $(count "$WORK/del.lst")"
  for _k in add:追加 mod:変更 del:削除; do
    [ -s "$WORK/${_k%%:*}.lst" ] || continue
    say "-- ${_k#*:}"; sed 's/^/  /' "$WORK/${_k%%:*}.lst"
  done
  if [ -s "$WORK/drift.lst" ]; then
    say "-- 🚨 本番だけの中身が失われるファイル（1件ずつ確かめる。残すなら先にリポジトリへ取り込む）"; sed 's/^/  /' "$WORK/drift.lst"
  fi
  if [ ! -f "$STATE/active" ]; then
    (cd "$DOCROOT" && find . -type f) | sed 's|^\./||' | sort > "$WORK/prod.lst"
    comm -23 "$WORK/prod.lst" "$WORK/new.lst" > "$STATE/unknown-files.txt"
    say "-- リポジトリから上げない本番のファイル: $(count "$STATE/unknown-files.txt") 件（触りません。一覧: $STATE/unknown-files.txt）"
  fi
  say ""; say "認めるなら、人がこの端末で: sh $BASE/deploy.sh accept $(plan_token)"
}

cmd_accept() {
  [ -t 0 ] || die "accept は、人がサーバーの端末で打つコマンドです"
  [ -n "${1:-}" ] || die "確認番号が要ります。先に plan を実行してください"
  if [ ! -f "$STATE/active" ]; then
    _bk=$(sed -n 's/^file=//p' "$STATE/backup-ok" 2>/dev/null)
    if [ -z "$(find "$STATE/backup-ok" -mtime -1 2>/dev/null)" ] || [ ! -s "$_bk" ]; then
      say "24時間以内の全体バックアップがありません。先に「sh $BASE/deploy.sh backup」を済ませてください"; return 2
    fi
  fi
  _first=; [ -f "$STATE/active" ] || _first=1
  _gen=$(cat "$STATE/stop-mark" 2>/dev/null)
  need_lock; prepare || return
  [ "$(plan_token)" = "$1" ] || { say "確認したときから内容が変わっています。plan からやり直してください"; return 2; }
  apply_plan || return
  if [ -n "$_first" ]; then
    date '+%Y-%m-%d %H:%M:%S' > "$STATE/active"
    # 反映している間に stop されていたら、始めない（印を置いてから見る＝stop とどの順で重なっても止まる側に倒れる）
    if [ "$(cat "$STATE/stop-mark" 2>/dev/null)" != "$_gen" ]; then rm -f "${STATE:?}/active"; say "反映は済みましたが、途中で stop されたので自動反映は始めません"; return 2; fi
    log "自動反映を始めました"; say "自動反映を始めました。以後は push で反映されます"
  elif [ ! -f "$STATE/active" ]; then say "反映は済みました。自動反映は、途中で stop されたので止まっています"; return 2; fi
}

cmd_backup() {
  _db=
  if [ "${1:-}" = --db ]; then _db=${2:-}; [ -n "$_db" ] || die "--db のあとにファイルを書いてください"; elif [ -n "${1:-}" ]; then die "知らない指定です: $1"; fi
  need_lock; make_repo || die "作業場所を作れません"
  _wp=$(find "$DOCROOT" -name wp-config.php -type f 2>/dev/null | sed -n 1p)
  if [ -n "$_wp" ] && [ -z "$_db" ]; then
    say "WordPress があります（$_wp）。先にデータベースを書き出して、次の形で実行してください:"; say "  sh $BASE/deploy.sh backup --db <書き出したファイル>"; return 2
  fi
  if [ -n "$_db" ]; then
    [ -s "$_db" ] || die "データベースのファイルが無いか、空です: $_db"
    _db=$(cd "$(dirname "$_db")" && pwd -P)/$(basename "$_db")
    case $_db in "$DOCROOT"/*) die "データベースのファイルが公開フォルダの中にあります。すぐ外へ移してください: $_db" ;; esac
    case $_db in *.gz) gzip -t "$_db" 2>/dev/null || die "圧縮ファイルが壊れています: $_db"; _has=$(gzip -dc "$_db" | grep -c 'CREATE TABLE') ;;
      *) _has=$(grep -c 'CREATE TABLE' "$_db") ;; esac
    [ "$_has" -gt 0 ] || die "データベースの書き出しに見えません（CREATE TABLE がありません）: $_db"
  fi
  _need=$(du -sk "$DOCROOT" 2>/dev/null | cut -f1); _free=$(df -Pk "$BASE" | awk 'NR==2{print $4}')
  [ "$_free" -gt $((_need*2+10240)) ] || { say "空き容量が足りません（要る目安 $((_need*2/1024+10))MB・空き $((_free/1024))MB）"; return 2; }

  _id=$(newid); FULL=$BASE/full-backup/$_id; mkdir -p "$FULL" "$WORK/verify" || die "置き場を作れません"
  if ! verify_backup; then rm -rf "${BASE:?}/full-backup/${_id:?}"; say "バックアップは失敗です（公開フォルダは変えていません）"; return 2; fi
  printf 'file=%s\nfiles=%s\ndb=%s\n' "$FULL/docroot.tar.gz" "$(count "$WORK/bf.lst")" "${_db:-none}" > "$STATE/backup-ok"
  log "全体バックアップ $_id ファイル=$(count "$WORK/bf.lst") DB=${_db:-なし}"
  say "できました: $FULL"; say "  照合したファイル: $(count "$WORK/bf.lst") 件（すべて一致）／取っている間に変わったもの（照合の対象外）: $_moving 件"
  say "次の2つは人が行ってください:"
  say "  1. このフォルダを、サーバーの外（社内の PC など）にも1つ写す"
  say "  2. 個人情報やパスワードが入っているので、置き場と消す日を決める"
}

# 種類も比べる（フォルダは / 、リンクは @ を付ける）
tree_of() { (cd "$1" && { find . -type d ! -path . | sed 's|$|/|'; find . -type l | sed 's|$|@|'; find . ! -type d ! -type l; } | sort); }
links_of() { # $1=起点 $2=見る範囲 → リンクとその先
  (cd "$1" && find . -type l | sed 's|$|@|' | sort) | comm -12 - "$2" | while IFS= read -r _l; do _l=${_l%@}; printf '%s -> %s\n' "$_l" "$(readlink "$1/$_l")"; done; }

verify_backup() { # 固める → 別の場所に展開 → 1件ずつ照合
  say "公開フォルダ全体を固めています（${_need}KB）…"
  # 空でもよい（新しい検証用のフォルダ）。読めないときだけ失敗にする
  [ -r "$DOCROOT" ] && [ -x "$DOCROOT" ] && tree_of "$DOCROOT" > "$WORK/t.before" || { say "公開フォルダの一覧を作れません"; return 1; }
  : > "$WORK/start"
  (cd "$DOCROOT" && tar czf "$FULL/docroot.tar.gz" .) 2> "$WORK/tar.err"; _trc=$?
  # ログなどが取っている最中に変わっただけ（tar の終了コード1）なら続ける。ほかの失敗は、展開できても信用しない
  if [ "$_trc" -gt 1 ] || { [ "$_trc" = 1 ] && { [ ! -s "$WORK/tar.err" ] || grep -qvE 'file changed as we read it|[Ff]ile removed before we read it' "$WORK/tar.err"; }; }; then
    say "固める途中で失敗しました"; sed -n '1,5s/^/  /p' "$WORK/tar.err"; return 1
  fi
  say "別の場所に展開して、1件ずつ照合しています…"
  (cd "$WORK/verify" && tar xzpf "$FULL/docroot.tar.gz") 2>> "$WORK/tar.err" || { say "展開できません"; sed -n '1,5s/^/  /p' "$WORK/tar.err"; return 1; }
  # いま在るものは、すべて入っていなければならない（空のフォルダやリンクも。取っている間に増えたものがあれば、やり直す）
  tree_of "$DOCROOT" > "$WORK/t.after"; tree_of "$WORK/verify" > "$WORK/t.got"
  comm -12 "$WORK/t.before" "$WORK/t.after" > "$WORK/t.stay"
  comm -23 "$WORK/t.after" "$WORK/t.got" > "$WORK/t.miss"
  [ ! -s "$WORK/t.miss" ] || { say "バックアップに入らなかったものがあります（取っている間に増えたものなら、もう一度実行してください）"; head_list "$WORK/t.miss"; return 1; }
  # 取り始めたあとに変わったもの（ログなど）は中身の照合から外し、件数だけ見せる
  (cd "$DOCROOT" && find . -type f ! -newer "$WORK/start" | sort) | comm -12 - "$WORK/t.stay" | sed 's|^\./||' > "$WORK/bf.lst"
  (cd "$DOCROOT" && find . -type f -newer "$WORK/start") > "$WORK/t.new"; comm -23 "$WORK/t.before" "$WORK/t.after" >> "$WORK/t.new"
  _moving=$(count "$WORK/t.new")
  hash_files "$DOCROOT" < "$WORK/bf.lst" > "$WORK/b1" || { say "読めないファイルがあります"; sed -n '1,5s/^/  /p' "$WORK/tar.err"; return 1; }
  hash_files "$WORK/verify" < "$WORK/bf.lst" > "$WORK/b2" || { say "バックアップに入らなかったファイルがあります"; return 1; }
  cmp -s "$WORK/b1" "$WORK/b2" || { say "中身が一致しません"; return 1; }
  links_of "$DOCROOT" "$WORK/t.stay" > "$WORK/l1"; links_of "$WORK/verify" "$WORK/t.stay" > "$WORK/l2"
  cmp -s "$WORK/l1" "$WORK/l2" || { say "リンクの先が一致しません"; return 1; }
  # どんな名前の書き出しでも、公開フォルダのほうを上書きしないように分けて置く
  if [ -n "$_db" ]; then mkdir "$FULL/db" && cp "$_db" "$FULL/db/" && cmp -s "$_db" "$FULL/db/$(basename "$_db")" || { say "データベースのファイルを写せません"; return 1; }; fi
}

cmd_check() {
  _ng=0; need_lock
  say "OS      : $(uname -s) $(uname -r)"; say "git     : $(git --version)"
  for _c in tar gzip find sort comm awk sed cut paste cmp cksum du df readlink ps; do command -v "$_c" >/dev/null 2>&1 || { say "❌ コマンドがありません: $_c"; _ng=1; }; done
  # サーバーによって機能が足りないことがあるものは、実際に動かして確かめる
  mkdir -p "$WORK/t/a"; echo x > "$WORK/t/a/f"; touch -t 200001010000 "$WORK/t/a/f"
  [ "$(find "$WORK/t" -mindepth 1 -maxdepth 1 -type d)" = "$WORK/t/a" ] && [ -n "$(find "$WORK/t/a/f" -prune -mmin +5)" ] && [ -n "$(find "$WORK/t/a/f" -mtime +1)" ] \
    || { say "❌ find の機能が足りません（-mindepth・-mmin）"; _ng=1; }
  make_repo; [ "$(printf 'a/f\n' | hash_files "$WORK/t" | cut -f1)" = 587be6b4c3f93f93c489c0111bba5596147a26cb ] || { say "❌ ファイルの照合ができません（git hash-object）"; _ng=1; }
  (cd "$WORK/t" && tar czf ../t.tgz . && mkdir ../t2 && cd ../t2 && tar xzpf ../t.tgz && cmp -s a/f ../t/a/f) || { say "❌ tar で固めて戻すことができません"; _ng=1; }
  [ -n "$(started $$)" ] || say "⚠️ ps で開始時刻を取れません（強制終了のあと、手で「$LOCK」を消す必要が出ることがあります）"
  say "場所    : $DOCROOT"; say "枝      : $BRANCH"
  if [ -w "$DOCROOT" ]; then say "書き込み: できる"; else say "❌ 公開フォルダに書き込めません"; _ng=1; fi
  _o=$(find "$DOCROOT" ! -user "$(id -u)" 2>/dev/null | wc -l | tr -d ' ')
  [ "$_o" = 0 ] || say "⚠️ 持ち主が違うものが $_o 件あります（反映に失敗することがあります）"
  say "容量    : 公開フォルダ $(du -sk "$DOCROOT" 2>/dev/null | awk '{print int($1/1024)}')MB ／ 空き $(df -Pk "$BASE" | awk 'NR==2{print int($4/1024)}')MB（契約の上限は管理画面でも確かめる）"
  if [ "${#WEBHOOK_SECRET}" -ge 32 ]; then say "合言葉  : 設定あり"; else say "⚠️ WEBHOOK_SECRET が短いか空です（32文字以上。定期実行だけで使うなら不要）"; fi
  if [ -z "$SLACK_WEBHOOK_URL$MAIL_TO" ]; then say "❌ 知らせ先がありません（SLACK_WEBHOOK_URL か MAIL_TO）"; _ng=1
  else say "知らせ  : 設定あり（notify-test で試せます）"; fi
  [ -z "$SLACK_WEBHOOK_URL" ] || command -v curl >/dev/null 2>&1 || { say "❌ curl が無いので Slack に送れません（MAIL_TO を使ってください）"; _ng=1; }
  [ -z "$MAIL_TO" ] || command -v sendmail >/dev/null 2>&1 || { say "❌ sendmail が見つからないのでメールを送れません"; _ng=1; }
  if fetch_repo; then say "取得    : できる（$(git --git-dir="$REPO" log -1 --format=%h refs/heads/deploy-target)）"
  else say "❌ リポジトリから取得できません"; sed -n '1,5s/^/   /p' "$WORK/fetch.err"; _ng=1; fi
  _w=$(find "$DOCROOT" -name wp-config.php -type f 2>/dev/null | sed -n 1p); [ -z "$_w" ] || say "WordPress: あり（$_w）。backup には --db が要ります"
  [ ! -e "$DOCROOT/.git" ] || say "⚠️ 公開フォルダに .git があります（前の方式の名残。公開されていないか確かめてください）"
  find "$DOCROOT" -type f \( -name '*.csv' -o -name '*.log' -o -name '*.sql' -o -name '*.sql.gz' -o -name '*.zip' -o -name '*.bak' -o -name '*.tar.gz' \) 2>/dev/null > "$WORK/sus"
  if [ -s "$WORK/sus" ]; then say "⚠️ URL で読めると困るかもしれないファイル: $(count "$WORK/sus") 件（1件ずつ扱いを決める）"; sed -n '1,30s/^/   /p' "$WORK/sus"; fi
  [ "$_ng" = 0 ] || { say "❌ を直してから、もう一度 check してください"; return 1; }
  say "確認できました。次は backup です"
}

cmd_status() {
  say "サイト  : $SITE_NAME（$BRANCH → $DOCROOT）"
  if [ -f "$STATE/active" ]; then say "自動反映: 動いています（開始 $(cat "$STATE/active")）"; else say "自動反映: まだ始めていません"; fi
  say "いまの版: $(cat "$STATE/deployed" 2>/dev/null || echo なし)"
  say "最後に確かめた時刻: $(cat "$STATE/last-ok" 2>/dev/null || echo なし)"
  [ ! -f "$STATE/in-progress" ] || say "🚨 前回の反映が途中です。run で続きをやり直せます"
  [ ! -f "$STATE/halted" ] || { say "🚨 止まっています:"; sed 's/^/  /' "$STATE/halted"; }
  [ ! -d "$LOCK" ] || say "実行中  : PID $(cat "$LOCK/pid" 2>/dev/null)"
  say "最近の記録:"; tail -n 10 "$BASE/deploy.log" 2>/dev/null | sed 's/^/  /'
}

cmd_stop() {
  newid > "$STATE/stop-mark" || say "⚠️ 停止の印を書けません。いま accept を実行している人がいれば、終わったあとにもう一度 stop してください"
  rm -f "${STATE:?}/active" || { say "止められません: $STATE/active を手で消してください"; return 1; }; log "自動反映を止めました（人の操作）"
  say "自動反映を止めました。push しても反映されません"
  [ ! -d "$LOCK" ] || say "⚠️ いま動いている反映は最後まで進みます（status で終わったか確かめてください）"
  say "再開するときは backup → plan → accept の順に行ってください"
}

# 緊急停止は、設定が壊れていても git が無くても効くように、何よりも先に行う
if [ "$CMD" = stop ]; then mkdir -p "$STATE" && cmd_stop; exit $?; fi
command -v git >/dev/null 2>&1 || die "git がありません"
case $CMD in
  check|backup|plan|accept|run|status|notify-test) load_conf; shift ;;
  *) sed -n '2,/^set -u/p' "$0" | sed -n 's/^# \{0,1\}//p'; exit 1 ;;
esac
case $CMD in
  check) cmd_check ;; backup) cmd_backup "$@" ;; plan) cmd_plan ;; accept) cmd_accept "$@" ;; run) cmd_run ;; status) cmd_status ;;
  notify-test) if notify "自動反映の知らせの試しです。"; then say "送りました。届いたか確かめてください"; else say "送れませんでした。設定を確かめてください"; exit 1; fi ;;
esac
exit $?
