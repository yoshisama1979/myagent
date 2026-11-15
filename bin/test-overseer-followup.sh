#!/usr/bin/env bash
# overseer-followup.py（統括の指摘が入ったかを追う台帳）の回帰テスト。
#
# rules/testing.md §2 の必須3条件すべてに該当：
#   ①無人の毎日tickから呼ばれる ②状態（台帳）を書き換える ③判定（期日超過・区分・起動可否）を持つ
#
# ★一番怖いのは「推測で欄を埋めること」と「並行更新で行を失うこと」★
#   前者は督促の根拠を嘘にし、後者は取り返せない。2026-11-15 の Codex レビューで
#   両方の経路が指摘されたため、ここを主眼に据えている。
#   次に怖いのは区分の取りこぼし（どこにも出ない行＝永久に見えなくなる）と、
#   終了コードの取り違え（壊れている日に毎朝 claude を起こす）。
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$PROJ/bin/overseer-followup.py"
[ -f "$SRC" ] || { echo "❌ overseer-followup.py が無い: $SRC" >&2; exit 2; }
P=0; N=0
ok() { P=$((P+1)); echo "  ✅ $1"; }
ng() { N=$((N+1)); echo "  ❌ $1"; [ $# -ge 2 ] && echo "      → $2"; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
L="$T/followups.md"
run() { python3 "$SRC" --ledger "$L" "$@" 2>&1; }

# ---- 偽の出典（架空の内容のみ。実在の取引先名・人名は使わない）----
mkdir -p "$T/triage" "$T/site" "$T/data/overseer"
cat > "$T/triage/handoff.md" <<'EOF'
# 架空の降ろし台帳
## 降ろす47件（統括自身の言葉つき）
| O-NNN | 統括がカード頭に書いた「ご判断」 |
|---|---|
| `O-201` | 判断不要・次の改修に同乗 |
| `O-202` | 計測が嘘をつく＝走査の範囲が狭い |
## 社長に残す4件（降ろさない）
| O-NNN | 件名 | 状態 |
|---|---|---|
| `O-203` | 架空の二択をお願いします | **2026-09-24 着手OK** |
## 恒久策（ここの表は読んではいけない）
| O-NNN | これは拾わない |
|---|---|
| `O-999` | 見出しが「降ろす」でも「社長に残す」でもない表 |
EOF
cat > "$T/site/board.html" <<'EOF'
<html><body>
<p>🟡 O-204（🆕 2026-11-09 Cycle 097）：架空の綻びです。推奨＝開発が直す。</p>
<p>🟡 O-204（🆕 2026-11-10 Cycle 098）：同じ番号の新しい記載（初出はこちらではない）</p>
<p>O-206：架空の旧カード形式です ✅ 解決（確認済み） 観察 ：架空。 結末 ：2026-07-01 直した。 関連 ：なし</p>
<p>本文に名前だけ出てくる O-205。</p>
<script>var x = "O-777";</script>
</body></html>
EOF
SEED=(--boards "$T/site/board.html" --handoff "$T/triage/handoff.md")
cols() { python3 - "$1" "$2" <<'PY'
import io,re,sys
L,oid=sys.argv[1],sys.argv[2]
for l in io.open(L,encoding='utf-8'):
    if re.match(r'^\|\s*'+oid+r'\s*\|', l):
        print('\t'.join(c.strip() for c in l.strip().strip('|').split('|'))); break
PY
}

echo "■ 1. 台帳が無いとき（0＝異常なしと混ぜない）"
out=$(run brief); [ "$?" = "2" ] && ok "brief は exit 2" || ng "exit が 2 でない"
echo "$out" | grep -q "台帳が無い" && ok "理由を言う" || ng "理由を言わない" "$out"
run check >/dev/null; [ "$?" = "2" ] && ok "check も exit 2" || ng "check の exit が 2 でない"
run seed --dry-run "${SEED[@]}" >/dev/null
[ ! -f "$L" ] && ok "seed --dry-run は台帳を作らない（見るだけの道具が作らない）" \
              || ng "dry-run が台帳を作った"

echo "■ 2. seed＝出典の確かな順に起こす"
out=$(run seed "${SEED[@]}")
echo "$out" | grep -q "6 行を追記" && ok "6件を追記（降ろし3＋カード1＋旧カード1＋名前だけ1）" || ng "件数が合わない" "$out"
grep -q "O-999" "$L" && ng "対象外の見出しの表から拾っている" || ok "「降ろす／社長に残す」以外の表は拾わない"
grep -q "O-777" "$L" && ng "script の中から拾っている" || ok "script タグの中身は拾わない"
[ "$(cols "$L" O-201 | cut -f4)" = "dev" ] && ok "O-201 → dev" || ng "降ろし先が入っていない"
[ "$(cols "$L" O-201 | cut -f5)" = "2026-09-24" ] && ok "降ろした日が入る" || ng "降ろした日が無い"
[ "$(cols "$L" O-203 | cut -f4)" = "社長" ] && ok "O-203 → 社長（見出しで表を見分けている）" || ng "社長に残す表の宛先が違う"
[ "$(cols "$L" O-204 | cut -f2)" = "2026-11-09" ] && ok "O-204 の初出は古い方の日付" || ng "初出に新しい日付を採っている"
[ "$(cols "$L" O-206 | cut -f7)" = "✅" ] && ok "旧カードの結末（✅）を状態に採る" || ng "旧カードの状態が採れない"
[ "$(cols "$L" O-205 | cut -f7)" = "?" ] && ok "記録が無い行は状態も ?（🔴 を既定で入れない）" || ng "状態を推測している"
grep -q "^| O-NNN | 初出 |" "$L" && ok "表のヘッダが残っている（追記であって書き直しでない）" || ng "見出しが消えた"
grep -q "推測で埋めない" "$L" && ok "台帳の使い方の説明が残っている" || ng "説明が消えた"

echo "■ 3. 推測で埋めないこと（このツールの主眼）"
python3 - "$L" <<'PY'
import io,re,sys
bad=[]
for l in io.open(sys.argv[1],encoding='utf-8'):
    if not re.match(r'^\|\s*O-\d+\s*\|', l): continue
    c=[x.strip() for x in l.strip().strip('|').split('|')]
    if len(c)!=10: bad.append((c[0],'列数',len(c)))
    if c[5]!='?': bad.append((c[0],'期日',c[5]))
    if c[8]!='?': bad.append((c[0],'最終確認日',c[8]))
for b in bad: print('NG 機械が埋めた欄:', b)
sys.exit(1 if bad else 0)
PY
[ $? = 0 ] && ok "期日・最終確認日は全行 ?（10列そろっている）" || ng "推測で埋めた列がある"

echo "■ 4. 冪等＝2回目は何も足さない・既存行を1バイトも変えない"
cp "$L" "$T/before.md"
out=$(run seed "${SEED[@]}")
echo "$out" | grep -q "追記なし" && ok "2回目は追記なし" || ng "2回目に追記している" "$out"
diff -q "$T/before.md" "$L" >/dev/null && ok "既存行はバイト一致（原文無改変）" || ng "既存行が書き換わった"

echo "■ 5. 人が書いた値を機械が触らない（Codex🔴）"
python3 - "$L" <<'PY'
import io,re,sys
p=sys.argv[1]; out=[]
for l in io.open(p,encoding='utf-8'):
    m=re.match(r'^\|\s*(O-\d+)\s*\|', l)
    if m and m.group(1)=='O-202':
        c=[x.strip() for x in l.strip().strip('|').split('|')]
        c[2]='人が調べて書いた件名'; c[5]='なし'; c[7]='未定'   # 「なし」「未定」は人の判断
        l='| '+' | '.join(c)+' |\n'
    out.append(l)
io.open(p,'w',encoding='utf-8').write(''.join(out))
PY
cp "$L" "$T/human.md"
run enrich "${SEED[@]}" >/dev/null
diff -q "$T/human.md" "$L" >/dev/null && ok "「なし」「未定」と人が書いた欄を enrich が上書きしない" \
  || ng "人の判断を機械が上書きした" "$(diff "$T/human.md" "$L" | head -4)"

echo "■ 6. 日付は完全一致で読む（Codex🟡）"
python3 - "$SRC" <<'PY'
import importlib.util,sys
spec=importlib.util.spec_from_file_location("m",sys.argv[1]); m=importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
bad=0
for v in ("?","","11/20","2026-13-01","来週","2026-11-31","2026-12-310","2026-11-20 → 2026-12-31"):
    if m._date(v) is not None: print("NG 読めてはいけない値を日付にした:",v,"→",m._date(v)); bad=1
if m._date("2026-11-20") is None: print("NG 正しい日付が読めない"); bad=1
if m._date(" 2026-11-20 ") is None: print("NG 前後の空白で読めなくなる"); bad=1
for v in ("?","-","—","未定","なし",""):
    if not m.blank(v): print("NG 空とみなすべき値:",v); bad=1
for v in ("なし","未定","-"):
    if m.unset(v): print("NG 人が書いた値を未入力とみなした:",v); bad=1
for v in ("?",""):
    if not m.unset(v): print("NG 未入力とみなすべき値:",v); bad=1
sys.exit(bad)
PY
[ $? = 0 ] && ok '部分一致で日付を拾わない・blank と unset を使い分けている' || ng '日付・空判定が甘い'

echo "■ 7. 区分は排他・取りこぼしなし・壊れた行を黙って通さない"
printf '| O-201 | 2026-08-01 | 二重に入った行 | dev | 2026-09-24 | 2026-11-20 | ✅ | コマンドで確認 | ? | 手で追記 |\n' >> "$L"
printf '| O-207 | ? | 確認方法に | を使った壊れた行 | dev | ? | ? | 🔴 | ? | ? | 手で追記 |\n' >> "$L"
out=$(OVERSEER_FOLLOWUP_TODAY=2026-11-25 run brief --limit 0)
echo "$out" | grep -q "一致しません" && ng "区分の合計が全体と一致しない" "$out" || ok "区分の合計＝台帳の件数"
echo "$out" | grep -q "O-201 .*5日超過" && ok "期日 11-20・基準 11-25 → 5日超過" || ng "超過日数が違う" "$(echo "$out"|grep O-201|head -1)"
echo "$out" | grep -q "同じ番号が2行" && ok "重複を黙って捨てない" || ng "重複行が消えた"
echo "$out" | grep -q "行の形が壊れている" && ok "列数が合わない行を区分として出す" || ng "壊れた行を黙って通した"
cnt=$(echo "$out" | grep -cE "^  (🔴|🟡|🟢|✅|🙋|🟦|\?) O-")
[ "$cnt" = "8" ] && ok "全8行がどこかの区分に1回だけ出る" || ng "重複または取りこぼし" "出現 $cnt 行"

echo "■ 8. 起動の可否（終了コードを1箇所で決める・Codex🔴）"
run check >/dev/null; [ "$?" = "1" ] && ok "やることがある間は exit 1" || ng "exit が 1 でない"
# 全部埋めて期日内・壊れた行と重複を外す → 静かになる
python3 - "$L" <<'PY'
import io,re,sys
p=sys.argv[1]; out=[]
for l in io.open(p,encoding='utf-8'):
    if '手で追記' in l: continue
    if re.match(r'^\|\s*O-\d+\s*\|', l):
        c=[x.strip() for x in l.strip().strip('|').split('|')]
        c[3]='dev'; c[4]='2026-09-24'; c[5]='2026-12-31'; c[7]='コマンドで確認'; c[8]='2026-11-15'
        l='| '+' | '.join(c)+' |\n'
    out.append(l)
io.open(p,'w',encoding='utf-8').write(''.join(out))
PY
out=$(run check); [ "$?" = "0" ] && ok "全部埋まって期日内なら exit 0（その日はトークン0）" || ng "静かにならない" "$out"
# 確認方法だけ消す＝宛先と未来の期日があっても仕事は残っている
python3 - "$L" <<'PY'
import io,re,sys
p=sys.argv[1]; out=[]
for l in io.open(p,encoding='utf-8'):
    if re.match(r'^\|\s*O-201\s*\|', l):
        c=[x.strip() for x in l.strip().strip('|').split('|')]; c[7]='?'
        l='| '+' | '.join(c)+' |\n'
    out.append(l)
io.open(p,'w',encoding='utf-8').write(''.join(out))
PY
out=$(run check); [ "$?" = "1" ] && ok "確認方法が無い行があれば exit 1（✅にできないから）" || ng "確認方法の欠落を見逃す" "$out"
echo "$out" | grep -q "確認方法なし 1件" && ok "確認方法なしの件数を出す" || ng "件数を出さない" "$out"

echo "■ 9. 施錠と指紋（並行更新で行を失わない・Codex🔴）"
python3 - "$SRC" "$L" <<'PY'
import importlib.util,sys,io,os
spec=importlib.util.spec_from_file_location("m",sys.argv[1]); m=importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
L=sys.argv[2]; m.LOCK=os.path.join(os.path.dirname(L),'.lock')
held=m._lock()                      # ほかの処理が持っている状態を作る
try:
    import argparse
    a=argparse.Namespace(ledger=L,boards=None,handoff=None,dry_run=False)
    rc=m.cmd_enrich(a)
    print("LOCKED_RC=%s" % rc)
finally:
    held.close()
PY
python3 - "$SRC" "$L" <<'PY' > "$T/lock.out" 2>&1
import importlib.util,sys,os,argparse
spec=importlib.util.spec_from_file_location("m",sys.argv[1]); m=importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
L=sys.argv[2]; m.LOCK=os.path.join(os.path.dirname(L),'.lock')
held=m._lock()
try:
    rc=m.cmd_enrich(argparse.Namespace(ledger=L,boards=None,handoff=None,dry_run=False))
    print("RC=%s"%rc)
finally: held.close()
PY
grep -q "RC=3" "$T/lock.out" && ok "ほかの処理が書いている間は何もせず exit 3" || ng "施錠中に書こうとする" "$(cat "$T/lock.out")"
python3 - "$SRC" "$L" <<'PY' > "$T/fp.out" 2>&1
import importlib.util,sys,io
spec=importlib.util.spec_from_file_location("m",sys.argv[1]); m=importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
L=sys.argv[2]
fp=m._fingerprint(L)
io.open(L,'a',encoding='utf-8').write('| O-900 | ? | 横から入った行 | ? | ? | ? | ? | ? | ? | 手 |\n')
try:
    m._write_atomic(L,'まるごと置き換え\n',fp); print("NG 指紋が違うのに書いた")
except m.Busy as e: print("BUSY_OK", e)
PY
grep -q "BUSY_OK" "$T/fp.out" && ok "読み込み後に変わっていたら書かない（横入りを消さない）" || ng "指紋照合が効かない" "$(cat "$T/fp.out")"
grep -q "O-900" "$L" && ok "横から入った行が残っている" || ng "横入りの行を消した"

echo "■ 10. today＝1日の量と順番を機械で決める"
python3 - "$L" <<'PY'
import io,re,sys
p=sys.argv[1]; out=[]
for l in io.open(p,encoding='utf-8'):
    if re.match(r'^\|\s*O-\d+\s*\|', l):
        c=[x.strip() for x in l.strip().strip('|').split('|')]
        if len(c)==10:
            c[3]='?'; c[8]='?'            # 全件を「宛先なし・未確認」に戻す
            if c[0]=='O-201': c[8]='2026-11-14'   # 1件だけ「昨日見た」
            l='| '+' | '.join(c)+' |\n'
    out.append(l)
io.open(p,'w',encoding='utf-8').write(''.join(out))
PY
out=$(OVERSEER_FOLLOWUP_TODAY=2026-11-15 run today)
cnt=$(echo "$out" | sed -n '/棚卸し/,$p' | grep -cE "^  (🔴|🟡|🟢|🟦|\?) O-")
[ "$cnt" = "3" ] && ok "棚卸しは既定3件だけ" || ng "3件に区切れていない" "出た件数 $cnt"
echo "$out" | grep -q "行の実数" && ok "残り件数を行の実数で言う（区分の足し算で二重に数えない）" || ng "残りの数え方が区分の足し算"
echo "$out" | sed -n '/棚卸し/,$p' | grep -q "O-201" && ng "昨日見た行が今日も先頭に来ている（停滞する）" \
  || ok "見た行は後回しになる（最終確認日で順番が決まる）"
echo "$out" | grep -q "やること: " && ok "各行に「やること」を出す" || ng "やることを出さない"
echo "$out" | grep -q "最終確認日に今日の日付を入れる" && ok "見た日を入れる注意を出す" || ng "注意が無い"
cnt5=$(OVERSEER_FOLLOWUP_TODAY=2026-11-15 run today --quota 5 | sed -n '/棚卸し/,$p' | grep -cE "^  (🔴|🟡|🟢|🟦|\?) O-")
[ "$cnt5" = "5" ] && ok "--quota 5 で5件" || ng "quota が効かない" "出た件数 $cnt5"

echo "■ 11. 画面（機械生成）"
out=$(run html --out "$T/view.html")
[ -s "$T/view.html" ] && ok "画面を書き出す" || ng "画面が出ない" "$out"
grep -q "最終確認" "$T/view.html" && ok "最終確認日の列がある" || ng "列が無い"
grep -q "機械で作り直しています" "$T/view.html" && ok "機械生成であることをページに書く" || ng "出自が書かれない"

echo "■ 12. 想定外のエラーを「仕事あり」にしない（Codex🔴）"
printf 'これは表ではない壊れたファイル\n' > "$T/broken.md"
python3 "$SRC" --ledger "$T/broken.md" check >/dev/null 2>&1
[ "$?" = "2" ] && ok "O-NNN の行が無い台帳は exit 2（1 にしない）" || ng "exit が 2 でない"
python3 "$SRC" --ledger /nonexistent/dir/x.md check >/dev/null 2>&1
[ "$?" = "2" ] && ok "読めない場所でも exit 2" || ng "exit が 2 でない"
# ★未捕捉の例外そのものを踏ませる★（台帳の場所がディレクトリ＝io.open が投げる）
python3 "$SRC" --ledger "$T" check >/dev/null 2>&1
[ "$?" = "2" ] && ok "想定外の例外でも exit 2（1 にしない＝毎朝 claude を起こさない）" \
               || ng "例外が 1 や他のコードになっている"

echo "■ 13. 基準日の固定（テストが日替わりで壊れない）"
OVERSEER_FOLLOWUP_TODAY=2026-01-02 run check | head -1 | grep -q "2026-01-02" \
  && ok "OVERSEER_FOLLOWUP_TODAY で基準日を固定できる" || ng "基準日が固定できない"

echo
echo "合計: 合格 $P ／ 不合格 $N"
[ "$N" -eq 0 ]
