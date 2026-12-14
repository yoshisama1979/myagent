#!/usr/bin/env bash
# claude-rules/website/.deploy/webhook/（自動デプロイのサーバー側）の回帰テスト。
#
# testing.md §2 の「テスト必須」に当たる＝①本番のファイルを書き換える ②止めるかどうかを無人で判定する。
# 本物のサーバー・GitHub・Slack には一切つながない：/tmp に「公開フォルダ」「共有リポジトリ」「作業者の手元」を作り、
# curl・sendmail は記録するだけの偽物に差し替える。通知の受け口は PHP の簡易サーバー（127.0.0.1）で動かす。
#
# 確かめること：初回はバックアップと人の確認なしに始まらない／追加・変更・削除が反映される／反映中の push を落とさない／
#   失敗を成功と記録しない／本番の直接変更を消さずに止める／途中で切れても続きができる／知らないファイルに触らない／
#   偽の通知・別の枝を受け付けない／秘密を引数やログに出さない
#
# 使い方：bash bin/test-deploy-webhook.sh        （sh の種類を変えて2周する＝共用サーバーの sh は bash と限らない）
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${DEPLOY_WEBHOOK_SRC:-$PROJ/claude-rules/website/.deploy/webhook}"   # 差し替えは、わざと壊した版で検出力を確かめるとき
[ -f "$SRC/deploy.sh" ] || { echo "❌ スクリプトが無い: $SRC/deploy.sh" >&2; exit 2; }
TT="$(mktemp -d)"
case "$TT" in /tmp/*) ;; *) echo "❌ 作業先が /tmp の外: $TT" >&2; exit 2 ;; esac
WEBPID=
trap '[ -z "$WEBPID" ] || kill "$WEBPID" 2>/dev/null; chmod -R u+rwX "${TT:?}" 2>/dev/null; rm -rf "${TT:?}"' EXIT
export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=t@example.invalid
export GIT_CONFIG_GLOBAL=/dev/null

P=0; N=0
ok(){ P=$((P+1)); printf '  ✅ %s\n' "$1"; }
ng(){ N=$((N+1)); printf '  ❌ %s\n' "$1"; [ -z "${2:-}" ] || printf '      → %s\n' "$(printf '%s' "$2" | tr '\n' ' ' | cut -c1-500)"; }
is(){ if [ "$1" = "$2" ]; then ok "$3"; else ng "$3 (実際=$1 期待=$2)" "${OUT:-}"; fi; }
has(){ case "$OUT" in *"$1"*) ok "$2" ;; *) ng "$2" "$OUT" ;; esac; }
hasnt(){ case "$OUT" in *"$1"*) ng "$2" "$OUT" ;; *) ok "$2" ;; esac; }
body(){ is "$(cat "$1" 2>/dev/null || echo '(無い)')" "$2" "$3"; }
gone(){ if [ ! -e "$1" ]; then ok "$2"; else ng "$2" "$1 が残っている"; fi; }
exists(){ if [ -e "$1" ]; then ok "$2"; else ng "$2" "$1 が無い"; fi; }

SECRET=0123456789abcdef0123456789abcdef0123
SLACK=https://hooks.example.invalid/services/SECRETPART

setup(){ # 新しい場を作る
  T=$(mktemp -d "$TT/case.XXXXXX"); W="$T/home/www"; B="$T/home/deploy/site"; D="$T/dev"; F="$T/fake"
  mkdir -p "$W/css" "$W/uploads" "$B" "$F"
  git init -q --bare -b main "$T/origin.git"; git clone -q "$T/origin.git" "$D" 2>/dev/null
  ( cd "$D" && git checkout -q -b main 2>/dev/null; mkdir -p css documents sub/deep
    echo v1 > index.html; echo 'a{}' > css/style.css; echo memo > CLAUDE.md; echo secret-doc > documents/memo.txt; echo deep > 'sub/deep/日本 語.html'
    git add index.html css/style.css CLAUDE.md documents/memo.txt sub && git commit -qm first && git push -q origin main )
  # 本番の今の姿：同じもの・違うもの・リポジトリが知らないもの
  echo v1 > "$W/index.html"; echo 'old{}' > "$W/css/style.css"; echo photo > "$W/uploads/p.jpg"; echo rules > "$W/.htaccess"
  cp "$SRC/deploy.sh" "$B/deploy.sh"
  cat > "$B/site.conf" <<C
# 設定
SITE_NAME=試験サイト
REPO_URL=$T/origin.git
BRANCH=main
DOCROOT=$W
WEBHOOK_SECRET=$SECRET
SLACK_WEBHOOK_URL=$SLACK
MAIL_TO=
MAX_DELETE=3
BACKUP_KEEP=3
EXCLUDE=documents/
C
  chmod 600 "$B/site.conf"
  cat > "$F/curl" <<C
#!/bin/sh
printf '%s\n' "\$*" >> "$T/curl.args"; cat >> "$T/curl.conf"
for a in "\$@"; do case \$a in @*) cat "\${a#@}" >> "$T/slack.log"; echo >> "$T/slack.log" ;; esac; done
[ ! -e "$T/slack.down" ]
C
  printf '#!/bin/sh\ncat >> "%s"\n' "$T/mail.log" > "$F/sendmail"
  chmod +x "$F/curl" "$F/sendmail"; : > "$T/slack.log"
}
dep(){ OUT=$(DEPLOY_PATH_PREFIX="$F" $SH "$B/deploy.sh" "$@" 2>&1 </dev/null); RC=$?; }
dep_tty(){ OUT=$(DEPLOY_PATH_PREFIX="$F" script -qec "$SH '$B/deploy.sh' $*" /dev/null 2>&1 </dev/null); RC=$?; }
push(){ ( cd "$D" && for p in index.html css sub; do [ ! -e "$p" ] || git add -- "$p"; done; git commit -qam "${1:-change}" && git push -q origin main ) ; }
conf(){ python3 - "$B/site.conf" "$1" "$2" <<'PY'
import sys,re
p,k,v=sys.argv[1:]; s=open(p,encoding='utf-8').read()
s=re.sub(r'(?m)^'+k+r'=.*$', lambda m:k+'='+v, s) if re.search(r'(?m)^'+k+'=',s) else s+k+'='+v+'\n'
open(p,'w',encoding='utf-8').write(s)
PY
}
token(){ dep plan; TOK=$(printf '%s\n' "$OUT" | sed -n 's/.*accept \([0-9a-f]\{8\}\)$/\1/p'); }
start(){ setup; dep backup; token; dep_tty accept "$TOK"; [ "$RC" = 0 ] || ng "準備（初回の開始）に失敗" "$OUT"; : > "$T/slack.log"; }
slacks(){ wc -l < "$T/slack.log" | tr -d ' '; }
snap(){ (cd "$W" && find . -type f -exec md5sum {} + | sort -k2); }

suite(){
echo; echo "######## $SH で実行 ########"
echo "== 1. 初回：バックアップと人の確認が済むまで始まらない"
setup; BEFORE=$(snap)
dep check;                    is $RC 0 "check が通る"; has "確認できました" "次の手順を案内する"
dep run;                      is $RC 2 "始める前の run は止まる"
token;                        is $RC 0 "plan は見られる"; has "css/style.css" "本番と違うファイルを名指しする"; has "本番だけの中身が失われる" "失われることを警告する"
has "上げない本番のファイル: 2 件" "リポジトリが知らないファイルを数える"
dep_tty accept "$TOK";        is $RC 2 "全体バックアップ前の accept は止まる"; has "バックアップがありません" "理由を言う"
dep backup;                   is $RC 0 "全体バックアップが取れる"; has "照合したファイル: 4 件（すべて一致）" "展開して照合する"
dep accept "$TOK";            is $RC 1 "人の端末でなければ accept できない"
dep_tty accept 00000000;      is $RC 2 "違う確認番号では動かない"
is "$(snap)" "$BEFORE"        "ここまで公開フォルダは何も変わっていない"
dep_tty accept "$TOK";        is $RC 0 "正しい番号で始まる"
body "$W/css/style.css" 'a{}' "違っていたファイルがそろう"; body "$W/sub/deep/日本 語.html" deep "日本語と空白の名前も上がる"
body "$W/uploads/p.jpg" photo "知らないファイルは残る"; body "$W/.htaccess" rules ".htaccess は残る"
gone "$W/CLAUDE.md" "社内文書は出ない"; gone "$W/documents" "対象外のフォルダは出ない"
is "$(stat -c %a "$W/sub/deep/日本 語.html") $(stat -c %a "$W/sub")" "644 755" "新しいファイルは公開できる権限になる"
is "$(cat "$B"/backups/*/files/css/style.css)" 'old{}' "変える前の中身が控えにある"
gone "$B/lock" "終わったらロックを外す"; is "$(ls "$B/work" | wc -l)" 0 "作業フォルダを片づける"

