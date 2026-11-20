#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""管理サーバー・ドメイン台帳（data/management/servers.md）から
「どのお客様の・どのサーバーで・どのソフトの・どのバージョンが動いているか」を機械で取り出す。

なぜ要るか（便 M-20261119T173506-management-ef1ebb・社長ご指示 2026-11-19）
  10月の PHP2Shell では**管理サーバーの一覧が無く、約130台を1台ずつ調べた**。
  毎朝の脆弱性チェックは「台帳にあるソフトだけ突き合わせる」ので、
  まず台帳を機械で読めないと始まらない。

★この道具が守ること★
  (1) **推測で確定させない**。版が無い・書き方が揺れている・製品名が疑わしいものは
      すべて `要確認` に出す（「該当なし」に倒さない＝便 046b29 の運用ルール）。
  (2) **読めなかった行は落とさず一覧で返す**（台帳を直すのはマネジメント＝台帳の持ち主）。
  (3) ディストリのパッチ版（8.3.6-0ubuntu0.24.04.12・7.1.33-40.el7 等）は
      **上流の版だけで可否を決めない**ので、印を付けて渡す（仕様書 §6-2）。
  (4) 台帳はお客様名を含み git 外。この道具は**読むだけ**で、ファイルを書かない。

使い方:
  python3 bin/vuln-ledger.py                    # 人が読む形で出す
  python3 bin/vuln-ledger.py --json             # 機械が読む形（vuln-check.py が使う）
  python3 bin/vuln-ledger.py <台帳のパス>        # 別の台帳を読む（テスト用）
