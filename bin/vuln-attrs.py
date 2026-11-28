#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""hana-tools の「設定項目」（docs §22）から、脆弱性チェックの相手になるソフトの一覧を取り出す。

なぜ要るか（便 M-20261124T131145-management-147eaa・社長ご承認 2026-11-24）
  11/24 に社長とマネジメントが hana-tools の設定項目へ初回登録を終え、**正は hana-tools** に
  なった（社長「今後何かあった場合は、これを見ながら対応していきましょう」）。
  毎朝のチェックが `data/management/servers.md` を読み続けると、hana-tools だけ直した値と食い違う。

出す形は `bin/vuln-ledger.py --json` と同じ（items／superseded／unsure／unreadable）
  ＝`bin/vuln-check.py` の突き合わせ・文面・既報の管理は1行も変えずに読み先だけ替えられる。
  版の字面の読み方（製品名・ディストリのパッチ版・「不明」の書き方）は vuln-ledger.py の
  関数をそのまま使う＝**同じ判定を2箇所に持たない**。

★守ること★
  (1) **列は ID で指す**（名前は管理画面で変わりうる＝hana-tools 統括の運用ルール）。
      知っている ID は下の KNOWN。**知らない「version 型」の列が増えたら、名前から製品を読み、
      それも読めなければ `unreadable` に出す**（黙って無視しない＝新しい列を足したのに
      チェックされていない、を作らない）。
  (2) **版が空・不明は「要確認」**（「該当なし」に倒さない）。
  (3) **共有の列（OS・nginx）はサーバー（キー）ごとに1回**だけ数える。同じサーバーに
      プロジェクトが10あっても10回報告しない。
  (4) **PHP はプロジェクトごと**（共用サーバーはサイトごとに版が違う）。サーバーにひもづかない
      プロジェクトにも PHP が入っている＝**キーなしの行も読む**。
      ただし「サーバーにも付いておらず、PHP も空」のプロジェクトは台帳に載っていないのと同じ
      なので要確認に出さない（159 プロジェクト全部に「PHP 要確認」を出すと本物が埋もれる）。
  (5) 状態が「解約済み」（サーバー）・「閉鎖」（サイト）のものは突き合わせない（superseded）。
  (6) **読むだけ**。hana-tools へ書かない。ファイルも書かない。認証情報に触れない。
  (7) **取れなかったことを「ソフト0件」と言わない**＝API の失敗・形の変化は ok:false・終了コード 1。

使い方:
  python3 bin/vuln-attrs.py            # 人が読む形
  python3 bin/vuln-attrs.py --json     # 機械が読む形（vuln-check.py が使う）
  テスト用: --defs <definitions.json> --table <table.json>