echo "== 2. ふだん：追加・変更・削除"
start; chmod 604 "$W/index.html"
( cd "$D"; echo v2 > index.html; mkdir -p css/new; echo n > css/new/n.css; git rm -q 'sub/deep/日本 語.html' ); push v2
dep run;                      is $RC 0 "run が通る"
body "$W/index.html" v2 "変更"; body "$W/css/new/n.css" n "追加"; gone "$W/sub" "削除（空になったフォルダも）"; exists "$W/uploads/p.jpg" "知らないファイルは残る"
is "$(stat -c %a "$W/index.html")" 604 "前からあるファイルの権限は変えない"
is "$(slacks)" 0 "成功は既定では知らせない"
dep run;                      is $RC 0 "変更が無ければ何もしない"; has "変更はありません" "そう言う"
conf NOTIFY_SUCCESS yes; echo v3 > "$D/index.html"; push v3; dep run; is "$(slacks)" 1 "設定すれば成功も知らせる"
conf NOTIFY_SUCCESS no; mkdir "$D/sub"; echo x > "$D/sub/x.html"; push top; dep run
OUT=$(cat "$T/slack.log"); has "新しいフォルダが公開されました" "初めてのフォルダは知らせる（開発用の混入に気づく）"
for i in 4 5 6 7; do echo v$i > "$D/index.html"; push v$i; dep run; done
is "$(ls "$B/backups" | wc -l)" 3 "控えは設定した数だけ残す"; OUT=$(cat "$B"/backups/*/meta); has "$(git -C "$D" rev-parse HEAD)" "最新の控えは消さない"

echo "== 3. 本番が直接変えられていたら、消さずに止める"
start; echo client > "$W/index.html"; echo v2 > "$D/index.html"; echo 'b{}' > "$D/css/style.css"; push v2; BEFORE=$(snap)
dep run;                      is $RC 2 "止まる"; is "$(snap)" "$BEFORE" "ほかのファイルも含め何も変わらない"
OUT=$(cat "$T/slack.log"); has "index.html" "どのファイルかを知らせる"; has "公開中のサイトは変わっていません" "影響を知らせる"; is "$(slacks)" 1 "知らせは1回"
dep run;                      is "$(slacks)" 1 "同じ理由では2度知らせない"
dep status;                   has "止まっています" "status に出る"
echo client > "$D/index.html"; push take; dep run; is $RC 0 "お客様の変更を取り込んで push すれば進む"; body "$W/css/style.css" 'b{}' "止まっていた分も反映される"
OUT=$(tail -1 "$T/slack.log"); has "元に戻りました" "直ったことを知らせる"
echo client2 > "$W/index.html"; echo v4 > "$D/index.html"; push v4; dep run; is $RC 2 "もう一度止まる"
token; dep_tty accept "$TOK"; is $RC 0 "捨てるなら人が accept"; body "$W/index.html" v4 "リポジトリの中身になる"
is "$(cat "$(ls -d "$B"/backups/* | tail -1)/files/index.html")" client2 "捨てた中身は控えにある"
rm "$W/css/style.css"; echo v5 > "$D/index.html"; push v5; dep run; is $RC 2 "本番で消されていても止まる"
start; echo mine > "$W/new.html"; echo repo > "$D/new.html"; (cd "$D"; git add new.html); push n; dep run
is $RC 2 "同じ名前の知らないファイルを上書きしない"; body "$W/new.html" mine "そのまま残る"
start; echo hand > "$W/index.html"; dep run; is $RC 2 "push が無くても、定期実行で直接変更に気づく"

start; dep stop; is $RC 0 "stop で止められる"; echo v2 > "$D/index.html"; push v2; dep run; is $RC 2 "止めている間は反映しない"; body "$W/index.html" v1 "本番は変わらない"
dep backup; token; dep_tty accept "$TOK"; is $RC 0 "backup → plan → accept で再開できる"; body "$W/index.html" v2 "止めていた分も反映される"

# 反映の途中で stop（run の続き・accept の開始の両方）
cat > "$F/git" <<C
#!/bin/sh
case "\$*" in *archive*) [ ! -e "$T/dostop" ] || { rm -f "$T/dostop"; touch "$B/state/requested"; DEPLOY_PATH_PREFIX= $SH "$B/deploy.sh" stop >/dev/null; } ;; esac
exec /usr/bin/git "\$@"
C
chmod +x "$F/git"; echo v3 > "$D/index.html"; push v3; touch "$T/dostop"; dep run; gone "$B/state/active" "反映の途中の stop が効く"; is $RC 2 "止められたと分かる"; exists "$B/state/requested" "次の反映には入らない"
dep backup; token; touch "$T/dostop"; dep_tty accept "$TOK"; gone "$B/state/active" "初回の accept の途中で stop されたら、始めない"
token; dep_tty accept "$TOK"; exists "$B/state/active" "やり直せば始まる"
echo v4 > "$D/index.html"; push v4; token; touch "$T/dostop"; dep_tty accept "$TOK"; gone "$B/state/active" "動いている間の accept が、stop を取り消さない"; rm "$F/git"

echo "== 4. 反映中の push を落とさない／同時に2つ動かない"
start
cat > "$F/git" <<C
#!/bin/sh
if [ -e "$T/slow" ]; then case "\$*" in *archive*) rm -f "$T/slow"; touch "$T/in"; n=0; while [ ! -e "$T/go" ] && [ \$n -lt 100 ]; do sleep 0.1; n=\$((n+1)); done ;; esac; fi
exec /usr/bin/git "\$@"
C
chmod +x "$F/git"
echo v2 > "$D/index.html"; push v2; touch "$T/slow"
DEPLOY_PATH_PREFIX="$F" $SH "$B/deploy.sh" run > "$T/first.out" 2>&1 & BG=$!
for _ in $(seq 100); do [ -e "$T/in" ] && break; sleep 0.1; done
echo v3 > "$D/index.html"; push v3; dep run; is $RC 0 "2つめの通知は順番待ちで終わる"; has "続けて反映されます" "そう言う"
dep plan; is $RC 2 "動いている間は plan も待つ"
touch "$T/go"; wait $BG; is $? 0 "1つめが終わる"; body "$W/index.html" v3 "あとから来た push まで反映される"
rm "$F/git"
mkdir "$B/lock"; echo 999999 > "$B/lock/pid"; echo v4 > "$D/index.html"; push v4; dep run; body "$W/index.html" v4 "死んだ実行のロックは引き継ぐ"
mkdir "$B/lock"; echo $$ > "$B/lock/pid"; echo v5 > "$D/index.html"; push v5; dep run; body "$W/index.html" v4 "生きている実行のロックは奪わない"
touch -d '2 hours ago' "$B/lock"; dep run; body "$W/index.html" v4 "1時間を超えても、生きている実行からは奪わない"; is $RC 2 "止まったと分かる終了コードになる"
OUT=$(tail -1 "$T/slack.log"); has "1時間以上終わらない" "長すぎる反映は知らせる"
echo 'Mon Jan 1 00:00:00 2001' > "$B/lock/started"; dep run; body "$W/index.html" v5 "番号が使い回された別の実行なら、引き継いで進む"
# 途中でロックを取り替えられても、自分のものでなければ外さない
cat > "$F/git" <<C
#!/bin/sh
case "\$*" in *archive*) [ ! -e "$T/swap" ] || { rm -f "$T/swap"; echo other > "$B/lock/owner"; } ;; esac
exec /usr/bin/git "\$@"
C
chmod +x "$F/git"; touch "$T/swap"; dep run; exists "$B/lock" "ほかの実行のロックは外さない"; rm -rf "${B:?}/lock"; rm "$F/git"

echo "== 5. 途中の失敗を、成功と記録しない。続きができる"
start; OLD=$(cat "$B/state/deployed")
echo v2 > "$D/index.html"; echo 'c{}' > "$D/css/style.css"; echo z > "$D/css/z.css"; push v2
cat > "$F/mv" <<C
#!/bin/sh
for a in "\$@"; do last=\$a; done
if [ -e "$T/broken" ] && [ "\$last" = "$W/index.html" ]; then exit 1; fi
exec /usr/bin/mv "\$@"
C
chmod +x "$F/mv"; touch "$T/broken"
dep run;                      is $RC 3 "途中の失敗は終了コード3"; is "$(cat "$B/state/deployed")" "$OLD" "いまの版は前のまま"
OUT=$(cat "$B/deploy.log"); hasnt "$(git -C "$D" rev-parse --short HEAD) 追加" "記録に「反映しました」と残さない"
OUT=$(cat "$T/slack.log"); has "混ざっているおそれ" "混ざっている可能性を知らせる"; body "$W/index.html" v1 "半端な中身は見せない"
is "$(find "$W" -name '.deploy-tmp.*' | wc -l)" 0 "仮のファイルを残さない"
echo v3 > "$D/index.html"; push v3; dep run; is $RC 3 "直っていなければまた失敗"
rm "$T/broken"; dep run;      is $RC 0 "直れば続きから進む"; body "$W/index.html" v3 "最新になる"; body "$W/css/style.css" 'c{}' "ほかもそろう"
gone "$B/state/in-progress" "途中の印が消える"
# 強制終了：書いている途中で kill -9
start; echo v2 > "$D/index.html"; echo 'd{}' > "$D/css/style.css"; push v2
cat > "$F/mv" <<C
#!/bin/sh
for a in "\$@"; do last=\$a; done
/usr/bin/mv "\$@"; r=\$?
if [ "\$last" = "$W/css/style.css" ] && [ ! -e "$T/killed" ]; then touch "$T/killed"; kill -9 "\$PPID"; fi
exit \$r
C
chmod +x "$F/mv"; dep run; is "$([ $RC -gt 128 ] && echo killed)" killed "（書いている途中で強制終了させる）"
body "$W/index.html" v1 "片方だけ新しい状態になっている"
echo v3 > "$D/index.html"; echo 'e{}' > "$D/css/style.css"; push v3
dep run;                      is $RC 0 "次の push で続きから進む（自分が書いた分を直接変更と間違えない）"; body "$W/css/style.css" 'e{}' "最新になる"; body "$W/index.html" v3 "最新になる"
# 途中の印は、自分が変えようとした分だけを見逃す
start; echo v2 > "$D/index.html"; echo z > "$D/css/aa.css"; push v2
cat > "$F/mv" <<C
#!/bin/sh
for a in "\$@"; do last=\$a; done
case "\$last" in "$W"/*) case "\$2" in "$W"/*) echo inside >> "$T/inside" ;; esac; [ -z "\$(find "$W" -name '.*' ! -name .htaccess)" ] || echo tmp >> "$T/inside" ;; esac
if [ -e "$T/broken" ] && [ "\$last" = "$W/index.html" ]; then exit 1; fi
if [ -e "$T/swapdir" ] && [ "\$last" = "$B/state/in-progress" ]; then rm -f "$T/swapdir"; /usr/bin/mv "$W/css" "$T/css-real"; ln -s "$T/css-real" "$W/css"; fi
exec /usr/bin/mv "\$@"
C
chmod +x "$F/mv"; touch "$T/broken"; dep run; is $RC 3 "（途中で失敗させる）"; rm "$W/css/style.css" "$T/broken"; dep run
is $RC 2 "途中のとき、無関係なファイルが消されたら止まる"; gone "$W/css/style.css" "勝手に作り直さない"
gone "$T/inside" "公開フォルダの中に仮のファイルを作らない（PHP の中身が読めるのを防ぐ）"
# 1つも書けない失敗を繰り返しても控えが増えない・最初の控えは残る
start; conf BACKUP_KEEP 1; echo 'f{}' > "$D/css/style.css"; echo v2 > "$D/index.html"; push v2; cat > "$F/mv" <<C
#!/bin/sh
for a in "\$@"; do last=\$a; done
if [ -e "$T/broken" ] && [ "\$last" = "$W/index.html" ]; then exit 1; fi
exec /usr/bin/mv "\$@"
C
chmod +x "$F/mv"; touch "$T/broken"; dep run; is $RC 3 "（1つ目だけ書けて失敗させる）"; FIRST=$(grep -l 'a{}' "$B"/backups/*/files/css/style.css); C1=$(ls "$B/backups" | wc -l)
dep run; dep run; is "$(ls "$B/backups" | wc -l)" "$C1" "同じ失敗を繰り返しても控えが増えない"
rm "$T/broken"; dep run; is $RC 0 "直れば進む"; body "$FIRST" 'a{}' "元の中身がある最初の控えは、整理で消えない"
# まだ手を付けていない削除の予定を、自分がしたことと取り違えない
start; echo z > "$D/css/aa.css"; echo v2 > "$D/index.html"; push p1; cat > "$F/mv" <<C
#!/bin/sh
for a in "\$@"; do last=\$a; done
if [ -e "$T/broken" ] && [ "\$last" = "$W/index.html" ]; then exit 1; fi
exec /usr/bin/mv "\$@"
C
chmod +x "$F/mv"; touch "$T/broken"; dep run; is $RC 3 "（途中で失敗させる）"
(cd "$D"; git rm -q css/style.css); push p2; dep run; is $RC 3 "（削除の予定が加わっても、まだ1件も書けない）"
rm "$W/css/style.css"; (cd "$D"; git revert --no-edit HEAD >/dev/null; git push -q origin main); rm "$T/broken"; dep run
is $RC 2 "本番で人が消したファイルを、自分の削除と取り違えない"; gone "$W/css/style.css" "黙って作り直さない"
start; echo z > "$D/css/aa.css"; echo v2 > "$D/index.html"; push p1; touch "$T/broken"; printf '#!/bin/sh\nfor a in "$@"; do last=$a; done\n[ "$last" = "%s" ] && [ -e "%s" ] && exit 1\nexec /usr/bin/mv "$@"\n' "$W/index.html" "$T/broken" > "$F/mv"; chmod +x "$F/mv"
dep run; is $RC 3 "（途中で失敗させる）"; echo 'EXCLUDE=css' >> "$B/site.conf"; rm "$T/broken"; dep run; is $RC 0 "途中のときに対象外を足しても進める"; body "$W/css/aa.css" z "対象外にしたものは触らない"; body "$W/index.html" v2 "残りは反映される"
# 失敗が確定した削除・差し替えは、「自分がした」と記録に残さない
start; mkdir "$D/css/private"; echo n > "$D/css/private/n.html"; push p0; dep run; echo v2 > "$D/index.html"; (cd "$D"; git rm -q css/private/n.html); push p1
chmod 500 "$W/css/private"; dep run; is $RC 3 "（1件書けたあと、削除だけ失敗させる）"; body "$W/index.html" v2 "（先の1件は反映済み）"
chmod 700 "$W/css/private"; rm "$W/css/private/n.html"; (cd "$D"; git revert --no-edit HEAD >/dev/null; echo v2 > index.html; git commit -qam keep; git push -q origin main); dep run
is $RC 2 "失敗した削除のあとに人が消したファイルも、自分の削除と取り違えない"; gone "$W/css/private/n.html" "黙って公開し直さない"
start; mkdir "$D/css/private"; echo n > "$D/css/private/n.html"; push p0; dep run; echo v2 > "$D/css/a1.css"; (cd "$D"; git rm -q css/private/n.html); push p1
chmod 500 "$W/css/private"; dep run; is $RC 3 "（同じ失敗）"; chmod 700 "$W/css/private"; dep run; is $RC 0 "権限を直せば、続きの削除まで済む"; gone "$W/css/private/n.html" "消えている"
# 公開フォルダの中に別のディスクがある
start; mkdir "$D/css/deep"; echo n > "$D/css/deep/n.css"; push disk0; printf '#!/bin/sh\ncase "$2" in "%s") echo h; echo "/dev/other 1 1 1 1%% /other" ;; *) exec /usr/bin/df "$@" ;; esac\n' "$W/css" > "$F/df"; chmod +x "$F/df"
dep run; is $RC 2 "別のディスクの中に新しいフォルダを作る場合も止まる"; gone "$W/css/deep" "何も作らない"
start; echo 'h{}' > "$D/css/style.css"; push disk; printf '#!/bin/sh\ncase "$2" in "%s") echo h; echo "/dev/other 1 1 1 1%% /other" ;; *) exec /usr/bin/df "$@" ;; esac\n' "$W/css" > "$F/df"; chmod +x "$F/df"
dep run; is $RC 2 "中に別のディスクがあれば書かない"; body "$W/css/style.css" 'a{}' "何も変わらない"
start; echo 'g{}' > "$D/css/style.css"; echo n > "$D/css/new.css"; push link; cat > "$F/mv" <<C
#!/bin/sh
for a in "\$@"; do last=\$a; done
if [ ! -e "$T/swapped" ] && [ "\$last" = "$B/state/in-progress" ]; then touch "$T/swapped"; /usr/bin/mv "$W/css" "$T/css-real"; ln -s "$T/css-real" "$W/css"; fi
exec /usr/bin/mv "\$@"
C
chmod +x "$F/mv"; dep run; is $RC 2 "書く直前にフォルダがリンクに変わったら書かない"; gone "$T/css-real/new.css" "公開フォルダの外に書かない"; body "$T/css-real/style.css" 'a{}' "外のファイルを変えない"
gone "$B/state/in-progress" "1つも書いていなければ、途中の印も残さない"
# 控えが取れないなら書き始めない
start; echo v2 > "$D/index.html"; push v2; BEFORE=$(snap); chmod 500 "$B/backups"; dep run; R=$RC; chmod 700 "$B/backups"
is $R 2 "控えを作れないなら止まる"; is "$(snap)" "$BEFORE" "公開フォルダは変わらない"
start; mv "$T/origin.git" "$T/x.git"; dep run; is $RC 1 "取得できなければ止まる"; is "$(slacks)" 1 "知らせる"; mv "$T/x.git" "$T/origin.git"; dep run; is $RC 0 "直れば進む"

