#!/usr/bin/env bash
# bin/vuln-check.py（毎朝の脆弱性チェック）の回帰テスト。
#
# 契機＝2026-11-20、便 M-20261119T173506-management-ef1ebb ②。
# testing.md §2 の条件①②③すべてに当たる＝**無人で回す・状態を書く・判定を持つ**。
# 守りたい不変条件：
#   (1) 🔴 **本文（description）で製品を当てない**。初回実行で「架空カルテの
#       portal_custom_report.php の脆弱性」が PHP 本体の件として台帳60サイトに
#       配られた（46件すべて誤検知）。誤検知は信用を壊し、本物が埋もれる。
#   (2) 🔴 **別製品を同じ名前で当てない**（Apache Struts ≠ Apache HTTP Server、
#       WordPress プラグイン ≠ WordPress 本体、phpMyAdmin ≠ PHP）。
#   (3) 🔴 **「該当なし」に倒さない**。版が台帳に無いソフト（nginx 等）も相手にする
#       ＝版が無いことを理由に黙ると、告知が出た日に取りこぼす（実際に1件落とした）。
#   (4) critical / high だけ報告する。深刻度が引けないものは**捨てずに要確認**で出す。
#   (5) 警報の間引き＝同じ件を毎朝鳴らさない／**送信に失敗した日は既報にしない**／
#       対応済みにしたら鳴り止む。
#   (6) Slack は **critical だけ**（2026-11-20 社長ご指示）。
#   (7) 外部への書き込み（ToDo）は `--todo` を明示したときだけ。
#   (8) 該当が無い日は**何も送らない**（黙る）。
#   (9) 実 API・実 Slack・実 hana-tools へ出ない（全部スタブ）。
# ⚠️ 架空の告知・架空の台帳だけを使う（実在の取引先名を書かない）。
# 触ったら必ず流すこと：bash bin/test-vuln-check.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for f in vuln-check.py vuln-ledger.py; do
  [ -f "$PROJ/bin/$f" ] || { echo "❌ 道具が無い: bin/$f" >&2; exit 2; }
done

