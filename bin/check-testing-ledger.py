#!/usr/bin/env python3
"""`rules/testing.md` §7 の表（手書きの項目数）と、実測の項目数を突き合わせる。

■ なぜこれが要るか（6度 同じ失敗をしたから）
  §7 の `test-xxx（N）` は**人が手で書いた数字**。これが腐るのは
    v0.4（office-forest・env が表に無い）→ v1.3（todo-brief・todo-post の数字が古い）
    → v1.6（手で書いた値の是正）→ v1.8（**56本のうち26本・1,572項目が表に無かった**）
    → 2026-11-23（v1.8 で直した `test-todo-brief` 137 が**同じ日のうちに** 141 に腐った）
  と**6度**起きている。v1.3 が「test-all が §7 と照合して⚠️を出す」を提案してから
  3版 見送られ、その間に規模が1桁大きくなった。
  **6度 人の目に頼って6度 失敗したので、人が数える前提をやめる。**

■ ★落とさない★（これが設計の要）
  食い違いは**警告として出すだけ**で、呼び出し側（`bin/test-all.sh`）は終了コードを変えない。
  赤にすると「表を直すまでコミットできない」になり、急ぐ日に迂回を覚える
  （[[rules/testing.md]] §4 が禁じる「宣言だけのルール」の逆の失敗＝厳しすぎて守られない）。
  テストの合否と台帳の鮮度は**別の軸**。混ぜない。

■ 鳴らす条件を絞る（毎回鳴る警告は読まれなくなる）
  実測が **0項目**のスイートは数字の比較から外し、「数えられなかった」として別に列挙する。
  理由＝サマリ行が §6-5 の規定形でないもの（`test-deploy-ssh`・`test-check-onboarding-sync`・
  `test-ga4-fetch`）と、落ちていて最後まで走らないもの（`test-bq-fetch`）が常にあり、
  これを食い違いとして毎回鳴らすと警告全体が無視される。

使い方:
  python3 bin/check-testing-ledger.py --measured <TSVファイル>   # 1行＝「名前<TAB>項目数」
  python3 bin/check-testing-ledger.py --measured -               # 標準入力から
  オプション: --ledger <path>（既定 rules/testing.md）
終了コード: 0＝食い違いなし／1＝食い違いあり（呼び出し側は無視してよい）／2＝台帳が読めない

触ったら必ず流すこと：bash bin/test-check-testing-ledger.sh
"""

import argparse
import io
import os
import re
import sys

PROJ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_LEDGER = os.path.join(PROJ, "rules", "testing.md")

# 表の書き方＝`test-xxx（N）`。強調（`**N**`）が付くことがあるので許す。
ROW_RE = re.compile(r"(test-[a-z0-9-]+)（\*{0,2}([0-9]+)\*{0,2}）")
# 見出し＝「ベースライン **3,579項目・56スイート**」
HEAD_RE = re.compile(r"ベースライン \*\*([0-9,]+)項目・([0-9]+)スイート\*\*")


def read_measured(path):
    """{スイート名（拡張子なし）: 項目数} を返す。読めない行は落とす。"""
    fh = sys.stdin if path == "-" else io.open(path, encoding="utf-8")
    out = {}
    try:
        for line in fh:
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 2:
                continue
            try:
                n = int(parts[1].strip())
            except ValueError:
                continue
            name = re.sub(r"\.(sh|py)$", "", parts[0].strip())
            if name:
                out[name] = n
    finally:
        if fh is not sys.stdin:
            fh.close()
    return out


def ledger_rows(text):
    """{スイート名: 表に書かれた項目数}。同じ名前が複数あれば**最初の1つ**を採る。"""
    out = {}
    for m in ROW_RE.finditer(text):
        out.setdefault(m.group(1), int(m.group(2)))
    return out


def compare(meas, text):
    """(警告の文のリスト, 数えられなかったスイート名のリスト) を返す。"""
    tbl = ledger_rows(text)
    warn = []
    uncounted = sorted(k for k, v in meas.items() if v == 0)
    for k in sorted(meas):
        if meas[k] == 0:
            continue                      # 数えられなかった分は数字を比べない（上の「鳴らす条件」）
        if k not in tbl:
            warn.append("§7 の表に行が無い: %s（実測 %d項目）" % (k, meas[k]))
        elif tbl[k] != meas[k]:
            warn.append("§7 の数字が古い: %s（表 %d → 実測 %d）" % (k, tbl[k], meas[k]))
    for k in sorted(set(tbl) - set(meas)):
        warn.append("§7 にあるが実測に無い: %s（表 %d項目）＝消えた／名前が変わった？"
                    % (k, tbl[k]))
    # 見出しの合計も見る（行ごとが合っていても合計の書き換えを忘れる＝v1.6 で実際に起きた）
    total = sum(meas.values())
    suites = len(meas)
    m = HEAD_RE.search(text)
    if not m:
        warn.append("§7 の見出しからベースラインを読めません（書式が変わった？）"
                    "＝実測は %d項目・%dスイート" % (total, suites))
    else:
        if int(m.group(1).replace(",", "")) != total:
            warn.append("§7 見出しの合計が古い: 表 %s項目 → 実測 %d項目" % (m.group(1), total))
        if int(m.group(2)) != suites:
            warn.append("§7 見出しのスイート数が古い: 表 %s本 → 実測 %d本" % (m.group(2), suites))
    return warn, uncounted


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--measured", required=True, help="「名前<TAB>項目数」のTSV（- で標準入力）")
    ap.add_argument("--ledger", default=DEFAULT_LEDGER)
    a = ap.parse_args()

    if not os.path.isfile(a.ledger):
        # ★黙って「食い違いなし」にしない★＝台帳が読めないのと合っているのは別
        print("  ⚠️ %s が読めません＝§7 との照合をしていません"
              % os.path.relpath(a.ledger, PROJ), file=sys.stderr)
        return 2
    meas = read_measured(a.measured)
    if not meas:
        print("  ⚠️ 実測が1件も読めません＝§7 との照合をしていません", file=sys.stderr)
        return 2

    warn, uncounted = compare(meas, io.open(a.ledger, encoding="utf-8").read())
    if warn:
        print("")
        print("  ⚠️ rules/testing.md §7 と実測が食い違っています（%d件）" % len(warn))
        print("     §7 の数字は手書きで、これまで6度 腐りました。直してからコミットしてください。")
        for w in warn:
            print("       ・" + w)
        print("     （この警告でテストは落ちません＝テストの合否とは別の軸です）")
    if uncounted:
        print("")
        print("  ℹ️ 項目数を数えられなかったスイート %d本"
              "＝サマリ行が §6-5 の規定形でない／落ちている:" % len(uncounted))
        print("       " + " ".join(uncounted))
        print("     （数字の照合から外しています＝毎回鳴る警告は読まれなくなるため）")
    if not warn and not uncounted:
        print("  ✅ rules/testing.md §7 の数字は実測と一致しています（%d項目・%dスイート）"
              % (sum(meas.values()), len(meas)))
    return 1 if warn else 0


if __name__ == "__main__":
    sys.exit(main())
