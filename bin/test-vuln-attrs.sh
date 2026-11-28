#!/usr/bin/env bash
# bin/vuln-attrs.py（hana-tools の設定項目から脆弱性チェックの相手を取り出す）の回帰テスト。
#
# 契機＝便 147eaa（社長ご承認 2026-11-24）。正が servers.md から hana-tools の設定項目へ移った。
# ★この切り替えで静かに壊れる形★
#   ① API が落ちたのに「ソフト0件」と読み、毎朝「該当なし」で黙る
#   ② 版が空のサーバーを相手から外し、告知が出た日に「台帳に無い」ことにして黙る
#   ③ 共有の列をプロジェクトの数だけ数えて、同じサーバーを10回報告する（本物が埋もれる）
#   ④ 新しい version 列を足したのにチェックされない
#   ⑤ チェックが落ちた朝が「該当なしの朝」と同じ沈黙に見える（cron の入口）
# ネットワークには出ない。実在の会社名・サーバー名は使わない。
#
# 触ったら必ず流すこと：bash bin/test-vuln-attrs.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$PROJ/bin/vuln-attrs.py"
[ -f "$SRC" ] || { echo "❌ vuln-attrs.py が無い" >&2; exit 2; }
P=0; N=0
ok() { P=$((P+1)); echo "  ✅ $1"; }
ng() { N=$((N+1)); echo "  ❌ $1"; [ $# -ge 2 ] && echo "      → $2"; }
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT

python3 - "$T" <<'PY'
import json, sys
T = sys.argv[1]
col = lambda i, n, t, s: {"id": i, "name": n, "type": t, "scope": s, "options": [], "is_hidden": False}
defs = [
  {"id": 1, "name": "サーバー（本番）", "key_label": "サーバー名", "columns": [
      col(2, "種別", "select", "shared"), col(5, "OS", "version", "shared"),
      col(6, "nginx", "version", "shared"), col(9, "状態", "select", "shared"),
      col(29, "PHP（使用中）", "version", "individual"), col(30, "PHP（併存）", "text", "individual"),
      col(77, "なぞのソフト", "version", "shared"),            # 知らない version 列（製品を判定できない）
      col(78, "Apache の版", "version", "shared"),             # 知らない ID だが名前から読める
   ], "keys": [{"id": 101, "name": "alpha-prod"}, {"id": 102, "name": "beta-prod"},
               {"id": 103, "name": "gone-prod"}, {"id": 104, "name": "unused-key"},
               {"id": 105, "name": "apache-only"}]},
  {"id": 3, "name": "サイト", "key_label": None, "columns": [
      col(22, "CMS", "select", "individual"), col(23, "WordPress", "version", "individual"),
      col(28, "状態", "select", "individual")], "keys": []},
]
def row(pid, pname, cname, key=None, **cells):
    return {"project": {"id": pid, "project_name": pname, "site_url": None},
            "client": {"id": pid, "client_name": cname},
            "keys": {"1": key, "3": None},
            "cells": {k.lstrip("c"): {"value": v, "date": None, "comment": None} for k, v in cells.items()}}
A = {"id": 101, "name": "alpha-prod"}; B = {"id": 102, "name": "beta-prod"}
G = {"id": 103, "name": "gone-prod"}; AP = {"id": 105, "name": "apache-only"}
table = [
  # alpha-prod：3つのプロジェクトが同じサーバーに載る（共有の列は1回だけ数える）
  row(1, "サイトA", "アルファ商事", A, c5="Ubuntu 24.04", c6="1.24.0-2ubuntu7.5", c9="稼働", c29="8.3.36", c30="8.1.34, 7.4.33"),
  row(2, "サイトB", "ベータ工業",   A, c5="Ubuntu 24.04", c6="1.24.0-2ubuntu7.5", c9="稼働", c29="7.4.33"),
  row(3, "サイトC", "ガンマ社",     A, c5="Ubuntu 24.04", c6="1.24.0-2ubuntu7.5", c9="稼働"),          # PHP が空
  # beta-prod：nginx も OS も空＝要確認
  row(4, "サイトD", "デルタ社", B, c9="稼働", c29="要確認"),
  # gone-prod：解約済み＝突き合わせない
  row(5, "サイトE", "イプシロン社", G, c5="Ubuntu 20.04", c6="1.18.0", c9="解約済み", c29="5.6.40"),
  # apache-only：nginx は使っていないと確かめてある
  row(6, "サイトF", "ゼータ社", AP, c5="Ubuntu 24.04", c6="なし", c9="稼働", c78="2.4.58", c29="8.2.35"),
  # サーバーにひもづかないプロジェクト（共用・アカウント不明）にも PHP が入っている
  row(7, "サイトG", "エータ社", None, c29="5.6.40"),
  # サーバーにも付かず PHP も空＝台帳に載っていないのと同じ（要確認に出さない）
  row(8, "社内の作業", "自社", None),
  # WordPress：CMS が WordPress なのに版が空＝要確認／版あり＝使える／サイト閉鎖＝外す
  row(9,  "サイトH", "シータ社", None, c22="WordPress"),
  row(10, "サイトI", "イオタ社", None, c22="WordPress", c23="6.4.7"),
  row(11, "サイトJ", "カッパ社", None, c22="WordPress", c23="5.0.1", c28="閉鎖", c29="7.0.33"),
]
json.dump({"success": True, "data": defs}, open(T + "/defs.json", "w"), ensure_ascii=False)
json.dump({"success": True, "data": table}, open(T + "/table.json", "w"), ensure_ascii=False)
json.dump({"success": False, "message": "Unauthenticated."}, open(T + "/fail.json", "w"))
json.dump({"success": True, "data": {"oops": 1}}, open(T + "/notlist.json", "w"))
json.dump({"success": True, "data": []}, open(T + "/empty.json", "w"))
open(T + "/broken.json", "w").write("{ not json")
PY

run() { python3 "$SRC" --json --defs "${1:-$T/defs.json}" --table "${2:-$T/table.json}" 2>&1; }
q() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
OUT="$(run)"
has() { printf '%s' "$OUT" | q "$1"; }

echo "=== 出す形は vuln-ledger.py と同じ（vuln-check.py を変えずに読み先だけ替える）==="
[ "$(has "d['ok']")" = "True" ] && ok "正常に読める" || ng "読めない" "$OUT"
[ "$(has "all(k in d for k in ('items','superseded','unsure','unreadable','summary'))")" = "True" ] \
  && ok "items／superseded／unsure／unreadable／summary を持つ" || ng "形が違う"
[ "$(has "all(all(k in i for k in ('section','id','owner','column','product','version','distro_patched')) for i in d['items'])")" = "True" ] \
  && ok "items の各行が突き合わせに要る欄を持つ" || ng "items の欄が足りない"
[ "$(has "d['source']")" = "attrs" ] && ok "読み先が hana-tools だと分かる印を持つ" || ng "source が無い"

echo
echo "=== ★共有の列はサーバーごとに1回だけ ==="
[ "$(has "len([i for i in d['items'] if i['product']=='nginx'])")" = "1" ] \
  && ok "★3プロジェクトが載るサーバーの nginx を1回だけ数える（3回報告しない）" \
  || ng "nginx を重ねて数えた" "$(has "[(i['id'],i['version']) for i in d['items'] if i['product']=='nginx']")"
[ "$(has "[i['id'] for i in d['items'] if i['product']=='nginx']")" = "['alpha-prod']" ] \
  && ok "サーバー名（キーの名前）で出す" || ng "名前が違う"
[ "$(has "[i['owner'] for i in d['items'] if i['product']=='nginx'][0]")" = "アルファ商事・ベータ工業・ガンマ社" ] \
  && ok "そのサーバーに載るお客様を並べる（どなたに関わるかが分かる）" || ng "持ち主が違う" "$(has "[i['owner'] for i in d['items'] if i['product']=='nginx']")"
[ "$(has "[i['distro_patched'] for i in d['items'] if i['product']=='nginx']")" = "[True]" ] \
  && ok "ディストリのパッチ版に印を付ける（上流の版だけで可否を決めない）" || ng "パッチ版の印が無い"
[ "$(has "sorted(set(i['version'] for i in d['items'] if i['product']=='Ubuntu'))")" = "['24.04']" ] \
  && ok "OS 列は値から製品を読む（Ubuntu 24.04）" || ng "OS を読めない" "$(has "d['summary']")"

echo
echo "=== ★版が空・不明は要確認（該当なしに倒さない）==="
[ "$(has "sorted(u['id'] for u in d['unsure'] if u.get('product')=='nginx')")" = "['beta-prod']" ] \
  && ok "★nginx の列が空のサーバーを要確認に出す（製品名つき＝告知が出た日に相手になる）" \
  || ng "空の nginx を落とした" "$(has "[(u['id'],u.get('product')) for u in d['unsure']]")"
[ "$(has "[u['id'] for u in d['unsure'] if u['column']=='OS']")" = "['beta-prod']" ] \
  && ok "OS が空のサーバーも要確認" || ng "空の OS を落とした"
[ "$(has "len([u for u in d['unsure'] if u['raw']=='要確認' and u.get('product')=='PHP'])")" = "1" ] \
  && ok "★「要確認」と書かれた PHP を要確認に出す（版として読まない）" || ng "「要確認」を取りこぼした"
[ "$(has "[u['id'] for u in d['unsure'] if u['column']=='PHP（使用中）' and u['raw']=='']")" = "['サイトC＠alpha-prod']" ] \
  && ok "★サーバーに載っているのに PHP が空のプロジェクトを要確認に出す" || ng "空の PHP の扱いが違う" "$(has "[u['id'] for u in d['unsure'] if u['column']=='PHP（使用中）']")"
[ "$(has "any('社内の作業' in u['id'] for u in d['unsure'])")" = "False" ] \
  && ok "サーバーにも付かず PHP も空のプロジェクトは出さない（全プロジェクトを要確認にしない）" || ng "無関係なプロジェクトを要確認に出した"
[ "$(has "[u['id'] for u in d['unsure'] if u['column']=='WordPress']")" = "['サイトH']" ] \
  && ok "CMS が WordPress なのに版が空なら要確認" || ng "WordPress の空を落とした"
[ "$(has "any(u['column']=='PHP（併存）' for u in d['unsure'])")" = "False" ] \
  && ok "併存の欄が空なのは普通＝要確認にしない" || ng "併存の空を要確認にした"

echo
echo "=== PHP はプロジェクトごと・キーなしの行も読む ==="
[ "$(has "sorted(i['version'] for i in d['items'] if i['product']=='PHP' and 'サイトA' in i['id'])")" = "['7.4.33', '8.1.34', '8.3.36']" ] \
  && ok "★使用中と併存（カンマ区切り）を全部 相手にする" || ng "併存を読めない" "$(has "[(i['id'],i['version']) for i in d['items'] if i['product']=='PHP']")"
[ "$(has "[i['version'] for i in d['items'] if i['id']=='サイトG']")" = "['5.6.40']" ] \
  && ok "★サーバーにひもづかないプロジェクトの PHP も読む（共用・アカウント不明）" || ng "キーなしの行を落とした"
[ "$(has "[i['version'] for i in d['items'] if i['product']=='WordPress']")" = "['6.4.7']" ] \
  && ok "WordPress の版を読む" || ng "WordPress を読めない"

echo
echo "=== 使っていない・やめた、は相手にしない ==="
[ "$(has "any(x.get('id')=='apache-only' and x.get('product')=='nginx' for x in d['items']+d['unsure'])")" = "False" ] \
  && ok "★「なし」と書かれた nginx は相手にしない（空欄とは別＝確かめた人が書いたときだけ外す）" || ng "「なし」を相手にした"
[ "$(has "any(x['id']=='gone-prod' for x in d['items']+d['unsure'])")" = "False" ] \
  && ok "状態が「解約済み」のサーバーは突き合わせない" || ng "解約済みを相手にした"
[ "$(has "sorted(s['id'] for s in d['superseded'])")" = "['gone-prod', 'gone-prod', 'サイトJ', 'サイトJ']" ] \
  && ok "外したものは superseded に残す（黙って消さない）" || ng "外したものの記録が違う" "$(has "sorted(s['id'] for s in d['superseded'])")"
[ "$(has "any('サイトE' in i['id'] and i['product']=='PHP' for i in d['items'])")" = "True" ] \
  && ok "サーバーが解約済みでも、プロジェクトの PHP はサイトの状態で決める（別の軸）" || ng "PHP の扱いが違う"

echo
echo "=== ★新しい列を黙って無視しない ==="
[ "$(has "[u['column'] for u in d['unreadable'] if '判定できない' in u['reason']]")" = "['なぞのソフト']" ] \
  && ok "★製品を判定できない version 列を unreadable に出す（足したのにチェックされない、を作らない）" \
  || ng "知らない列を黙って無視した" "$(has "d['unreadable']")"
[ "$(has "[(i['id'],i['version']) for i in d['items'] if i['product']=='Apache']")" = "[('apache-only', '2.4.58')]" ] \
  && ok "知らない ID でも、列の名前から製品が読めれば相手にする" || ng "名前から読めない" "$(has "d['summary']")"
[ "$(has "[o['id'] for o in d['orphan_keys']]")" = "['unused-key']" ] \
  && ok "プロジェクトにひもづいていないサーバーを申告する（横断表に出ない＝値を読めない）" || ng "ひもづかないキーを申告しない" "$(has "d['orphan_keys']")"

echo
echo "=== ★取れなかったことを「ソフト0件」と言わない ==="
for f in fail notlist broken; do
  o="$(run "$T/$f.json" "$T/table.json")"; python3 "$SRC" --json --defs "$T/$f.json" --table "$T/table.json" >/dev/null 2>&1; rc=$?
  [ "$(printf '%s' "$o" | q "d['ok']" 2>/dev/null)" = "False" ] && [ "$rc" != "0" ] \
    && ok "★定義が $f：ok:false・終了コード≠0" || ng "★定義が $f なのに成功で返した" "rc=$rc $o"
  o="$(run "$T/defs.json" "$T/$f.json")"; python3 "$SRC" --json --defs "$T/defs.json" --table "$T/$f.json" >/dev/null 2>&1; rc=$?
  [ "$(printf '%s' "$o" | q "d['ok']" 2>/dev/null)" = "False" ] && [ "$rc" != "0" ] \
    && ok "★横断表が $f：ok:false・終了コード≠0" || ng "★横断表が $f なのに成功で返した" "rc=$rc $o"
done
o="$(run "$T/empty.json" "$T/table.json")"
[ "$(printf '%s' "$o" | q "d['ok']")" = "False" ] && ok "★定義が0件（消えた）を「ソフト0件」と読まない" || ng "定義0件を成功にした" "$o"

echo
echo "=== vuln-check.py の既定の読み先 ==="
W="$T/w"; mkdir -p "$W/bin" "$W/data/vuln-check/cache/nvd"
cp "$PROJ/bin/vuln-check.py" "$PROJ/bin/vuln-ledger.py" "$PROJ/bin/vuln-attrs.py" "$W/bin/"
chk() { ( cd "$W" && env "$@" python3 bin/vuln-check.py check --no-net --today 2026-11-28 2>&1 ); }
o="$(chk VULN_ATTRS_DEFS="$T/defs.json" VULN_ATTRS_TABLE="$T/table.json")"
case "$o" in *"beta-prod"*) ok "★--ledger を付けなければ hana-tools の設定項目を読む" ;; *) ng "既定で設定項目を読んでいない" "$o" ;; esac
( cd "$W" && VULN_ATTRS_DEFS="$T/fail.json" VULN_ATTRS_TABLE="$T/table.json" python3 bin/vuln-check.py check --no-net --today 2026-11-28 >/dev/null 2>&1 ); rc=$?
[ "$rc" != "0" ] && ok "★設定項目を読めない朝は異常終了する（「該当候補はありません」と言わない）" || ng "読めないのに正常終了した"
printf '| サーバー | お客様 | OS / Web |\n|---|---|---|\n| md-only | ミュー社 | Nginx 1.20.1 |\n' > "$W/ledger.md"
# ★設定項目の差し替えを与えたまま --ledger を付ける★＝それでも設定項目側（beta-prod）が出なければ、
#   Markdown 台帳を読んでいる。
o="$( cd "$W" && VULN_ATTRS_DEFS="$T/defs.json" VULN_ATTRS_TABLE="$T/table.json" python3 bin/vuln-check.py check --no-net --today 2026-11-28 --ledger "$W/ledger.md" 2>&1 )"; rc=$?
case "$o" in *"beta-prod"*) ng "--ledger を付けても設定項目を読んでいる" "$o" ;;
  *) [ "$rc" = "0" ] && ok "--ledger を付ければ従来の Markdown 台帳を読む（見比べ用）" || ng "--ledger で落ちる" "$o" ;; esac