T="$(mktemp -d)"
case "$T" in /tmp/*) ;; *) echo "❌ 作業先が /tmp の外: $T" >&2; exit 2 ;; esac
trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/bin" "$T/data/vuln-check/cache/nvd" "$T/rec" "$T/config"
# 起票の名義（agent）と担当（president）。架空の番号＝本番の番号をテストに置かない
cat > "$T/config/comms-members.json" <<'CM'
{"hana_user_ids": {"president": 992, "agent": 991, "staff": [993]}}
CM
cp "$PROJ/bin/vuln-check.py" "$PROJ/bin/vuln-ledger.py" "$T/bin/"
REC="$T/rec"; export REC
CACHE="$T/data/vuln-check/cache"
TOOL="$T/bin/vuln-check.py"
STATEF="$T/data/vuln-check/state.json"
TODAY=2026-11-20
# 記録の消し方は1箇所に寄せる（$REC が空のとき `/` を消さないよう :? を付ける）
clear_rec(){ rm -f "${REC:?}"/*; }

# --- 外へ出る口は全部スタブ（呼ばれたことと本文を記録する）----------------------
ok_mailbox(){
  cat > "$T/bin/mailbox.sh" <<'MB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$REC/mailbox.argv"
cat >> "$REC/mailbox.body"
MB
  chmod +x "$T/bin/mailbox.sh"
}
ok_mailbox
cat > "$T/bin/slack.sh" <<'SL'
#!/usr/bin/env bash
# ★呼び出し回数は別ファイルで数える★＝本文は複数行なので、argv の行数では数えられない
echo CALL >> "$REC/slack.calls"
printf '%s\n' "$*" >> "$REC/slack.argv"
SL
# ★スタブは本物の応答の形をまねること★＝`{"success":true}` だけを返すスタブだと、
#   項目名を間違えて 422 で弾かれていても全部緑のままになる（2026-11-23 実発生）。
ok_hana(){
  cat > "$T/bin/hana-api.sh" <<'HA'
#!/usr/bin/env bash
echo CALL >> "$REC/hana.calls"
printf '%s\n' "$*" >> "$REC/hana.argv"
echo '{"success":true,"data":{"id":5555,"next_work_date":"2026-11-20"}}'
HA
  chmod +x "$T/bin/hana-api.sh"
}
# 422（項目名違い・必須漏れ）。★curl の出力をそのまま流すので終了コードは 0★
ng_hana(){
  cat > "$T/bin/hana-api.sh" <<'HA'
#!/usr/bin/env bash
echo CALL >> "$REC/hana.calls"
printf '%s\n' "$*" >> "$REC/hana.argv"
echo '{"message":"user id は必須です (and 1 more error)","errors":{"user_id":["user id は必須です"]}}'
exit 0
HA
  chmod +x "$T/bin/hana-api.sh"
}
# 作れたが作業日が落ちた（朝の一覧に出ない）
nodate_hana(){
  cat > "$T/bin/hana-api.sh" <<'HA'
#!/usr/bin/env bash
echo CALL >> "$REC/hana.calls"
printf '%s\n' "$*" >> "$REC/hana.argv"
echo '{"success":true,"data":{"id":5556,"next_work_date":null}}'
HA
  chmod +x "$T/bin/hana-api.sh"
}
ok_hana
chmod +x "$T/bin/slack.sh"

P=0; N=0
say_ok(){ P=$((P+1)); printf '  ✅ %s\n' "$1"; }
say_ng(){ N=$((N+1)); printf '  ❌ %s\n' "$1"; if [ -n "${2:-}" ]; then printf '      → %s\n' "$2"; fi; }
has(){ case "$2" in *"$1"*) return 0 ;; *) return 1 ;; esac; }
want_in(){     if has "$1" "$2"; then say_ok "$3"; else say_ng "$3" "$(printf '%s' "$2" | tr '\n' ' ' | cut -c1-260)"; fi; }
want_not_in(){ if has "$1" "$2"; then say_ng "$3" "$(printf '%s' "$2" | tr '\n' ' ' | cut -c1-260)"; else say_ok "$3"; fi; }
want_eq(){     if [ "$1" = "$2" ]; then say_ok "$3"; else say_ng "$3" "実際=[$1] 期待=[$2]"; fi; }

# --- 架空の台帳 ------------------------------------------------------------------
cat > "$T/ledger.md" <<'LEDGER'
# 架空の台帳
## A. VPS
| ホスト名 | 顧客・用途 | IP | メモリ | OS / 構成 | PHP 等 | 状態（最終確認） | 次の作業 |
|---|---|---|---|---|---|---|---|
| alpha-prod | アルファ商会 | 10.0.0.1 | 6GB | Ubuntu 24.04 / nginx | php8.3 8.3.6-0ubuntu0.24.04.12 | 適用済み | — |
| bravo-prod | ブラボー工業 | 10.0.0.2 | 2GB | Ubuntu 24.04 / Apache + mod_php | 8.3.36／WordPress 6.4.7 | 適用済み | — |
LEDGER

cat > "$T/empty.md" <<'EMPTY'
# 架空の台帳（突き合わせる相手がない）
## A. VPS
| ホスト名 | 顧客・用途 | IP | メモリ | OS / 構成 | PHP 等 | 状態（最終確認） | 次の作業 |
|---|---|---|---|---|---|---|---|
| zulu-prod | ズールー社 | 10.0.0.9 | 2GB | 利用期限の記載だけ | 未確認 | 未着手 | 確認 |
EMPTY

# --- 架空の告知（キャッシュに置く）------------------------------------------------
cat > "$CACHE/jvn.dat" <<'JVN'
<?xml version="1.0" encoding="UTF-8"?>
<rdf:RDF>
<item rdf:about="https://example.test/J1">
  <title>架空カルテにおける認可欠如の脆弱性</title>
  <link>https://example.test/J1</link>
  <description>架空カルテには portal/report/portal_custom_report.php に脆弱性があります。CVE-2026-000001</description>
  <sec:identifier>JVNDB-TEST-0001</sec:identifier>
  <sec:references source="CVE" id="CVE-2026-000001">https://example.test/cve1</sec:references>
  <sec:cpe version="2.2" vendor="架空" product="KakuKarute">cpe:/a:x:kakukarute</sec:cpe>
  <dc:date>2026-11-20T10:00+09:00</dc:date>
</item>
<item rdf:about="https://example.test/J2">
  <title>PHPにおける整数オーバーフローの脆弱性</title>
  <link>https://example.test/J2</link>
  <description>PHP に脆弱性があります。CVE-2026-000002</description>
  <sec:identifier>JVNDB-TEST-0002</sec:identifier>
  <sec:references source="CVE" id="CVE-2026-000002">https://example.test/cve2</sec:references>
  <sec:cpe version="2.2" vendor="The PHP Group" product="PHP">cpe:/a:php:php</sec:cpe>
  <dc:date>2026-11-20T10:00+09:00</dc:date>
</item>
<item rdf:about="https://example.test/J3">
  <title>Apache Struts における脆弱性</title>
  <link>https://example.test/J3</link>
  <description>Apache Struts に脆弱性があります。CVE-2026-000003</description>
  <sec:identifier>JVNDB-TEST-0003</sec:identifier>
  <sec:references source="CVE" id="CVE-2026-000003">https://example.test/cve3</sec:references>
  <sec:cpe version="2.2" vendor="Apache" product="Apache Struts">cpe:/a:apache:struts</sec:cpe>
  <dc:date>2026-11-20T10:00+09:00</dc:date>
</item>
<item rdf:about="https://example.test/J4">
  <title>WordPress 用プラグイン 架空フォーム における脆弱性</title>
  <link>https://example.test/J4</link>
  <description>WordPress 用プラグインに脆弱性があります。CVE-2026-000004</description>
  <sec:identifier>JVNDB-TEST-0004</sec:identifier>
  <sec:references source="CVE" id="CVE-2026-000004">https://example.test/cve4</sec:references>
  <dc:date>2026-11-20T10:00+09:00</dc:date>
</item>
<item rdf:about="https://example.test/J5">
  <title>phpMyAdmin における脆弱性</title>
  <link>https://example.test/J5</link>
  <description>phpMyAdmin に脆弱性があります。CVE-2026-000005</description>
  <sec:identifier>JVNDB-TEST-0005</sec:identifier>
  <sec:references source="CVE" id="CVE-2026-000005">https://example.test/cve5</sec:references>
  <sec:cpe version="2.2" vendor="phpMyAdmin" product="phpMyAdmin">cpe:/a:phpmyadmin:phpmyadmin</sec:cpe>
  <dc:date>2026-11-20T10:00+09:00</dc:date>
</item>
<item rdf:about="https://example.test/J6">
  <title>PHPにおける古い脆弱性</title>
  <link>https://example.test/J6</link>
  <description>PHP の古い件。CVE-2026-000006</description>
  <sec:identifier>JVNDB-TEST-0006</sec:identifier>
  <sec:references source="CVE" id="CVE-2026-000006">https://example.test/cve6</sec:references>
  <sec:cpe version="2.2" vendor="The PHP Group" product="PHP">cpe:/a:php:php</sec:cpe>
  <dc:date>2026-10-01T10:00+09:00</dc:date>
</item>
<item rdf:about="https://example.test/J7">
  <title>PHPにおける軽微な脆弱性</title>
  <link>https://example.test/J7</link>
  <description>PHP の軽い件。CVE-2026-000007</description>
  <sec:identifier>JVNDB-TEST-0007</sec:identifier>
  <sec:references source="CVE" id="CVE-2026-000007">https://example.test/cve7</sec:references>
  <sec:cpe version="2.2" vendor="The PHP Group" product="PHP">cpe:/a:php:php</sec:cpe>
  <dc:date>2026-11-20T10:00+09:00</dc:date>
</item>
<item rdf:about="https://example.test/J8">
  <title>架空CMSにおけるクロスサイトスクリプティングの脆弱性</title>
  <link>https://example.test/J8</link>
  <description>架空CMS は PHP 8.3 上で動作します。nginx との組み合わせで影響します。CVE-2026-000010</description>
  <sec:identifier>JVNDB-TEST-0008</sec:identifier>
  <sec:references source="CVE" id="CVE-2026-000010">https://example.test/cve10</sec:references>
  <sec:cpe version="2.2" vendor="架空" product="KakuCMS">cpe:/a:x:kakucms</sec:cpe>
  <dc:date>2026-11-20T10:00+09:00</dc:date>
</item>
<item rdf:about="https://example.test/J9">
  <title>架空グループウェアにおける脆弱性</title>
  <link>https://example.test/J9</link>
  <description>本製品は PHP で書かれており、nginx 上で動作します。CVE-2026-000011</description>
  <sec:identifier>JVNDB-TEST-0009</sec:identifier>
  <sec:references source="CVE" id="CVE-2026-000011">https://example.test/cve11</sec:references>
  <dc:date>2026-11-20T10:00+09:00</dc:date>
</item>
<item rdf:about="https://example.test/J10">
  <title>架空カルテの portal_custom_report.php における脆弱性</title>
  <link>https://example.test/J10</link>
  <description>架空カルテに脆弱性があります。CVE-2026-000012</description>
  <sec:identifier>JVNDB-TEST-0010</sec:identifier>
  <sec:references source="CVE" id="CVE-2026-000012">https://example.test/cve12</sec:references>
  <dc:date>2026-11-20T10:00+09:00</dc:date>
</item>
<item rdf:about="https://example.test/J11">
  <title>phpMyAdmin における別の脆弱性</title>
  <link>https://example.test/J11</link>
  <description>phpMyAdmin に脆弱性があります。CVE-2026-000013</description>
  <sec:identifier>JVNDB-TEST-0011</sec:identifier>
  <sec:references source="CVE" id="CVE-2026-000013">https://example.test/cve13</sec:references>
  <dc:date>2026-11-20T10:00+09:00</dc:date>
</item>
<item rdf:about="https://example.test/J12">
  <title>nginx 用モジュール 架空モジュール における脆弱性</title>
  <link>https://example.test/J12</link>
  <description>架空モジュールに脆弱性があります。CVE-2026-000014</description>
  <sec:identifier>JVNDB-TEST-0012</sec:identifier>
  <sec:references source="CVE" id="CVE-2026-000014">https://example.test/cve14</sec:references>
  <sec:cpe version="2.2" vendor="架空" product="KakuModule">cpe:/a:x:kakumodule</sec:cpe>
  <dc:date>2026-11-20T10:00+09:00</dc:date>
</item>
</rdf:RDF>
JVN

cat > "$CACHE/usn.dat" <<'USN'
<?xml version='1.0' encoding='UTF-8'?>
<rss version="2.0"><channel>
<item><title>USN-TEST-1: nginx vulnerabilities</title>
<link>https://example.test/USN-TEST-1</link>
<description>nginx did not handle X. CVE-2026-000008</description>
<pubDate>Fri, 20 Nov 2026 10:00:00 +0000</pubDate></item>
<item><title>USN-TEST-2: PyJWT vulnerability</title>
<link>https://example.test/USN-TEST-2</link>
<description>PyJWT did not handle Y. CVE-2026-000009</description>
<pubDate>Fri, 20 Nov 2026 10:00:00 +0000</pubDate></item>
</channel></rss>
USN

printf '<rdf:RDF></rdf:RDF>\n' > "$CACHE/jpcert.dat"
printf '<html></html>\n' > "$CACHE/nginx.dat"

# 深刻度は NVD の控えで決め打ちする（実 API を叩かない）
sev(){ printf '{"severity": "%s"}' "$2" > "$CACHE/nvd/$1.json"; }
sev CVE-2026-000002 critical     # PHP の件＝critical
sev CVE-2026-000005 high         # phpMyAdmin＝high（台帳に phpMyAdmin が無い）
sev CVE-2026-000006 critical     # PHP の古い件（窓のテスト用）
sev CVE-2026-000007 medium       # PHP の軽い件＝medium（出さない）
sev CVE-2026-000008 high         # nginx＝high
sev CVE-2026-000010 critical     # 架空CMS（本文に PHP・nginx が出てくる）
sev CVE-2026-000011 critical     # 架空グループウェア（製品名の欄が無い）
sev CVE-2026-000012 critical     # 架空カルテ（題名に .php が入る）
sev CVE-2026-000013 critical     # phpMyAdmin（題名だけ・台帳に無いソフト）
sev CVE-2026-000014 critical     # 架空モジュール（題名に nginx・製品名の欄は別製品）

run(){ clear_rec; OUT="$(cd "$T" && python3 "$TOOL" "$@" 2>&1)"; RC=$?; }
runenv(){ clear_rec; OUT="$(cd "$T" && env "$1" python3 "$TOOL" "${@:2}" 2>&1)"; RC=$?; }
mbody(){ cat "$REC/mailbox.body" 2>/dev/null; }
nslack(){ grep -c . "$REC/slack.calls" 2>/dev/null || echo 0; }
nhana(){ grep -c . "$REC/hana.calls" 2>/dev/null || echo 0; }

echo "=== 🔴 本文で製品を当てない（初回実行で46件の誤検知を出した穴）==="
run check --no-net --today "$TODAY" --ledger "$T/ledger.md"
want_not_in "架空カルテ" "$OUT" "★告知の本文の『〇〇.php』を PHP 本体の件にしない"
want_not_in "Struts" "$OUT" "★Apache Struts を Apache HTTP Server の件にしない"
want_not_in "用プラグイン" "$OUT" "★WordPress 用プラグインの件を本体の件にしない"
want_not_in "phpMyAdmin における" "$OUT" "★台帳に無いソフト（phpMyAdmin）の件は出さない"
want_not_in "PyJWT" "$OUT" "★台帳に無いパッケージ（PyJWT）は当てない"
# ★守りを1枚ずつ突く★＝「本文で照合しない」「題名の前後を見る」は別の守り。
#   どちらかを外しても落ちるように、1枚だけに頼る告知をそれぞれ置く。
want_not_in "架空CMS" "$OUT" \
  "★製品名の欄があるとき、本文の『PHP 8.3 上で動作』で PHP の件にしない"
want_not_in "架空グループウェア" "$OUT" \
  "★製品名の欄が無い告知でも、本文の『PHP で書かれており』で PHP の件にしない"
want_not_in "portal_custom_report" "$OUT" \
  "★題名に『〇〇.php』が入っていても PHP の件にしない（直前の記号まで見る）"
want_not_in "phpMyAdmin における別" "$OUT" \
  "★題名の『phpMyAdmin』を PHP の件にしない（直後の文字まで見る）"
want_not_in "架空モジュール" "$OUT" \
  "★製品名の欄が別製品を指していたら、題名に『nginx』があっても nginx の件にしない"

echo
echo "=== 当たるべきものは当たる ==="
run check --today "$TODAY" --ledger "$T/ledger.md"
want_in "JVNDB-TEST-0002" "$OUT" "CPE の製品名（PHP）で当てる"
want_in "[critical]" "$OUT" "深刻度を NVD の控えから引く"
want_in "USN-TEST-1" "$OUT" "★USN はパッケージ名（nginx）で当てる"
want_in "8.3.36" "$OUT" "台帳の版を版ごとにまとめて見せる"
want_in "アルファ商会" "$OUT" "どのお客様か書く"
want_in "やること" "$OUT" "何をすればよいかまで書く"

echo
echo "=== ★『該当なし』に倒さない（版が台帳に無いソフト）==="
want_in "版が未記載" "$OUT" "★版が未記載の nginx も相手にして、まず版を確かめると書く"
want_in "ディストリのパッチ版" "$OUT" "★ディストリのパッチ版は上流の版で決めないと書く"

echo
echo "=== 深刻度の関門 ==="
want_not_in "JVNDB-TEST-0007" "$OUT" "medium は報告しない（既定は high 以上）"
run check --today "$TODAY" --ledger "$T/ledger.md" --min-severity medium
want_in "JVNDB-TEST-0007" "$OUT" "--min-severity medium なら medium も出す"
run check --no-net --today "$TODAY" --ledger "$T/ledger.md"
want_in "要確認" "$OUT" "★深刻度を引けないものは捨てずに要確認で出す"

echo
echo "=== 取得の窓（since-days）==="
run check --today "$TODAY" --ledger "$T/ledger.md"
want_not_in "JVNDB-TEST-0006" "$OUT" "既定の窓（3日）より古い告知は出さない"
run check --today "$TODAY" --ledger "$T/ledger.md" --since-days 90
want_in "JVNDB-TEST-0006" "$OUT" "--since-days を広げれば古い告知も出る"

echo
echo "=== 配らないときは外へ出ない ==="
run check --today "$TODAY" --ledger "$T/ledger.md"
want_eq "$(nslack)" "0" "★--slack を付けなければ Slack を呼ばない"
want_eq "$(nhana)" "0" "★--todo を付けなければ hana-tools を呼ばない"
if [ -f "$REC/mailbox.argv" ]; then say_ng "★--mailbox なしで受信箱を呼んだ" ""; else say_ok "★--mailbox を付けなければ受信箱も呼ばない"; fi

echo
echo "=== Slack は critical だけ（2026-11-20 社長ご指示）==="
rm -f "$STATEF"
run check --today "$TODAY" --ledger "$T/ledger.md" --slack
want_eq "$(nslack)" "1" "critical があるときは Slack を1回呼ぶ"
SB="$(cat "$REC/slack.argv" 2>/dev/null)"
want_in "critical" "$SB" "Slack 本文に critical と書く"
want_not_in "USN-TEST-1" "$SB" "★high（nginx）は Slack に流さない"
want_not_in "アルファ商会" "$SB" "Slack 本文にお客様名を並べない（詳細は受信箱）"

echo
echo "=== 受信箱 ==="
rm -f "$STATEF"
run check --today "$TODAY" --ledger "$T/ledger.md" --mailbox
want_in "--to management" "$(cat "$REC/mailbox.argv" 2>/dev/null)" "受信箱はマネジメント宛"
want_in "--from dev" "$(cat "$REC/mailbox.argv" 2>/dev/null)" "差出は dev"
want_in "JVNDB-TEST-0002" "$(mbody)" "受信箱の本文に告知が入る"
rm -f "$STATEF"
run check --today "$TODAY" --ledger "$T/ledger.md" --mailbox --dry-run
if [ -f "$REC/mailbox.argv" ]; then say_ng "★--dry-run で受信箱へ送った" ""; else say_ok "★--dry-run は受信箱へ送らない"; fi
if [ -f "$STATEF" ]; then say_ng "★--dry-run で既報の印を付けた" ""; else say_ok "★--dry-run は既報の印を付けない（明日もう一度出る）"; fi

echo
echo "=== ToDo（外部への書き込み）==="
rm -f "$STATEF"
run check --today "$TODAY" --ledger "$T/ledger.md" --todo
want_eq "$(nhana)" "0" "★案件 ID（VULN_TODO_WORK_ID）が無ければ ToDo を起こさない"
want_in "VULN_TODO_WORK_ID" "$OUT" "起こせない理由を言う"
rm -f "$STATEF"
runenv VULN_TODO_WORK_ID=199 check --today "$TODAY" --ledger "$T/ledger.md" --todo
want_eq "$(nhana)" "1" "★ToDo は critical の分だけ1件（high では起こさない）"
want_in "create-todo" "$(cat "$REC/hana.argv" 2>/dev/null)" "ToDo は create-todo で起こす"
# ★項目名を1つずつ固定する★＝docs §6 の名前以外は 422 で弾かれる。
#   2026-11-23 まで title/detail/work_date を送っていて、スタブが `{"success":true}` を
#   返すだけだったため **1件も作られていないのに全部緑** だった。
ARGV="$(cat "$REC/hana.argv" 2>/dev/null)"
want_in '"content"' "$ARGV" "★題名は content（title では 422）"
want_in '"description"' "$ARGV" "★詳細は description（detail では 422）"
want_in '"next_work_date"' "$ARGV" "★作業日は next_work_date（work_date では 422・日付が無いと朝の一覧から消える）"
want_in '"user_id": 991' "$ARGV" "★名義はエージェント（社長名義で作ると社長の保有件数が増える）"
want_in '"assignee_user_id": 992' "$ARGV" "★担当は社長（担当がエージェントだと朝の一覧に出ず誰も気づかない）"
want_not_in '"title"' "$ARGV" "古い項目名（title）を送らない"
want_not_in '"work_date":' "$ARGV" "古い項目名（work_date）を送らない"
want_in "id=5555" "$OUT" "応答の id を控える（作られた証拠）"

# ★終了コード 0 で返る失敗★＝hana-api.sh は curl の出力をそのまま流す
rm -f "$STATEF"
ng_hana
runenv VULN_TODO_WORK_ID=199 check --today "$TODAY" --ledger "$T/ledger.md" --todo
want_eq "$(nhana)" "1" "弾かれる形でも1回は叩く"
want_in "弾かれました" "$OUT" "★rc=0 でも応答の中身を見て失敗と分かる（「起こしました」と言わない）"
want_not_in "ToDo を起こしました" "$OUT" "★作られていないのに「起こしました」と言わない"
if [ "$RC" -ne 0 ]; then say_ok "★弾かれた日は rc で言う"; else say_ng "★弾かれたのに rc=0" ""; fi
if [ -f "$STATEF" ]; then say_ng "★弾かれたのに既報の印を付けた" ""; else say_ok "★弾かれた日は既報にしない（翌朝もう一度出る）"; fi

# ★作れたが作業日が落ちた★＝朝の一覧に出ない
rm -f "$STATEF"
nodate_hana
runenv VULN_TODO_WORK_ID=199 check --today "$TODAY" --ledger "$T/ledger.md" --todo
want_in "作業日が保存されませんでした" "$OUT" "★作業日が空で返ったら黙らない（朝の一覧に出ない）"

# ★名義・担当が読めなければ書き込まない★（推測で起票しない）
rm -f "$STATEF"
ok_hana
mv "$T/config/comms-members.json" "$T/config/comms-members.json.bak"
runenv VULN_TODO_WORK_ID=199 check --today "$TODAY" --ledger "$T/ledger.md" --todo
want_eq "$(nhana)" "0" "★名義・担当が読めなければ叩かない"
want_in "hana_user_ids" "$OUT" "読めない理由を言う"
mv "$T/config/comms-members.json.bak" "$T/config/comms-members.json"
rm -f "$STATEF"
runenv VULN_TODO_WORK_ID=199 check --today "$TODAY" --ledger "$T/ledger.md" --todo
want_eq "$(nhana)" "1" "台帳を戻せばまた起票できる"
rm -f "$STATEF"
runenv VULN_TODO_WORK_ID=199 check --today "$TODAY" --ledger "$T/ledger.md" --todo --dry-run
want_eq "$(nhana)" "0" "★--dry-run は ToDo を起こさない"

rm -f "$STATEF"
runenv VULN_TODO_WORK_ID=abc check --today "$TODAY" --ledger "$T/ledger.md" --todo
want_eq "$(nhana)" "0" "★案件 ID が数字でなければ叩かない（int() で落として cron を止めない）"
want_in "VULN_TODO_WORK_ID" "$OUT" "数字でない理由を言う"
if [ "$RC" -ne 0 ]; then say_ok "★起票できなかった日は終了コードで言う（既報にしない）"; else say_ng "★起票できなかったのに rc=0" ""; fi

echo
echo "=== 警報の間引き（直るまで鳴らし直す・鳴らしすぎない）==="
rm -f "$STATEF"
# ★窓（--since-days）をこの節では揃える★＝途中で広げると「新しく増えた件」が
#   送られ、間引きが壊れたのと区別できない（2026-11-20 に実際そう読み違えた）
run check --today "$TODAY" --ledger "$T/ledger.md" --mailbox --since-days 90
want_in "--to management" "$(cat "$REC/mailbox.argv" 2>/dev/null)" "初回は送る"
run check --today "$TODAY" --ledger "$T/ledger.md" --mailbox --since-days 90
if [ -f "$REC/mailbox.argv" ]; then say_ng "★同じ日に2回送った" ""; else say_ok "★既報は同じ日に送り直さない"; fi
want_in "送るものはありません" "$OUT" "既報だけの日は黙る"
run check --today 2026-11-22 --ledger "$T/ledger.md" --mailbox --since-days 90
if [ -f "$REC/mailbox.argv" ]; then say_ng "★repeat-days（3日）前なのに送った" ""; else say_ok "★repeat-days 前は送らない"; fi
run check --today 2026-11-25 --ledger "$T/ledger.md" --mailbox --since-days 90
want_in "--to management" "$(cat "$REC/mailbox.argv" 2>/dev/null)" "★直っていなければ repeat-days 後に送り直す（未読で沈まない）"

echo
echo "=== 未対応の一覧と、鳴り止め ==="
run open
want_eq "$RC" "1" "★未対応が残っていれば終了コード1（cron のログからも拾える）"
want_in "JVNDB-TEST-0002" "$OUT" "未対応の一覧に警報 ID が出る"
want_not_in "アルファ商会" "$OUT" "★状態ファイルにお客様名を残さない"
want_not_in "アルファ商会" "$(cat "$STATEF")" "★状態ファイルそのものにもお客様名が無い"
run resolve "JVNDB-TEST-0002/PHP"
want_in "対応済みにしました" "$OUT" "resolve で鳴り止める"
run check --today 2026-12-01 --ledger "$T/ledger.md" --mailbox --since-days 90
want_not_in "JVNDB-TEST-0002" "$(mbody)" "★対応済みにした件は鳴らない"
run resolve "ありません"
want_eq "$RC" "1" "知らない警報 ID は終了コード1"

echo
echo "=== ★送信に失敗した日は既報にしない（翌日に再試行できる）==="
rm -f "$STATEF"
cat > "$T/bin/mailbox.sh" <<'MBNG'
#!/usr/bin/env bash
echo "送れません" >&2
exit 1
MBNG
chmod +x "$T/bin/mailbox.sh"
run check --today "$TODAY" --ledger "$T/ledger.md" --mailbox
want_eq "$RC" "1" "送れなかったら終了コード1"
if [ -f "$STATEF" ] && grep -q "last_notified" "$STATEF"; then
  say_ng "★送信に失敗したのに既報にした（翌日に再試行されない）" ""
else
  say_ok "★送信に失敗した日は既報にしない"
fi
ok_mailbox

echo
echo "=== 該当が無い日は黙る ==="
rm -f "$STATEF"
run check --today "$TODAY" --ledger "$T/empty.md" --mailbox --slack
if [ -f "$REC/mailbox.argv" ]; then say_ng "★該当なしの日に受信箱へ送った" ""; else say_ok "★該当なしの日は受信箱へ送らない"; fi
want_eq "$(nslack)" "0" "★該当なしの日は Slack へも送らない"

echo
echo "=== ★取得が止まったら黙らない（見張りが目を閉じたことを自分で言う）==="
rm -f "$STATEF"
# 告知のキャッシュを3日前にする（既定の猶予48時間を超える）
touch -d "2026-11-17 10:00" "$CACHE/jvn.dat" "$CACHE/usn.dat" "$CACHE/jpcert.dat" "$CACHE/nginx.dat"
run check --today "$TODAY" --ledger "$T/empty.md" --mailbox
want_in "--to management" "$(cat "$REC/mailbox.argv" 2>/dev/null)" \
  "★該当0件でも、取得が止まっていれば受信箱へ知らせる（黙らない）"
want_in "取得が止まっています" "$(mbody)" "止まっている取得元を名指しする"
want_in "該当なしと判断できません" "$(mbody)" "★『該当なし』と読ませない"
want_eq "$(nslack)" "0" "止まっている件は Slack に流さない（critical ではない）"
run check --today "$TODAY" --ledger "$T/empty.md" --mailbox
if [ -f "$REC/mailbox.argv" ]; then say_ng "★止まっている件を同じ日に2回送った" ""; else say_ok "★止まっている件も間引きの対象（毎朝は鳴らさない）"; fi
# 一度も取れていない取得元も同じ扱い
rm -f "$STATEF" "$CACHE/usn.dat"
run check --today "$TODAY" --ledger "$T/empty.md" --mailbox
want_in "一度も取れていません" "$(mbody)" "★一度も取れていない取得元も名指しする"
# 猶予のうちは言わない（取り立てて騒がない）
rm -f "$STATEF"
touch "$CACHE/jvn.dat" "$CACHE/jpcert.dat" "$CACHE/nginx.dat"
printf '<rss version="2.0"><channel></channel></rss>\n' > "$CACHE/usn.dat"
run check --today "$TODAY" --ledger "$T/empty.md" --mailbox
if [ -f "$REC/mailbox.argv" ]; then say_ng "★取れているのに『止まっている』と言った" "$(mbody | head -3)"; else say_ok "★猶予のうち（取れている）なら言わない＝該当0件の日は黙る"; fi

echo
echo "=== cron のログを放置しない ==="
LOG="$T/check.log"
python3 -c "open('$LOG','w').write('x'*400000)"
INO_BEFORE="$(stat -c %i "$LOG")"
clear_rec; (cd "$T" && VULN_LOG="$LOG" python3 "$TOOL" check --no-net --today "$TODAY" --ledger "$T/empty.md" >/dev/null 2>&1)
SIZE_AFTER="$(wc -c < "$LOG")"
INO_AFTER="$(stat -c %i "$LOG")"
if [ "$SIZE_AFTER" -lt 400000 ]; then say_ok "256KB を超えたログを切り詰める（$SIZE_AFTER バイト）"; else say_ng "ログを切り詰めない" "$SIZE_AFTER バイト"; fi
want_eq "$INO_AFTER" "$INO_BEFORE" "★inode を差し替えない（cron が開いている fd の出力を迷子にしない）"

echo
echo "=== 使い方・入口 ==="
run --help; want_eq "$RC" "0" "--help は終了コード0"
run fetch --source nosuch
want_eq "$RC" "2" "知らない取得元は終了コード2"
run check --no-net --today "$TODAY" --ledger "$T/nosuch.md"
if [ "$RC" -ne 0 ]; then say_ok "台帳が無ければ落ちる"; else say_ng "台帳が無ければ落ちる" "rc=$RC"; fi

echo
echo "=== cron の入口（bin/vuln-tick.sh）==="
TICK="$PROJ/bin/vuln-tick.sh"
if [ -x "$TICK" ]; then say_ok "cron の入口がある・実行できる"; else say_ng "cron の入口が無い／実行できない" "$TICK"; fi
TS="$(cat "$TICK" 2>/dev/null)"
want_in 'VULN_LOG' "$TS" "ログの切り詰めを有効にして呼ぶ"
want_in '--mailbox' "$TS" "受信箱へ出す"
want_in '--slack' "$TS" "Slack（critical だけ）へ出す"
want_in '--todo' "$TS" \
  "★critical を ToDo にも起こす（Slack も受信箱も開かれない日の最後の経路・2026-11-23 社長ご指示）"
want_in 'VULN_TODO_WORK_ID' "$TS" "起票先の案件 ID を入口で渡す"
if printf '%s' "$TS" | grep -qE 'VULN_TODO_WORK_ID="\$\{VULN_TODO_WORK_ID:-[0-9]+\}"'; then
  say_ok "★案件 ID が数字で入っている（空のまま --todo を渡すと critical の日に取りこぼす）"
else
  say_ng "★案件 ID が数字で入っていない" "$(printf '%s' "$TS" | grep -n VULN_TODO_WORK_ID)"
fi
if printf '%s' "$TS" | grep -q 'VULN_TODO_WORK_ID:-'; then
  say_ok "★環境変数で上書きできる形（テストが本番の案件へ起票しないため）"
else
  say_ng "★案件 ID を上書きできない書き方になっている" ""
fi
want_not_in 'fetch &&' "$TS" \
  "★fetch と check を && でつながない（取得元1つの不調で突き合わせを飛ばさない）"
if grep -q "vuln-tick.sh" "$PROJ/bin/test-vuln-check.sh"; then say_ok "入口がテストに載っている"; else say_ng "入口がテストに載っていない" ""; fi

echo
echo "=== ★サーバーに触らない・秘密を持たない（便の「やらないこと」）==="
SRC="$(cat "$T/bin/vuln-check.py")"
want_not_in "subprocess.run([\"ssh" "$SRC" "★SSH を呼ぶ記述が無い"
want_not_in "API_TOKEN" "$SRC" "★認証情報をこの道具が持たない"
run check --no-net --today "$TODAY" --ledger "$T/ledger.md"
want_in "読み取りのみ" "$OUT" "報告に「サーバーに触らない」と書く"

echo
echo "合計: 合格 $P ／ 不合格 $N"
[ "$N" -eq 0 ] || exit 1
