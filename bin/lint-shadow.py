#!/usr/bin/env python3
"""関数名の潰し（shadowing）を静的に探す（K-888・2026-12-05）。

■ なぜ要るか（実害 2026-09-20〜09-27）
  `SHAPE_TARGETS`（定数）を `shape_targets()`（関数）へ変えたとき、main() に
  `shape_targets = shape_targets()` が残った。Python は「関数の中で代入される名前」を
  その関数のローカル変数として扱うので、右辺の呼び出しが UnboundLocalError になり、
  `bin/system-health.py` が**7日間 毎晩まるごと落ちていた**（毎日の診断が1件も出なかった）。
  関数を1本ずつ呼ぶテストは main() の中を通らないので、動かして見つけるのは難しい＝静的に見る。

■ 何を見るか
  モジュール直下の関数名が、ある関数の中で**代入され**（=, +=, 注釈つき代入, for, with … as,
  :=, except … as, 関数内 import）、かつ**その代入より前に／同じ文の右辺で読まれている**もの＝落ちる形。
  代入の後で読むだけのもの（`except … as e` の e など・紛らわしいが落ちない）は `--all` のときだけ出す。
  ⚠️ 行の前後で近似している＝ループの2周目で先に読む形や、分岐の片側だけの代入は見逃す・
     拾いすぎることがある。完全な流れ解析はしない（実害の形 `x = x()` を確実に拾うのが目的）。
  ★`d[f(x)] += 1` の f は読み出し★＝潰していない（Store の名前だけを代入と数える）。
  ★入れ子の関数・内包表記は別のスコープ★＝そこでの代入は外側の関数の潰しに数えない。

使い方:
  lint-shadow.py [--all] <file.py>...     # 見つかれば終了コード 1・読めないファイルは 2
"""
import ast
import sys

SCOPES = (ast.FunctionDef, ast.AsyncFunctionDef, ast.Lambda, ast.ClassDef,
          ast.ListComp, ast.SetComp, ast.DictComp, ast.GeneratorExp)


def _own_nodes(fn):
    """fn の本体のうち、入れ子のスコープ（関数・クラス・内包表記）の中を除いたノード。"""
    stack = list(ast.iter_child_nodes(fn))
    while stack:
        node = stack.pop()
        yield node
        if isinstance(node, SCOPES):
            continue
        stack.extend(ast.iter_child_nodes(node))


def find(src):
    """→ [(関数名, 潰された名前, 行, 落ちる形か)]。構文エラーは SyntaxError をそのまま上げる。"""
    tree = ast.parse(src)
    funcs = {n.name for n in tree.body if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef))}
    out = []
    for fn in tree.body:
        if not isinstance(fn, (ast.FunctionDef, ast.AsyncFunctionDef)):
            continue
        stored, loads, declared, same_stmt = {}, {}, set(), set()
        for node in _own_nodes(fn):
            if isinstance(node, (ast.Global, ast.Nonlocal)):
                declared.update(node.names)          # global 宣言つきの代入はローカルを作らない
            elif isinstance(node, ast.Name):
                if isinstance(node.ctx, ast.Store):
                    stored.setdefault(node.id, node.lineno)
                    stored[node.id] = min(stored[node.id], node.lineno)
                elif isinstance(node.ctx, ast.Load):
                    loads[node.id] = min(loads.get(node.id, node.lineno), node.lineno)
            elif isinstance(node, ast.ExceptHandler) and node.name:
                stored[node.name] = min(stored.get(node.name, node.lineno), node.lineno)
            elif isinstance(node, (ast.Import, ast.ImportFrom)):
                for al in node.names:
                    nm = (al.asname or al.name).split(".")[0]
                    stored[nm] = min(stored.get(nm, node.lineno), node.lineno)
            # ★`x = x()`（実害の形）★＝同じ文の右辺で読んで左辺へ代入する。行番号だけでは
            #   複数行にまたがる文で前後を取り違えるので、文の単位でも見る。
            if isinstance(node, (ast.Assign, ast.AnnAssign)) and node.value is not None:
                tg = node.targets if isinstance(node, ast.Assign) else [node.target]
                left = {n.id for t in tg for n in ast.walk(t)
                        if isinstance(n, ast.Name) and isinstance(n.ctx, ast.Store)}
                right = {n.id for n in ast.walk(node.value)
                         if isinstance(n, ast.Name) and isinstance(n.ctx, ast.Load)}
                same_stmt |= left & right
        for name, line in sorted(stored.items(), key=lambda kv: kv[1]):
            if name in funcs and name not in declared:
                # 落ちる形＝最初の代入より**前**に読んでいる／同じ文の右辺で読んでいる。
                # 代入の後で読むだけ（except … as e の e など）は、紛らわしいが落ちない。
                fatal = name in same_stmt or loads.get(name, 10**9) < line
                out.append((fn.name, name, line, fatal))
    return out


def main(argv):
    show_all = "--all" in argv
    files = [a for a in argv if not a.startswith("--")]
    if not files:
        print(__doc__.strip().split("\n\n")[-1], file=sys.stderr)
        return 2
    rc = 0
    for f in files:
        try:
            with open(f, encoding="utf-8") as fh:
                hits = find(fh.read())
        except (OSError, SyntaxError, UnicodeDecodeError) as e:
            # ★読めなかったファイルを「潰しなし」と数えない★
            print(f"{f}: 読めません（{type(e).__name__}: {e}）", file=sys.stderr)
            rc = 2
            continue
        for fn, name, line, fatal in hits:
            if fatal:
                print(f"{f}:{line}: {fn}() の中で関数 {name} に代入し、その前（または同じ文の右辺）で読んでいます"
                      "＝UnboundLocalError で落ちます")
                rc = max(rc, 1)
            elif show_all:
                print(f"{f}:{line}: {fn}() の中で関数 {name} と同じ名前に代入しています（代入の後でしか読まないので落ちません）")
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
