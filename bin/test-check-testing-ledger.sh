#!/usr/bin/env bash
# bin/check-testing-ledger.py（rules/testing.md §7 の手書きの数字と実測の照合）の回帰テスト。
#
# 契機＝§7 の数字が **6度** 腐った（v0.4 → v1.3 → v1.6 → v1.8 → 2026-11-23。6度目は §7 を
# 直した数時間後に腐った）。v1.3 が「test-all が照合して⚠️を出す」を提案してから3版 見送られ、
# その間に規模が1桁大きくなった（56本のうち26本・1,572項目が表に無かった）。
#
# ★この道具が静かに壊れる形は3つ★ だからそこを厚く固定する：
#   ① 台帳が読めないのに「食い違いなし」と言う（＝見張っていないのに見張っているつもり）
#   ② 常に鳴る警告を出して、警告全体が読まれなくなる（規定形でないスイートは毎回0項目）
#   ③ 食い違いでテストを落としてしまい、急ぐ日に迂回を覚えさせる（落とさないのが設計）
#
# 本番の rules/testing.md にも data/ にも書かない（testing.md §6-1）。
#
# 触ったら必ず流すこと：bash bin/test-check-testing-ledger.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$PROJ/bin/check-testing-ledger.py"
[ -f "$SRC" ] || { echo "❌ check-testing-ledger.py が無い" >&2; exit 2; }
P=0; N=0
ok() { P=$((P+1)); echo "  ✅ $1"; }
ng() { N=$((N+1)); echo "  ❌ $1"; [ $# -ge 2 ] && echo "      → $2"; }
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT

# 架空の台帳（本番には触らない）
mk_ledger() {  # $1=合計 $2=スイート数 $3...=「名前（項目数）」の行
  local total="$1" suites="$2"; shift 2
  {
    printf '## 7. 現在のテスト資産（ベースライン **%s項目・%sスイート**・架空）\n\n' "$total" "$suites"
    printf '| ツール | テスト | 状態 |\n|---|---|---|\n'
    for row in "$@"; do printf '| あるツール | %s | ✅ |\n' "$row"; done
  } > "$T/ledger.md"
}
mk_meas() { : > "$T/meas.tsv"; for kv in "$@"; do printf '%s\n' "$kv" >> "$T/meas.tsv"; done; }
run() { python3 "$SRC" --measured "$T/meas.tsv" --ledger "$T/ledger.md" 2>&1; }
rc_of() { python3 "$SRC" --measured "$T/meas.tsv" --ledger "$T/ledger.md" >/dev/null 2>&1; echo $?; }

echo "=== 一致しているときは黙らず「一致」と言う（見張っている証拠を出す）==="
mk_ledger 30 2 'test-alpha（10）' 'test-beta（20）'
mk_meas "$(printf 'test-alpha.sh\t10')" "$(printf 'test-beta.py\t20')"
out="$(run)"
case "$out" in *"一致しています"*) ok "一致していれば ✅ と言う" ;; *) ng "一致を報告しない" "$out" ;; esac
[ "$(rc_of)" = "0" ] && ok "一致なら終了コード 0" || ng "一致なのに 0 でない" "$(rc_of)"
case "$out" in *"食い違"*) ng "一致なのに食い違いと言う" "$out" ;; *) ok "一致なら食い違いを出さない" ;; esac

echo
echo "=== ★数字が古いと名指しする（6度 腐った本体）==="
mk_ledger 30 2 'test-alpha（10）' 'test-beta（20）'
mk_meas "$(printf 'test-alpha.sh\t14')" "$(printf 'test-beta.py\t20')"
out="$(run)"
case "$out" in *"test-alpha（表 10 → 実測 14）"*) ok "★表と実測の両方の数字を出す（どちらへ直すか分かる）" ;;
  *) ng "数字が古いことを名指ししない" "$out" ;; esac
case "$out" in *"test-beta"*) ng "合っているスイートまで挙げる（騒がしくする）" "$out" ;;
  *) ok "合っているスイートは挙げない" ;; esac
[ "$(rc_of)" = "1" ] && ok "食い違いがあれば終了コード 1" || ng "食い違いなのに 1 でない" "$(rc_of)"