o="$( cd "$W" && cp "$W/ledger.md" "$W/data/management-servers.md" 2>/dev/null; VULN_LEDGER_SOURCE=md VULN_ATTRS_DEFS="$T/fail.json" VULN_ATTRS_TABLE="$T/fail.json" python3 bin/vuln-check.py check --no-net --today 2026-11-28 2>&1 )"
case "$o" in *"hana-tools の設定項目を読めません"*) ng "VULN_LEDGER_SOURCE=md でも設定項目を読みに行く" "$o" ;;
  *) ok "VULN_LEDGER_SOURCE=md で既定を従来の台帳へ戻せる（切り戻しの口）" ;; esac

echo
echo "=== ★cron の入口：チェックが落ちた朝を黙らない ==="
C="$T/c"; mkdir -p "$C/bin" "$C/data/vuln-check"
cp "$PROJ/bin/vuln-tick.sh" "$C/bin/"
cat > "$C/bin/slack.sh" <<SL
#!/usr/bin/env bash
cat >> "$C/slack.body"; echo CALL >> "$C/slack.calls"
SL
mkcheck() { cat > "$C/bin/vuln-check.py" <<PYS
import sys
sys.exit(0 if sys.argv[1] == "fetch" else $1)
PYS
}
mkcheck 1; rm -f "$C/slack.calls" "$C/slack.body"; bash "$C/bin/vuln-tick.sh"
[ "$(wc -l < "$C/slack.calls" 2>/dev/null || echo 0)" = "1" ] && ok "★check が異常終了したら Slack へ1回知らせる" || ng "落ちた朝に黙った"
grep -q "「該当なし」ではありません" "$C/slack.body" 2>/dev/null && ok "★「該当なし」ではないと書く（沈黙と区別が付く）" || ng "文面に区別が無い"
grep -q "異常終了" "$C/data/vuln-check/check.log" && ok "ログにも残す" || ng "ログに残らない"
mkcheck 0; rm -f "$C/slack.calls" "$C/slack.body"; bash "$C/bin/vuln-tick.sh"
[ ! -f "$C/slack.calls" ] && ok "★正常に終わった朝は何も足さない（該当なしの日は黙る、を壊さない）" || ng "正常な朝にも Slack を打った"

echo
printf '合計: 合格 %s ／ 不合格 %s\n' "$P" "$N"
[ "$N" -eq 0 ]