"""

import json
import os
import re
import sys

DEFAULT_LEDGER = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "data", "management", "servers.md")

# バージョンらしい字面。`8.3.6-0ubuntu0.24.04.12` `7.1.33-40.el7` `7.4.33-31` `7.4.34-dev` まで1つに取る。
VERSION_RE = re.compile(r"\d+\.\d+(?:\.\d+)*(?:[-+][0-9A-Za-z][0-9A-Za-z.]*)?")

# ソフトの名乗り。★長い名前を先に★（phpMyAdmin を php と読むと版番号を取り違える）。
PRODUCT_PATTERNS = (
    ("phpMyAdmin", re.compile(r"(?i)phpmyadmin")),
    ("WordPress",  re.compile(r"(?i)wordpress|(?<![0-9A-Za-z])WP(?![0-9A-Za-z])")),
    ("Laravel",    re.compile(r"(?i)laravel")),
    ("nginx",      re.compile(r"(?i)nginx")),
    ("Apache",     re.compile(r"(?i)apache")),
    ("Ubuntu",     re.compile(r"(?i)ubuntu")),
    ("CentOS",     re.compile(r"(?i)cent\s?os")),
    ("Docker",     re.compile(r"(?i)docker")),
    ("テーマ",      re.compile(r"(?i)twentytwenty\w*")),
    ("PHP",        re.compile(r"(?i)php")),
)

# 「分からない」の書き方（台帳の実在表記）。ここに当たったら 要確認 にする。
UNKNOWN_WORDS = ("未確認", "不明", "未記載", "確認", "見込み", "—", "-", "–", "")

# ディストリ・事業者が独自に振る版の印。上流の版だけで可否を決めない（仕様書 §6-2）。
DISTRO_SUFFIX_RE = re.compile(r"(?i)[-+](?:\d+)?(?:ubuntu|el\d|deb|dev|dfsg|rpm)|[-+]\d+$")


def strip_markup(s):
    """太字・リンクの飾りを落とす（台帳は **5.6.40** のように強調で書かれる）。"""
    s = s.replace("**", "").replace("`", "")
    s = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", s)
    return s.strip()


def split_rows(text):
    """見出しを覚えながら、表の行を (節, 見出しの並び, セルの並び) で返す。

    ★表ごとに列の名前が違う★（A は「ホスト名/顧客・用途/…/PHP 等」、B は「ドメイン/アカウント/PHP」）。
    位置で決め打ちすると別の表で意味がずれるので、**毎回ヘッダを読んで名前で引く**。
    """
    section = ""
    headers = None
    for raw in text.splitlines():
        line = raw.rstrip()
        if line.startswith("#"):
            section = strip_markup(line.lstrip("#").strip())
            headers = None            # 見出しが変わったら表も終わり
            continue
        if not line.startswith("|"):
            headers = None
            continue
        cells = [strip_markup(c) for c in line.strip().strip("|").split("|")]
        if all(re.fullmatch(r":?-{2,}:?", c.replace(" ", "")) for c in cells if c != ""):
            continue                  # |---|---| の区切り行
        if headers is None:
            headers = cells
            continue
        yield section, headers, cells


def role_of(header):
    """列の名前から役割を決める。"""
    h = header
    if "PHP" in h.upper():
        return "software_php"
    if "OS" in h.upper() or "構成" in h:
        return "software"
    if any(w in h for w in ("顧客", "用途", "主なドメイン", "元請", "運営", "事業者", "アカウント")):
        return "owner"
    if "状態" in h:
        return "state"
    if "次の作業" in h:
        return "next"
    return "other"


def version_spans(cell):
    return [(m.start(), m.end(), m.group(0)) for m in VERSION_RE.finditer(cell)]


def extract_products(cell, default_product=None):
    """セルから (ソフト名, バージョン, もとの字面) を取り出す。

    ★手順★ ①版の字面の位置を先に取る ②ソフトの名乗りを探すが、**版の内側に落ちた名乗りは捨てる**
    （`8.3.6-0ubuntu0.24.04.12` の "ubuntu" を OS の名乗りと読むと、PHP の版が割れる）
    ③名乗りごとに区間へ切り、その区間の版を割り当てる。先頭の区間は列名が PHP のときだけ PHP とみなす。
    """
    spans = version_spans(cell)

    def inside_version(pos):
        return any(a <= pos < b for a, b, _ in spans)

    markers = []
    for name, pat in PRODUCT_PATTERNS:
        for m in pat.finditer(cell):
            if inside_version(m.start()):
                continue
            # 既に長い名前で取った位置は使わない（phpMyAdmin の "php" を二重に数えない）
            if any(a <= m.start() < b for a, b, _ in markers):
                continue
            markers.append((m.start(), m.end(), name))
    markers.sort()

    segments = []
    if markers:
        if markers[0][0] > 0 and default_product:
            segments.append((default_product, cell[:markers[0][0]]))
        for i, (pos, _end, name) in enumerate(markers):
            stop = markers[i + 1][0] if i + 1 < len(markers) else len(cell)
            segments.append((name, cell[pos:stop]))
    elif default_product:
        segments.append((default_product, cell))

    out = []
    for name, seg in segments:
        old_spans = superseded_spans(seg)
        vers = [(v, any(a <= st < b for a, b in old_spans))
                for st, _en, v in version_spans(seg)]
        vers = [v for v, _old in vers]
        old_flags = {v: o for v, o in
                     [(vv, any(a <= st < b for a, b in old_spans))
                      for st, _en, vv in version_spans(seg)]}
        # 「8.5」と「8.5.4-…」が並ぶとき、系列だけの表記は落とす（php8.5 8.5.4-0ubuntu1.5）
        detailed = [v for v in vers if v.count(".") >= 2]
        if detailed:
            vers = [v for v in vers if v.count(".") >= 2]
        if not vers:
            out.append((name, None, seg.strip(), False))
        else:
            for v in vers:
                out.append((name, v, seg.strip(), old_flags.get(v, False)))
    return out


# 台帳が「もう使っていない版」を書く2つの形。★この2つだけを読む★＝
#   これ以外の言い回しは現役として扱う（見落としより余分な候補のほうが安全）。
#   ① `5.1.6→**5.6.40**` … 矢印の**手前**が旧
#   ② `8.3.36（10/30 に 8.0.30 から）` … 括弧の中で「から」と書かれた版が旧
ARROW_RE = re.compile(r"→|->")
FROM_PAREN_RE = re.compile(r"[（(][^）)]*から[^）)]*[）)]")


def superseded_spans(seg):
    """セルの中で「もう使っていない版」が書かれている位置を返す。"""
    spans = []
    arrows = [m.start() for m in ARROW_RE.finditer(seg)]
    if arrows:
        spans.append((0, arrows[-1]))          # 最後の矢印より手前は全部旧
    for m in FROM_PAREN_RE.finditer(seg):
        spans.append((m.start(), m.end()))
    return spans


def unknown_reason(cell):
    """「分からない」の書き方なら、その理由を返す（分かるなら None）。"""
    c = cell.strip()
    if c in ("", "—", "-", "–"):
        return "台帳の欄が空（" + (c or "空") + "）"
    if c == "同上":
        # ★「同上」の指し先を機械で決めない★＝1行ずれると別のお客様の構成を
        #   そのサーバーのものとして報告する。台帳で書き直してもらう。
        return "「同上」＝上の行と同じ、の指し先は機械で決めない"
    for w in ("未確認", "不明", "未記載", "見込み"):
        if w in c:
            return "台帳に書かれていない（" + c + "）"
    return None


def is_unknown(cell):
    return unknown_reason(cell) is not None


def looks_like_php_version(v):
    """PHP の版に見えるか（Laravel 欄の取り違えを見つけるため）。"""
    m = re.match(r"^(\d+)\.(\d+)", v)
    return bool(m) and m.group(1) in ("5", "7", "8") and v.count(".") >= 2


def read_ledger(path):
    with open(path, encoding="utf-8") as f:
        text = f.read()

    items = []       # 突き合わせに使う（確定・現役）
    superseded = []  # 台帳が「もう使っていない」と書いている版（突き合わせない）
    unsure = []      # 要確認（確定させない）
    unreadable = []  # 読めなかった行（台帳を直してもらう）

    for section, headers, cells in split_rows(text):
        roles = [role_of(h) for h in headers]
        if "software" not in roles and "software_php" not in roles:
            continue      # ドメイン一覧など、ソフトを持たない表は見ない
        ident = cells[0] if cells else ""
        owner = ""
        for h, r, c in zip(headers, roles, cells):
            if r == "owner" and c and not is_unknown(c):
                owner = c
                break
        found_any = False
        for h, r, c in zip(headers, roles, cells):
            if r not in ("software", "software_php"):
                continue
            where = {"section": section, "id": ident, "owner": owner, "column": h, "raw": c}
            why = unknown_reason(c)
            if why:
                unsure.append(dict(where, kind="missing_in_ledger",
                                   product=None, version=None, reason=why))
                found_any = True
                continue
            got = extract_products(c, default_product="PHP" if r == "software_php" else None)
            if not got:
                unreadable.append(dict(where, reason="ソフトの名前も版も読み取れない"))
                continue
            for product, version, raw_seg, is_old in got:
                found_any = True
                rec = dict(where, product=product, version=version, segment=raw_seg,
                           current=not is_old)
                if is_old:
                    superseded.append(dict(rec, reason="台帳で「" + raw_seg
                                           + "」＝もう使っていない版として書かれている"))
                elif version is None:
                    # 構成の記述に名前だけ出てきた形（「nginx + PHP-FPM」）。
                    # 版を持つ行が別の列にあれば後で畳む（下の prune_name_only）。
                    unsure.append(dict(rec, kind="name_only",
                                       reason=product + " は名前だけで版が書かれていない"))
                elif product == "Laravel" and looks_like_php_version(version):
                    # ★ここを黙って PHP に読み替えないこと★＝台帳の要約は「PHP 8.3.36（Docker
                    #   php:8.3-fpm）」と書いており、Laravel の版は 10/11 系が普通。
                    #   どちらなのかは**台帳の持ち主にしか決められない**ので要確認に出す。
                    unsure.append(dict(rec, kind="ambiguous_product",
                                       reason="Laravel の版に PHP の版（" + version
                                       + "）が入っている疑い＝どちらのソフトか台帳で確かめる"))
                elif DISTRO_SUFFIX_RE.search(version):
                    # 確定の山に入れるが、**上流の版だけで可否を決めない**印を立てる
                    items.append(dict(rec, distro_patched=True))
                else:
                    items.append(dict(rec, distro_patched=False))
        if not found_any and ident and not is_unknown(ident):
            unreadable.append({"section": section, "id": ident, "owner": owner,
                               "column": "-", "raw": " | ".join(cells),
                               "reason": "ソフトの列が1つも読めなかった"})

    unsure = prune_name_only(items, unsure)
    return {"ledger": path, "items": items, "superseded": superseded,
            "unsure": unsure, "unreadable": unreadable}


def prune_name_only(items, unsure):
    """★報告を読める量に保つための畳み込み★
    (1) 同じサーバーの同じソフトに**版が分かっている行がある**なら、
        「名前だけ」の行は落とす（`nginx + PHP-FPM` の PHP は構成の説明で、
        版は隣の PHP 列に書いてある＝二重に報告すると本物の穴が埋もれる）。
    (2) 同じ (サーバー, ソフト, 理由) の重複は1件にする。
    版が**どこにも無い**ソフト（nginx など）は残す＝これは本物の「要確認」。
    """
    known = {(it["id"], it["product"]) for it in items}
    out, seen = [], set()
    for u in unsure:
        if u.get("kind") == "name_only" and (u["id"], u.get("product")) in known:
            continue
        key = (u["section"], u["id"], u.get("product"), u["reason"])
        if key in seen:
            continue
        seen.add(key)
        out.append(u)
    return out


def product_summary(items):
    """製品ごとの版の一覧（突き合わせの相手）。"""
    by = {}
    for it in items:
        by.setdefault(it["product"], set()).add(it["version"])
    return {k: sorted(v) for k, v in sorted(by.items())}


def main(argv):
    as_json = "--json" in argv
    paths = [a for a in argv if not a.startswith("--")]
    path = paths[0] if paths else DEFAULT_LEDGER
    if not os.path.isfile(path):
        print(json.dumps({"ok": False,
                          "message": "台帳が見つかりません: " + path}, ensure_ascii=False))
        return 1
    res = read_ledger(path)
    if as_json:
        res["summary"] = product_summary(res["items"])
        res["ok"] = True
        print(json.dumps(res, ensure_ascii=False, indent=2))
        return 0

    print("# 台帳の読み取り: " + path)
    print()
    print("## 突き合わせに使える（" + str(len(res["items"])) + "件）")
    for p, vs in product_summary(res["items"]).items():
        print("- " + p + ": " + " / ".join(vs))
    print()
    kinds = {}
    for u in res["unsure"]:
        kinds[u.get("kind", "other")] = kinds.get(u.get("kind", "other"), 0) + 1
    print("## 要確認＝確定させない（" + str(len(res["unsure"])) + "件"
          + ("／" + " ".join(k + " " + str(v) for k, v in sorted(kinds.items())) if kinds else "")
          + "）")
    for u in res["unsure"]:
        print("- [" + u["section"] + "] " + u["id"] + "：" + u["reason"])
    print()
    print("## 台帳が「もう使っていない」と書いている版＝突き合わせない（"
          + str(len(res["superseded"])) + "件）")
    for u in res["superseded"]:
        print("- [" + u["section"] + "] " + u["id"] + "：" + u["product"]
              + " " + u["version"])
    print()
    print("## 読めなかった行＝台帳を直してください（" + str(len(res["unreadable"])) + "件）")
    for u in res["unreadable"]:
        print("- [" + u["section"] + "] " + u["id"] + "：" + u["reason"])
    print()
    print("合計: 使える " + str(len(res["items"]))
          + " ／ 旧版 " + str(len(res["superseded"]))
          + " ／ 要確認 " + str(len(res["unsure"]))
          + " ／ 読めなかった行 " + str(len(res["unreadable"])))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