echo "== 6. おかしな版を止める"
start; for i in 1 2 3 4; do echo $i > "$D/css/$i.css"; done; push add; dep run
(cd "$D"; git rm -q css/1.css css/2.css css/3.css css/4.css); push del; BEFORE=$(snap); dep run
is $RC 2 "大量の削除は止まる"; is "$(snap)" "$BEFORE" "何も消えない"; token; dep_tty accept "$TOK"; is $RC 0 "人が認めれば進む"; gone "$W/css/1.css" "消える"
(cd "$D"; git reset -q --hard HEAD~2; echo other > index.html; git commit -qam force; git push -qf origin main); dep run; is $RC 2 "強制 push で枝分かれした版は止まる"
start; ln -s index.html "$D/css/link"; push link; dep run; is $RC 2 "リンクは上げない"
start; echo f > "$D/uploads"; (cd "$D"; git add uploads); push clash; dep run; is $RC 2 "フォルダと同じ名前のファイルは止まる"; body "$W/uploads/p.jpg" photo "フォルダの中は無事"
start; mkdir "$T/outside"; echo out > "$T/outside/o.html"; ln -s "$T/outside" "$W/lnk"; mkdir "$D/lnk"; echo in > "$D/lnk/o.html"; (cd "$D"; git add lnk); push lnk; dep run
is $RC 2 "リンクの先には書かない"; body "$T/outside/o.html" out "外のファイルは無事"
start; mkdir "$T/outside"; ln -s "$T/outside" "$W/lnk"; mkdir "$D/lnk"; echo in > "$D/lnk/new.html"; (cd "$D"; git add lnk); push lnk; dep run
is $RC 2 "リンクの先に新しいファイルも作らない"; gone "$T/outside/new.html" "外には何もできない"
start; conf EXCLUDE css; echo v2 > "$D/index.html"; push v2; dep run; is $RC 0 "あとから対象外を足せる"; body "$W/css/style.css" 'a{}' "対象外にしたものを本番から消さない"
echo hand > "$W/css/style.css"; sed -i '/^EXCLUDE=css$/d' "$B/site.conf"; dep run; is $RC 2 "対象外をやめたとき、本番と違えば止まる"; body "$W/css/style.css" hand "黙って上書きしない"
echo 'a{}' > "$W/css/style.css"; dep run; is $RC 0 "同じなら、また管理の対象になる"; (cd "$D"; git rm -q css/style.css); push rmcss; dep run; gone "$W/css/style.css" "その後の削除も反映される"