echo
echo "=== ★表に行が無いスイートを挙げる（v1.8 の 26本・1,572項目がこれ）==="
mk_ledger 30 2 'test-alpha（10）' 'test-beta（20）'
mk_meas "$(printf 'test-alpha.sh\t10')" "$(printf 'test-beta.py\t20')" "$(printf 'test-gamma.sh\t5')"
out="$(run)"
case "$out" in *"表に行が無い: test-gamma（実測 5項目）"*) ok "★表に行が無いスイートを名指しする" ;;
  *) ng "表の漏れを検出しない" "$out" ;; esac

echo
echo "=== 表にあるのに実測に無い（消えた／名前が変わった）==="
mk_ledger 30 2 'test-alpha（10）' 'test-beta（20）'
mk_meas "$(printf 'test-alpha.sh\t10')"
out="$(run)"
case "$out" in *"実測に無い: test-beta"*) ok "消えたスイートを挙げる（表だけに残る幽霊を作らない）" ;;
  *) ng "消えたスイートを挙げない" "$out" ;; esac

echo
echo "=== ★数えられなかったスイート（0項目）は数字の比較から外す ==="
# 毎回鳴る警告は読まれなくなる＝サマリ行が §6-5 の規定形でないもの・落ちているものが常にある
mk_ledger 10 2 'test-alpha（10）' 'test-redzero（103）'
mk_meas "$(printf 'test-alpha.sh\t10')" "$(printf 'test-redzero.sh\t0')"
out="$(run)"
case "$out" in *"§7 の数字が古い: test-redzero"*) ng "★0項目を食い違いとして毎回鳴らす（警告が読まれなくなる）" "$out" ;;
  *) ok "★0項目のスイートは数字を比べない" ;; esac
case "$out" in *"数えられなかったスイート"*"test-redzero"*) ok "★ただし黙って捨てず「数えられなかった」として列挙する" ;;
  *) ng "0項目のスイートを黙って捨てる" "$out" ;; esac
[ "$(rc_of)" = "0" ] && ok "0項目だけが理由なら終了コードは 0（騒がない）" || ng "0項目で 1 を返す" "$(rc_of)"

echo
echo "=== 見出しの合計・スイート数も見る（行ごとが合っていても合計を直し忘れる＝v1.6）==="
mk_ledger 999 2 'test-alpha（10）' 'test-beta（20）'
mk_meas "$(printf 'test-alpha.sh\t10')" "$(printf 'test-beta.py\t20')"
out="$(run)"
case "$out" in *"見出しの合計が古い: 表 999項目 → 実測 30項目"*) ok "★見出しの合計の食い違いを出す" ;;
  *) ng "見出しの合計を見ていない" "$out" ;; esac
mk_ledger 30 9 'test-alpha（10）' 'test-beta（20）'
out="$(run)"
case "$out" in *"スイート数が古い: 表 9本 → 実測 2本"*) ok "見出しのスイート数の食い違いも出す" ;;
  *) ng "見出しのスイート数を見ていない" "$out" ;; esac
# 3桁区切りのコンマを読める（表は「3,579項目」と書く）
mk_ledger "3,579" 2 'test-alpha（10）' 'test-beta（20）'
out="$(run)"
case "$out" in *"表 3,579項目 → 実測 30項目"*) ok "見出しの3桁区切り（3,579）を読める" ;;
  *) ng "コンマ入りの数字を読めない" "$out" ;; esac

echo
echo "=== ★見出しの書式が変わったら黙らない ==="
printf '## 7. 見出しの書式が変わりました\n\n| x | test-alpha（10） | ✅ |\n' > "$T/ledger.md"
mk_meas "$(printf 'test-alpha.sh\t10')"
out="$(run)"
case "$out" in *"ベースラインを読めません"*) ok "★見出しを読めないことを申告する（0件と読み替えない）" ;;
  *) ng "見出しを読めないのに黙る" "$out" ;; esac

echo
echo "=== ★台帳や実測が無いときに「食い違いなし」と言わない ==="
mk_meas "$(printf 'test-alpha.sh\t10')"
out="$(python3 "$SRC" --measured "$T/meas.tsv" --ledger "$T/nosuch.md" 2>&1)"
rc=$?
case "$out" in *"照合をしていません"*) ok "★台帳が無ければ「照合していない」と言う" ;;
  *) ng "台帳が無いのに黙る" "$out" ;; esac