触ったら必ず流すこと：bash bin/test-vuln-attrs.sh
"""

import importlib.util
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# 版の字面の読み方は vuln-ledger.py が正（ファイル名にハイフンがあるので importlib で読む）
_spec = importlib.util.spec_from_file_location("vuln_ledger", os.path.join(ROOT, "bin", "vuln-ledger.py"))
VL = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(VL)

# ── 知っている列（ID → 製品）。None ＝値そのものに製品名が入る（OS 列は「Ubuntu 25.04」）──
#   2026-11-24 時点の定義。控え＝data/management/hana-tools-attributes-guide.md
KNOWN = {
    5: None, 15: None,            # OS（本番／ステージング）
    6: "nginx", 16: "nginx",
    29: "PHP", 31: "PHP",         # PHP（使用中）
    30: "PHP", 32: "PHP",         # PHP（併存）＝型は text・カンマ区切りで複数
    23: "WordPress",
}
MULTI = {30, 32}                  # 併存の列＝空が普通（空を要確認にしない）
STATUS_SERVER = {9, 19}           # サーバーの状態（shared）
STATUS_SITE = {28}                # サイトの状態（individual）
CMS_COL = 22
RETIRED = ("解約済み", "閉鎖")
# 「このサーバーではそのソフトを使っていない」の書き方。★空欄とは別物★
#   空欄＝分からない（要確認）／これらの語＝使っていないと確かめた（突き合わせない）。
#   これが無いと、nginx を使っていないサーバーまで nginx の告知のたびに要確認へ並ぶ
#   （実測 2026-11-28＝nginx の列が空のサーバーが 24台）。空欄を「使っていない」と読み替えは
#   しない＝確かめた人が書いたときだけ外す。
NOT_USED = ("なし", "使用なし", "未使用", "不使用", "対象外")


def is_blank(v):
    return v is None or str(v).strip() == ""


def product_for(col):
    """(製品名 or None, 判定できたか)。None かつ True ＝値から読む列（OS）。"""
    cid = col["id"]
    if cid in KNOWN:
        return KNOWN[cid], True
    if re.search(r"(?i)^\s*OS\s*$", col.get("name") or ""):
        return None, True
    for name, rx in VL.PRODUCT_PATTERNS:
        if rx.search(col.get("name") or ""):
            return name, True
    return None, False


def software_columns(defs):
    """[(グループ, 列)]。version 型の列と、知っている ID の列。"""
    out = []
    for g in defs:
        for c in g.get("columns") or []:
            if c.get("type") == "version" or c.get("id") in KNOWN:
                out.append((g, c))
    return out


def cell(row, cid):
    c = (row.get("cells") or {}).get(str(cid))
    return c.get("value") if isinstance(c, dict) else None


def key_of(row, gid):
    k = (row.get("keys") or {}).get(str(gid))
    return k if isinstance(k, dict) else None


def owners(rows):
    names = []
    for r in rows:
        n = (r.get("client") or {}).get("client_name")
        if n and n not in names:
            names.append(n)
    if len(names) > 3:
        return "・".join(names[:3]) + " ほか" + str(len(names) - 3) + "社"
    return "・".join(names)


def classify(where, product, value, items, unsure, unreadable):
    """1つのセルを items／unsure／unreadable に振り分ける（判定は vuln-ledger.py と同じ）。"""
    if not is_blank(value) and str(value).strip() in NOT_USED:
        return                                # 使っていないと確かめてある＝相手にしない
    why = "版が空" if is_blank(value) else VL.unknown_reason(str(value))
    # ★hana-tools 側の約束の書き方★＝バージョンで確定できないものは「要確認」と書く
    #   （guide の「守ること」8）。servers.md には無かった書き方なので、ここで受ける。
    if not why and "要確認" in str(value):
        why = "「" + str(value).strip() + "」と書かれている"
    if why:
        unsure.append(dict(where, kind="missing_in_ledger", product=product, version=None,
                           reason=(product + " の" if product else "") + why + "＝hana-tools の設定項目で確かめる"))
        return
    # 1セルに複数の版（「8.1.34, 7.4.33」）があっても extract_products が全部拾う
    #   ＝ここで区切らない（区切る処理を足したら同じ動きの重複だった・2026-11-28 変異テスト）。
    for seg in [str(value)]:
        got = VL.extract_products(seg, default_product=product)
        if not got:
            unreadable.append(dict(where, raw=seg, reason="ソフトの名前も版も読み取れない"))
            continue
        for prod, version, raw_seg, is_old in got:
            rec = dict(where, product=prod, version=version, segment=raw_seg, current=not is_old)
            if version is None:
                unsure.append(dict(rec, kind="name_only", reason=prod + " は名前だけで版が書かれていない"))
            elif VL.DISTRO_SUFFIX_RE.search(version):
                items.append(dict(rec, distro_patched=True))
            else:
                items.append(dict(rec, distro_patched=False))


def read_attrs(defs, table):
    items, superseded, unsure, unreadable = [], [], [], []
    cols = software_columns(defs)
    groups = {g["id"]: g for g in defs}

    # 製品を判定できない version 列＝黙って無視しない
    usable = []
    for g, c in cols:
        product, okp = product_for(c)
        if not okp:
            unreadable.append({"section": g.get("name") or "", "id": "（列の定義）", "owner": "",
                               "column": c.get("name") or "", "raw": "列 ID " + str(c.get("id")),
                               "reason": "version 型の列だが、どのソフトの版か判定できない"
                                         "（bin/vuln-attrs.py の KNOWN に ID を足す）"})
            continue
        usable.append((g, c, product))

    for g, c, product in usable:
        gid, cid, shared = g["id"], c["id"], c.get("scope") == "shared"
        section = g.get("name") or ""
        if shared:
            # ★サーバー（キー）ごとに1回★
            by_key = {}
            for r in table:
                k = key_of(r, gid)
                if k:
                    by_key.setdefault(k["id"], {"key": k, "rows": []})["rows"].append(r)
            for kid in sorted(by_key):
                k, rows = by_key[kid]["key"], by_key[kid]["rows"]
                value = next((cell(r, cid) for r in rows if not is_blank(cell(r, cid))), None)
                where = {"section": section, "id": k.get("name") or ("キー " + str(kid)),
                         "owner": owners(rows), "column": c.get("name") or "",
                         "raw": "" if value is None else str(value), "key_id": kid, "column_id": cid}
                status = next((cell(r, s) for s in STATUS_SERVER for r in rows
                               if not is_blank(cell(r, s))), None)
                if status in RETIRED:
                    if not is_blank(value):
                        superseded.append(dict(where, product=product, version=str(value),
                                               reason="サーバーの状態が「" + str(status) + "」"))
                    continue
                classify(where, product, value, items, unsure, unreadable)
        else:
            for r in table:
                value = cell(r, cid)
                k = key_of(r, gid) if groups.get(gid, {}).get("key_label") else None
                proj = (r.get("project") or {})
                pname = proj.get("project_name") or ("プロジェクト " + str(proj.get("id")))
                if is_blank(value):
                    # 空を要確認にするのは「そのソフトがあるはず」と言える行だけ
                    if cid in MULTI:
                        continue      # 併存が空＝併存している版は無い（これが普通）。要確認ではない
                    if cid == 23:
                        expect = cell(r, CMS_COL) == "WordPress"
                    else:
                        expect = k is not None            # サーバーに載っているのに PHP が空
                    if not expect:
                        continue
                where = {"section": section, "id": pname + ("＠" + k["name"] if k and k.get("name") else ""),
                         "owner": (r.get("client") or {}).get("client_name") or "",
                         "column": c.get("name") or "", "raw": "" if value is None else str(value),
                         "project_id": proj.get("id"), "column_id": cid}
                status = next((cell(r, s) for s in STATUS_SITE if not is_blank(cell(r, s))), None)
                if status in RETIRED:
                    if not is_blank(value):
                        superseded.append(dict(where, product=product, version=str(value),
                                               reason="サイトの状態が「" + str(status) + "」"))
                    continue
                classify(where, product, value, items, unsure, unreadable)

    # プロジェクトにひもづいていないキー（サーバー）は横断表に出てこない＝値を読めない
    assigned = {(gid, k["id"]) for r in table for gid in groups for k in [key_of(r, gid)] if k}
    orphans = [{"section": g.get("name") or "", "id": k.get("name") or "", "key_id": k.get("id")}
               for g in defs for k in (g.get("keys") or []) if (g["id"], k.get("id")) not in assigned]

    unsure = VL.prune_name_only(items, unsure)
    return {"ledger": "hana-tools 設定項目（attributes）", "source": "attrs",
            "items": items, "superseded": superseded, "unsure": unsure, "unreadable": unreadable,
            "orphan_keys": orphans}


def api(sub):
    r = subprocess.run(["bash", os.path.join(ROOT, "bin", "hana-api.sh"), sub],
                       capture_output=True, text=True, cwd=ROOT, timeout=90)
    return json.loads(r.stdout)


def unwrap(raw, what):
    if not isinstance(raw, dict) or raw.get("success") is not True or not isinstance(raw.get("data"), list):
        msg = raw.get("message") if isinstance(raw, dict) else None
        raise ValueError(what + " を取得できません" + ("：" + str(msg)[:120] if msg else "（応答の形が想定と違う・認証切れの可能性）"))
    return raw["data"]


def main(argv):
    as_json = "--json" in argv
    opt = {}
    for flag in ("--defs", "--table"):
        if flag in argv:
            opt[flag] = argv[argv.index(flag) + 1]
    # 環境変数でも差し替えられる。用途は**テスト**＝vuln-check.py 経由（引数を渡せない経路）で
    # 架空の応答を読ませるため。本番で設定しない（_bizday.py の MYAGENT_JP_HOLIDAYS と同じ扱い）。
    for flag, env in (("--defs", "VULN_ATTRS_DEFS"), ("--table", "VULN_ATTRS_TABLE")):
        if flag not in opt and os.environ.get(env):
            opt[flag] = os.environ[env]
    try:
        if "--defs" in opt and "--table" in opt:
            with open(opt["--defs"], encoding="utf-8") as fh:
                raw_d = json.load(fh)
            with open(opt["--table"], encoding="utf-8") as fh:
                raw_t = json.load(fh)
        else:
            raw_d, raw_t = api("attr-definitions"), api("attr-table")
        defs, table = unwrap(raw_d, "設定項目の定義"), unwrap(raw_t, "設定項目の横断表")
        if not defs:
            raise ValueError("設定項目の定義が0件です（定義が消えた？）")
    except Exception as e:                    # noqa: BLE001  理由を呼び出し側へ渡す
        print(json.dumps({"ok": False, "message": "hana-tools の設定項目を読めません: " + str(e)[:200]},
                         ensure_ascii=False))
        return 1
    res = read_attrs(defs, table)
    if as_json:
        res["summary"] = VL.product_summary(res["items"])
        res["ok"] = True
        print(json.dumps(res, ensure_ascii=False, indent=2))
        return 0
    print("# hana-tools 設定項目の読み取り")
    print()
    print("## 突き合わせに使える（" + str(len(res["items"])) + "件）")
    for p, vs in VL.product_summary(res["items"]).items():
        print("- " + p + ": " + " / ".join(vs))
    print()
    print("## 要確認＝確定させない（" + str(len(res["unsure"])) + "件）")
    for u in res["unsure"]:
        print("- [" + u["section"] + "] " + u["id"] + "：" + u["reason"])
    print()
    print("## 状態が解約済み・閉鎖＝突き合わせない（" + str(len(res["superseded"])) + "件）")
    print("## 読めなかったもの（" + str(len(res["unreadable"])) + "件）")
    for u in res["unreadable"]:
        print("- [" + u["section"] + "] " + u["id"] + "／" + u["column"] + "：" + u["reason"])
    print("## プロジェクトにひもづいていないサーバー（" + str(len(res["orphan_keys"])) + "件）＝横断表に出ないので値を読めません")
    for o in res["orphan_keys"]:
        print("- [" + o["section"] + "] " + o["id"])
    print()
    print("合計: 使える " + str(len(res["items"])) + " ／ 要確認 " + str(len(res["unsure"]))
          + " ／ 読めなかった " + str(len(res["unreadable"])))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