echo "== 7. 全体バックアップ"
setup; echo "<?php" > "$W/wp-config.php"; dep backup; is $RC 2 "WordPress はデータベースなしでは進まない"
echo 'CREATE TABLE x' > "$T/db.sql"; echo nothing > "$T/bad.sql"; echo 'CREATE TABLE x' > "$W/db.sql"
dep backup --db "$T/bad.sql"; is $RC 1 "書き出しに見えないものは断る"; dep backup --db "$W/db.sql"; is $RC 1 "公開フォルダの中に置いた書き出しは断る"; rm "$W/db.sql"
dep backup --db "$T/db.sql"; is $RC 0 "データベースつきで取れる"; exists "$(ls "$B"/full-backup/*/db/db.sql)" "書き出しも一緒に保管する"
echo 'CREATE TABLE x' | gzip > "$T/docroot.tar.gz"; dep backup --db "$T/docroot.tar.gz"; is $RC 0 "（書き出しが docroot.tar.gz という名前でも）"
OUT=$(tar tzf "$(sed -n 's/^file=//p' "$B/state/backup-ok")" 2>&1); has "./index.html" "公開フォルダのバックアップを上書きしない"
is "$(stat -c %a "$B/full-backup")" 700 "ほかの利用者から読めない"
setup; echo x > "$W/noread"; chmod 000 "$W/noread"; dep backup; is $RC 2 "読めないファイルがあれば失敗にする"; is "$(ls "$B/full-backup" | wc -l)" 0 "失敗した分は残さない"; chmod 644 "$W/noread"
setup; cat > "$F/tar" <<C
#!/bin/sh
/usr/bin/tar "\$@" || exit 1
case \$1 in x*) if [ -f css/style.css ]; then echo broken > css/style.css; touch -d '1 hour ago' css/style.css; fi ;; esac
C
chmod +x "$F/tar"; dep backup; is $RC 2 "展開した中身が1件でも違えば失敗にする"; has "一致しません" "理由を言う"; gone "$B/state/backup-ok" "済みの記録を残さない"
setup; mv "$W" "$T/old-www"; mkdir "$W"; dep backup; is $RC 0 "空の公開フォルダ（新しい検証用）でも始められる"; token; dep_tty accept "$TOK"; is $RC 0 "空から反映できる"; body "$W/index.html" v1 "ファイルが入る"
setup; mkdir "$W/empty"; ln -s index.html "$W/ln"; dep backup; is $RC 0 "空のフォルダとリンクがあっても取れる"
faketar(){ printf '#!/bin/sh\n%s\n' "$1" > "$F/tar"; chmod +x "$F/tar"; }
faketar '/usr/bin/tar "$@" || exit 1; case $1 in x*) ln -sf other ln ;; esac'; dep backup; is $RC 2 "リンクの先が違えば失敗にする"
faketar '/usr/bin/tar "$@" || exit 1; case $1 in x*) rmdir empty ;; esac'; dep backup; is $RC 2 "空のフォルダが抜けても失敗にする"
faketar 'case $1 in c*) /usr/bin/tar czf "$2" --exclude=./css/style.css .; rm -f css/style.css; echo "tar: write error" >&2; exit 2 ;; esac; exec /usr/bin/tar "$@"'; dep backup; is $RC 2 "固めるのに失敗したら、展開できても成功にしない"
faketar '/usr/bin/tar "$@" || exit 1; case $1 in x*) rmdir "'"$W"'/empty"; echo f > "'"$W"'/empty" ;; esac'; dep backup; is $RC 2 "フォルダがファイルに変わったら、やり直しにする"; rm "$W/empty"; mkdir "$W/empty"
touch -d '1 year ago' "$T/oldfile"; faketar '/usr/bin/tar "$@" || exit 1; case $1 in x*) cp -p "'"$T"'/oldfile" "'"$W"'/added.html" ;; esac'; dep backup; is $RC 2 "取っている間に増えたものがあれば、やり直しにする"; has "added.html" "名前を出す"; rm "$W/added.html"
faketar 'case $1 in c*) /usr/bin/tar "$@"; echo "tar: ./a.log: file changed as we read it" >&2; exit 1 ;; esac; exec /usr/bin/tar "$@"'; dep backup; is $RC 0 "ログが変わっただけなら続ける"
start; rm -rf "${B:?}/state"; dep backup; touch -d '3 days ago' "$B/state/backup-ok"; token; dep_tty accept "$TOK"; is $RC 2 "古いバックアップでは始められない"
setup; echo 1 > "$W/data.csv"; dep check; has "data.csv" "check が、読めると困るファイルを挙げる"