[ "$rc" = "2" ] && ok "台帳が無いときの終了コードは 2（食い違い 1 と区別する）" || ng "台帳が無いのに 2 でない" "$rc"
mk_ledger 30 2 'test-alpha（10）' 'test-beta（20）'
: > "$T/meas.tsv"
out="$(run)"; rc="$(rc_of)"
case "$out" in *"実測が1件も読めません"*) ok "★実測が空なら「照合していない」と言う（空＝一致ではない）" ;;
  *) ng "実測が空なのに黙る" "$out" ;; esac
[ "$rc" = "2" ] && ok "実測が空のときの終了コードは 2" || ng "実測が空なのに 2 でない" "$rc"

echo
echo "=== 表の書き方の揺れを吸収する ==="
mk_ledger 30 2 'test-alpha（**10**）' 'test-beta（20）'
mk_meas "$(printf 'test-alpha.sh\t10')" "$(printf 'test-beta.py\t20')"
out="$(run)"
case "$out" in *"一致しています"*) ok "強調つき（**10**）の表記を読める" ;; *) ng "強調つきを読めない" "$out" ;; esac
# 同じ名前が表に2回（本文中の言及と表の行）＝最初の1つを採る
mk_ledger 30 2 'test-alpha（10）' 'test-beta（20）' 'test-alpha（99）'
out="$(run)"
case "$out" in *"一致しています"*) ok "同じ名前が表に複数あれば最初の1つを採る（本文の言及に引っぱられない）" ;;
  *) ng "重複表記で誤検出する" "$out" ;; esac
# 読めない行は落として残りを使う
mk_ledger 30 2 'test-alpha（10）' 'test-beta（20）'
mk_meas "$(printf 'test-alpha.sh\t10')" "これはタブの無い行" "$(printf 'test-beta.py\tN/A')" "$(printf 'test-beta.py\t20')"
out="$(run)"
case "$out" in *"一致しています"*) ok "実測の読めない行は落として残りを使う" ;; *) ng "読めない行で全体が壊れる" "$out" ;; esac

echo
echo "=== ★呼び出し側（test-all.sh）がこれでテストを落とさない ==="
TA="$PROJ/bin/test-all.sh"
if grep -q 'check-testing-ledger.py' "$TA"; then ok "test-all.sh が照合を呼んでいる"; else ng "test-all.sh が照合を呼んでいない"; fi
if grep -n 'check-testing-ledger.py' "$TA" | grep -q '|| true'; then
  ok "★照合の終了コードを無視している（|| true）＝食い違いでテストを落とさない"
else ng "★照合でテストが落ちる形になっている（急ぐ日に迂回を覚えさせる）"; fi
if grep -q 'MEAS_FILE' "$TA" && grep -q 'basename "\$t"' "$TA"; then
  ok "test-all.sh がスイート名と項目数を控えて渡している"
else ng "test-all.sh が実測を渡していない"; fi
# ★照合は合計の出力より後★＝落ちたスイートの行より前に出すと警告が流れて見えなくなる
if [ "$(grep -n 'ベースライン: %s項目' "$TA" | cut -d: -f1)" -lt \
     "$(grep -n 'check-testing-ledger.py' "$TA" | tail -1 | cut -d: -f1)" ]; then
  ok "照合は合計を出したあとに出る（最後に目に入る位置）"
else ng "照合が合計より前に出る（流れて見えなくなる）"; fi

echo
echo "=== 本番の台帳を書き換えない（読むだけ）==="
before="$(md5sum "$PROJ/rules/testing.md" | cut -d' ' -f1)"
printf 'test-alpha.sh\t10\n' > "$T/meas.tsv"
python3 "$SRC" --measured "$T/meas.tsv" >/dev/null 2>&1
after="$(md5sum "$PROJ/rules/testing.md" | cut -d' ' -f1)"
[ "$before" = "$after" ] && ok "★本番の rules/testing.md を書き換えない（判定するだけ）" \
  || ng "本番の台帳を書き換えた"

echo
printf '合計: 合格 %s ／ 不合格 %s\n' "$P" "$N"
[ "$N" -eq 0 ]
