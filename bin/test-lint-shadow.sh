#!/usr/bin/env bash
# bin/lint-shadow.py の回帰テスト＋ bin/*.py 全体への適用（K-888・2026-12-05）。
#
# 守りたい不変条件：
#   (1) 実害の形（`x = x()`）を必ず見つける＝system-health が7日間 毎晩落ちた形
#   (2) 読み出しを代入と数えない（`d[f(x)] += 1`）＝毎回鳴る警告は読まれなくなる
#   (3) 読めないファイルを「潰しなし」と数えない（終了コード 2）
#   (4) ★bin/*.py のどれにも落ちる形が無い★＝このスイートが test-all.sh で毎回流れることで担保する
# 触ったら必ず流すこと：bash bin/test-lint-shadow.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
L="$PROJ/bin/lint-shadow.py"
[ -f "$L" ] || { echo "❌ 起動位置がおかしい: $PROJ" >&2; exit 2; }
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
P=0; N=0
ok(){ P=$((P+1)); printf '  ✅ %s\n' "$1"; }
ng(){ N=$((N+1)); printf '  ❌ %s\n' "$1"; [ -n "${2:-}" ] && printf '      → %s\n' "$(printf '%s' "$2" | tr '\n' ' ' | cut -c1-220)"; }
# $1=説明 $2=期待する終了コード $3=ソース [$4=出力に含まれるべき語]
chk(){
  printf '%s' "$3" > "$T/t.py"
  local out rc; out="$(python3 "$L" "$T/t.py" 2>&1)"; rc=$?
  if [ "$rc" -ne "$2" ]; then ng "$1" "rc=$rc $out"; return; fi
  if [ -n "${4:-}" ]; then case "$out" in *"$4"*) ;; *) ng "$1" "出力に「$4」が無い: $out"; return ;; esac; fi
  ok "$1"
}

echo "=== 落ちる形を見つける ==="
chk "★実害の形 x = x() を見つける" 1 $'def shape():\n    return 1\ndef main():\n    shape = shape()\n    return shape\n' "main() の中で関数 shape"
chk "代入より前に読んでいる形を見つける" 1 $'def f():\n    return 1\ndef main():\n    a = f()\n    f = 2\n    return a + f\n' "UnboundLocalError"
chk "複数行にまたがる x = x(...) を見つける" 1 $'def f(a):\n    return a\ndef main():\n    f = (\n        f(1)\n    )\n    return f\n'
chk "注釈つき代入でも見つける" 1 $'def f():\n    return 1\ndef main():\n    f: int = f()\n    return f\n'
chk "行番号つきで言う（どこを直すか分かる）" 1 $'def f():\n    return 1\ndef main():\n    f = f()\n' "t.py:4:"

echo "=== 落ちない形で鳴らない ==="
chk "関数名と無関係な変数は鳴らない" 0 $'def f():\n    return 1\ndef main():\n    g = f()\n    return g\n'
chk "★読み出しを代入と数えない（d[f(x)] += 1）" 0 $'def f(x):\n    return x\ndef main():\n    d = {}\n    d[f(1)] = 0\n    d[f(1)] += 1\n    return d\n'
chk "代入の後でしか読まない（except as e）は落ちる形にしない" 0 $'def e():\n    return 1\ndef run():\n    try:\n        pass\n    except Exception as e:\n        return str(e)\n'
chk "global 宣言つきの代入はローカルを作らない" 0 $'def f():\n    return 1\ndef main():\n    global f\n    f = f()\n'
chk "★入れ子の関数の中の代入を外側の潰しに数えない" 0 $'def f():\n    return 1\ndef main():\n    a = f()\n    def inner():\n        f = 2\n        return f\n    return a + inner()\n'
chk "内包表記の変数は別のスコープ" 0 $'def f():\n    return 1\ndef main():\n    a = f()\n    return [f for f in (1, 2)] + [a]\n'
chk "関数が無いファイルは静かに通る" 0 $'x = 1\n'

echo "=== --all は紛らわしいだけのものも出す（終了コードは変えない） ==="
printf 'def e():\n    return 1\ndef run():\n    try:\n        pass\n    except Exception as e:\n        return str(e)\n' > "$T/t.py"
out="$(python3 "$L" --all "$T/t.py" 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] && case "$out" in *"落ちません"*) true ;; *) false ;; esac; then ok "--all で落ちない潰しを出す・終了コードは 0"; else ng "--all で落ちない潰しを出す" "rc=$rc $out"; fi
out="$(python3 "$L" "$T/t.py" 2>&1)"
if [ -z "$out" ]; then ok "--all 無しでは出さない（毎回鳴らさない）"; else ng "--all 無しでは出さない" "$out"; fi

echo "=== 読めないものを「潰しなし」と数えない ==="
chk "★構文エラーのファイルは終了コード 2" 2 $'def f(:\n' "読めません"
out="$(python3 "$L" "$T/無いファイル.py" 2>&1)"; rc=$?
if [ "$rc" -eq 2 ]; then ok "★存在しないファイルは終了コード 2"; else ng "存在しないファイルは終了コード 2" "rc=$rc $out"; fi
out="$(python3 "$L" 2>&1)"; rc=$?
if [ "$rc" -eq 2 ]; then ok "ファイルを渡さなければ終了コード 2（0件を合格と読ませない）"; else ng "ファイル無しは 2" "rc=$rc"; fi
printf 'def f():\n    return 1\ndef main():\n    f = f()\n' > "$T/bad.py"; printf 'x = 1\n' > "$T/good.py"
python3 "$L" "$T/good.py" "$T/bad.py" "$T/good.py" >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 1 ]; then ok "複数ファイルのうち1本でも落ちる形があれば 1（後ろの合格で消えない）"; else ng "複数ファイル" "rc=$rc"; fi

echo "=== bin/*.py 全体に当てる（本番のコードに落ちる形が無い） ==="
n=$(ls "$PROJ"/bin/*.py | wc -l)
if [ "$n" -ge 30 ]; then ok "対象のファイルが見つかっている（$n 本・0本を合格と読まない）"; else ng "対象のファイルが少なすぎる" "$n 本"; fi
out="$(python3 "$L" "$PROJ"/bin/*.py 2>&1)"; rc=$?
if [ "$rc" -eq 0 ]; then ok "★bin/*.py に関数名の潰し（落ちる形）が無い"; else ng "★bin/*.py に関数名の潰し（落ちる形）が無い" "rc=$rc $out"; fi

echo
printf '合計: 合格 %s ／ 不合格 %s\n' "$P" "$N"
[ "$N" -eq 0 ] || exit 1