echo "== 8. 設定の誤り"
setup; chmod 644 "$B/site.conf"; dep check; is $RC 1 "ほかの利用者から読める設定は断る"
setup; conf DOCROOT "$T/home"; dep check; is $RC 1 "公開フォルダの中に置いていたら断る"
setup; conf DOCROOT /; dep check; is $RC 1 "/ は断る"
setup; conf BRANCH CHANGE_ME; dep check; is $RC 1 "未記入は断る"
setup; echo 'TYPO=1' >> "$B/site.conf"; dep check; is $RC 1 "知らない名前は断る"
setup; echo 'EXCLUDE=*' >> "$B/site.conf"; dep check; is $RC 1 "全部を対象外にする書き方は断る"
setup; sed -i 's/$/\r/' "$B/site.conf"; dep check; is $RC 0 "Windows の改行でも読める"
setup; conf SITE_NAME '$(touch '"$T"'/pwned)'; dep check; gone "$T/pwned" "設定の中身を命令として実行しない"
setup; conf SLACK_WEBHOOK_URL ''; dep check; is $RC 1 "知らせ先が無ければ断る"

start; chmod 644 "$B/site.conf"; dep run; is $RC 1 "始めたあとの設定の誤りで止まる"; is "$(slacks)" 1 "設定の誤りも知らせる（前に読めた知らせ先を使う）"; dep run; is "$(slacks)" 1 "同じ誤りは1回だけ"
chmod 600 "$B/site.conf"; echo 'TYPO=1' >> "$B/site.conf"; dep run; OUT=$(cat "$T/slack.log"); has "知らない名前" "別の誤りは改めて知らせる"; has "試験サイト" "どのサイトかが分かる"
cp "$B/site.conf" "$T/conf.bak"; sed -i '/^TYPO/d' "$B/site.conf"; conf SLACK_WEBHOOK_URL ''; BN=$(slacks); dep run; is $RC 1 "始めたあとに知らせ先を消しても、黙って続けない"
is "$(slacks)" $((BN+1)) "知らせ先を消したことを、前の知らせ先へ知らせる"; cp "$T/conf.bak" "$B/site.conf"
sed -i '/^TYPO/d' "$B/site.conf"; dep run; is $RC 0 "直れば進む"; OUT=$(tail -1 "$T/slack.log"); has "元に戻りました" "直ったことを知らせる"
start; echo 'TYPO=1' >> "$B/site.conf"; dep stop; is $RC 0 "設定が壊れていても stop は効く"; gone "$B/state/active" "止まっている"

echo "== 9. 知らせ"
start; echo hand > "$W/index.html"; dep run
OUT=$(cat "$T/curl.args"); hasnt SECRETPART "Slack の URL をコマンドの引数に載せない"; OUT=$(cat "$T/curl.conf"); has SECRETPART "URL は標準入力で渡す"
if python3 -c 'import json,sys; [json.loads(l) for l in open(sys.argv[1],encoding="utf-8")]' "$T/slack.log"; then ok "正しい JSON を送る"; else ng "正しい JSON を送る" "$(cat "$T/slack.log")"; fi
OUT=$(cat "$B/deploy.log" "$B/state/halted"); hasnt SECRETPART "記録に秘密を残さない"
start; touch "$T/slack.down"; echo hand > "$W/index.html"; dep run; is $RC 2 "知らせに失敗しても止まる判断は変わらない"
rm "$T/slack.down"; dep run; is "$(slacks)" 2 "送れなかった知らせは、次の実行で送り直す"
start; touch "$T/slack.down"; conf MAIL_TO a@example.invalid; echo hand > "$W/index.html"; dep run; OUT=$(cat "$T/mail.log"); has "index.html" "Slack が駄目ならメールで送る"

echo "== 10. GitHub からの通知の受け口"
start; sed "s|'CHANGE_ME'|'$B'|" "$SRC/deploy-webhook.php" > "$W/deploy-webhook.php"
PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')
DEPLOY_PATH_PREFIX="$F" php -S "127.0.0.1:$PORT" -t "$W" > "$T/php.log" 2>&1 & WEBPID=$!
for _ in $(seq 50); do /usr/bin/curl -s -o /dev/null "http://127.0.0.1:$PORT/index.html" && break; sleep 0.1; done
hook(){ # $1=イベント $2=本文 $3=署名に使う合言葉
  _s=$(printf '%s' "$2" | openssl dgst -sha256 -hmac "$3" | sed 's/.* //')
  OUT=$(printf '%s' "$2" | /usr/bin/curl -s -w ' %{http_code}' -H "X-GitHub-Event: $1" -H "X-Hub-Signature-256: sha256=$_s" -H 'Content-Type: application/json' --data-binary @- "http://127.0.0.1:$PORT/deploy-webhook.php" | tr '\n' ' '); }
MAIN='{"ref":"refs/heads/main"}'
OUT=$(/usr/bin/curl -s -w ' %{http_code}' "http://127.0.0.1:$PORT/deploy-webhook.php"); has 405 "ブラウザで開いても動かない"
head -c 26214401 /dev/zero > "$T/big"; OUT=$(/usr/bin/curl -s -w ' %{http_code}' -H 'Content-Type: application/json' -H 'Expect:' --data-binary "@$T/big" "http://127.0.0.1:$PORT/deploy-webhook.php"); has 413 "大きすぎる本文は断る"; rm "$T/big"
echo v2 > "$D/index.html"; push v2
hook push "$MAIN" wrong-secret-wrong-secret-wrong-secret; has 401 "合言葉が違えば断る"
OUT=$(/usr/bin/curl -s -w ' %{http_code}' -H 'X-GitHub-Event: push' -d "$MAIN" "http://127.0.0.1:$PORT/deploy-webhook.php"); has 401 "署名が無ければ断る"
hook ping '{}' $SECRET; has "pong  200" "登録時の確認に答える"
hook push '{"ref":"refs/heads/develop"}' $SECRET; has 202 "別の枝は無視する"; body "$W/index.html" v1 "ここまで本番は変わらない"
hook push "$MAIN" $SECRET; has "ok  200" "main への push で動く"; body "$W/index.html" v2 "反映される"
echo hand > "$W/index.html"; echo v3 > "$D/index.html"; push v3; hook push "$MAIN" $SECRET; has "stopped  500" "止まったら GitHub 側にも失敗と出る"; hasnt index.html "応答に中身を出さない"
conf WEBHOOK_SECRET short; hook push "$MAIN" short; has 500 "短い合言葉では動かない"
kill "$WEBPID" 2>/dev/null; wait "$WEBPID" 2>/dev/null; WEBPID=
}

for SH in ${TEST_SHELLS:-dash bash}; do [ "$SH" = bash ] && SH="bash --posix"; suite; done
echo
echo "合計: 合格 $P ／ 不合格 $N"
[ "$N" -eq 0 ]
