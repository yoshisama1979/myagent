#!/usr/bin/env python3
"""hana-tools「設定項目」（外部API docs §22）へ送る本文を、API を叩く前に検証する。

★手元でも見る理由（規約ではなく機械で落とす）★
  ① **グループ・列・キーの追加は API から取り消せない**（§22-0 末尾＝名前・型の変更と削除は
     管理画面の管理者だけ）。綴り違いで作った定義は人に消してもらうしかなく、それまで
     横断表に残り続ける。422 で弾かれるより「通ってしまう間違い」のほうが高くつく。
  ② 🚨 認証情報を値・コメント・名前のどこにも書かない（§22-9）は、規約の文だけでは守れない。
  ③ 同じキーを2回持つ JSON は PHP の json_decode が**後勝ち**で読む。手元で先頭だけ見る検査は
     「検証した値と実際に書かれる値が違う」形になる（2026-10-07 billing_status の教訓）。
     json.loads も jq も重複を黙って畳むので object_pairs_hook でしか見えない。

使い方:  python3 bin/hana-attr-body.py <種類> < 本文JSON
  種類:  group | column | key | key-assign | cells
終了:    0=OK ／ 1=不正（stdout に {"success": false, "message": "..."} を1行）

このツールは**読むだけ**＝送信も書き込みもしない。送るのは bin/hana-api.sh の仕事。
"""
import json
import re
import sys
from datetime import date
from decimal import Decimal

COLUMN_TYPES = ("text", "number", "date", "select", "version")
COLUMN_SCOPES = ("individual", "shared")
CELL_FIELDS = ("column_id", "value", "date", "comment")

# 🚨 認証情報の持ち込み検知（§22-9）。語そのものではなく「値が付いている形」を見る＝
#    「パスワードは1Passwordの『ycom3』に」のような**保管場所の記述は通す**ための線引き。
SECRET_PATTERNS = (
    (re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"), "秘密鍵の本体"),
    (re.compile(r"\bssh-(?:rsa|ed25519|dss)\s+AAAA"), "SSH 鍵の本体"),
    (re.compile(r"(?i)\bx-api-token\s*[:=]\s*\S"), "API トークン"),
    (re.compile(r"(?i)\bauthorization\s*:\s*(?:bearer|basic)\s+\S"), "認証ヘッダ"),
    (re.compile(r"(?i)\b(?:password|passwd|pwd|secret|api[_-]?key|token)\s*[:=：＝]\s*\S"),
     "「項目名=値」の形の認証情報"),
    # 日本語のラベルも見る（2026-11-20 Codexレビュー🔴＝英語の語だけでは素通りしていた）。
    # 区切り（: ＝ 等）が無ければ当たらない＝「合言葉は 1Password の『ycom3』に」は通る。
    (re.compile(r"(?:パスワード|ﾊﾟｽﾜｰﾄﾞ|ぱすわーど|合言葉|暗証番号|秘密鍵|認証鍵|"
                r"トークン|アクセスキー|シークレット|API\s?キー)\s*[:=：＝]\s*\S"),
     "日本語で書いた「項目名＝値」の形の認証情報"),
    (re.compile(r"[a-zA-Z][a-zA-Z0-9+.\-]*://[^/\s:@]+:[^/\s@]+@"), "URL に埋め込んだ利用者名と合言葉"),
)


class Bad(Exception):
    pass


def reject_constant(name):
    """NaN / Infinity は Python の json が読んでしまうが、JSON の規格外＝
    PHP の json_decode は受けない。手元で落として理由を言う。"""
    raise Bad("数値に " + name + " は使えません（JSON の規格外で、"
              "サーバー側の json_decode が読めません）")


def fail(msg):
    raise Bad(msg)


def no_dup(pairs):
    """同じキーが2回あれば落とす（後勝ちで読まれるため、手元の検査と中身が食い違う）。"""
    keys = [k for k, _ in pairs]
    dups = sorted({k for k in keys if keys.count(k) > 1})
    if dups:
        fail("同じ項目が2回書かれています（" + " / ".join(dups)
             + "）。どちらが書かれるかはサーバ側の解釈に依るため送りません")
    return dict(pairs)


def scan_secrets(raw):
    for pat, what in SECRET_PATTERNS:
        m = pat.search(raw)
        if m:
            fail("🚨 認証情報らしいもの（" + what + "）が本文に入っています。"
                 "設定項目には値・コメント・名前のどこにも認証情報を登録しません（docs §22-9）。"
                 "**保管場所だけ**を書いてください（例「1Password の『ycom3』項目」）。"
                 "検知した形: " + json.dumps(m.group(0)[:40], ensure_ascii=False))


def scan_secrets_deep(node, where="本文"):
    """★生の文字列だけ見ては足りない★＝JSON のエスケープで隠せる。
    `{"name": "\\u0070assword=Hunter2"}` は生のままでは「password」の語が無いので
    素通りし、サーバー側で復号されて `password=Hunter2` として登録される
    （2026-11-20 Codexレビュー🔴・実物で再現）。復号後の値とキーを全部なめる。"""
    if isinstance(node, str):
        scan_secrets(node)
    elif isinstance(node, dict):
        for k, v in node.items():
            if isinstance(k, str):
                scan_secrets(k)
            scan_secrets_deep(v, where)
    elif isinstance(node, list):
        for v in node:
            scan_secrets_deep(v, where)


def want_str(v, name, maxlen, allow_none=False, empty_hint=""):
    if v is None:
        if allow_none:
            return None
        fail(name + " は文字列で指定してください（null は使えません）")
    if isinstance(v, bool) or not isinstance(v, str):
        fail(name + " は JSON の文字列で指定してください（数値や true/false は 422 になります）"
             "。渡された値: " + json.dumps(v, ensure_ascii=False))
    s = v.strip()
    if not s:
        # ★空文字で落とす理由を言い切る★＝docs §22 は「どれも空可」と読めるので、
        #   落とされた人が「仕様と違う」で止まらないよう、消し方（null）まで書く
        #   （2026-11-20 Codexレビュー🟡）。空文字と null のどちらが保存されるかは
        #   サーバー側の解釈に依るため、意図が1つに決まる null だけを通す。
        fail(name + " が空です（空白だけも空と同じ扱いです）" + empty_hint)
    if len(s) > maxlen:
        fail(name + " は " + str(maxlen) + " 文字までです（渡された長さ: " + str(len(s)) + "）")
    return s


def want_int(v, name, allow_none=False):
    if v is None:
        if allow_none:
            return None
        fail(name + " は数値（ID）で指定してください")
    if isinstance(v, bool) or not isinstance(v, int):
        fail(name + " は JSON の整数（ID）で指定してください。渡された値: "
             + json.dumps(v, ensure_ascii=False))
    if v <= 0:
        fail(name + " は1以上の ID です（渡された値: " + str(v) + "）")
    return v


# 定義の追加（group / column / key）だけに付ける一言。★取り消せない★ことが
# 「知らない項目で落とす」判断の理由なので、セルの書き込みには付けない（セルは書き直せる）。
UNDO_NOTE = "綴り違いのまま作った定義は API からは消せません（docs §22-0）"


def only_keys(body, allowed, where, note=""):
    """知らない項目は落とす。★定義の追加は取り消せない★ので綴り違いを通さない。
    例：key_label を keylabel と書くと「キーの無いグループ」が黙って出来上がり、
        以後そのグループに shared の列を作れない（§22-3 で 422）。"""
    extra = sorted(set(body) - set(allowed))
    if extra:
        fail(where + " に知らない項目があります（" + " / ".join(extra)
             + "）。使えるのは " + " / ".join(allowed) + " です。"
             + (note or "").strip())


def check_date(v, name):
    if v is None:
        return
    # ★長さの上限を10にしないこと★＝"2026-12-310" が「10文字まで」で落ちると、
    #   直す人は桁を詰めれば通ると読む。落とす理由は**形が違う**こと（下の fullmatch）。
    s = want_str(v, name, 32)
    # fullmatch＝部分一致で読まない。"2026-12-310" を12/31と読む事故は実害があった（2026-11-15）。
    m = re.fullmatch(r"(\d{4})-(\d{2})-(\d{2})", s)
    if not m:
        fail(name + " は YYYY-MM-DD で指定してください（渡された値: "
             + json.dumps(v, ensure_ascii=False) + "）")
    try:
        date(int(m.group(1)), int(m.group(2)), int(m.group(3)))
    except ValueError:
        fail(name + " は実在する日付ではありません（渡された値: " + s + "）")


def check_group(body):
    only_keys(body, ("name", "key_label"), "グループの追加", UNDO_NOTE)
    if "name" not in body:
        fail("name は必須です（グループの名前）")
    want_str(body["name"], "name", 100)
    if "key_label" in body:
        want_str(body["key_label"], "key_label", 100, allow_none=True)


def check_column(body):
    only_keys(body, ("name", "type", "scope", "options"), "列の追加", UNDO_NOTE)
    for req in ("name", "type", "scope"):
        if req not in body:
            fail(req + " は必須です（列の追加は name・type・scope が必須）")
    want_str(body["name"], "name", 100)
    t = body["type"]
    if t not in COLUMN_TYPES:
        fail("type は " + " / ".join(COLUMN_TYPES) + " のどれかです（渡された値: "
             + json.dumps(t, ensure_ascii=False) + "）")
    sc = body["scope"]
    if sc not in COLUMN_SCOPES:
        fail("scope は " + " / ".join(COLUMN_SCOPES) + " のどちらかです（渡された値: "
             + json.dumps(sc, ensure_ascii=False) + "）")
    if t == "select":
        if "options" not in body:
            fail("select 型の列には options（選択肢の配列）が必須です")
        opts = body["options"]
        if not isinstance(opts, list) or not opts:
            fail("options は1つ以上の文字列の配列です")
        seen = []
        for i, o in enumerate(opts):
            s = want_str(o, "options[" + str(i) + "]", 50)
            if s in seen:
                fail("options に同じ選択肢が2つあります（前後の空白を除くと同じ: "
                     + json.dumps(s, ensure_ascii=False) + "）")
            seen.append(s)
    elif "options" in body:
        fail("options は select 型のときだけ指定できます（type=" + json.dumps(t, ensure_ascii=False)
             + " で指定すると 422）")


def check_key(body):
    only_keys(body, ("name",), "キーの追加", UNDO_NOTE)
    if "name" not in body:
        fail("name は必須です（キーの名前＝サーバー1台につき1キー）")
    want_str(body["name"], "name", 100)


def check_key_assign(body):
    only_keys(body, ("group_id", "key_id"), "キーの割り当て")
    if "group_id" not in body:
        fail("group_id は必須です")
    want_int(body["group_id"], "group_id")
    # ★key_id は「項目として必須・値は null を許す」（§22-5）。省略は 422 になる決まりで、
    #   理由は「入力漏れで割り当てを外す事故を防ぐため」＝手元でも同じ理由で落とす。
    if "key_id" not in body:
        fail("key_id は項目として必須です（外すときは明示的に null を書きます）。"
             "省略は入力漏れと区別できないため送りません（docs §22-5）")
    want_int(body["key_id"], "key_id", allow_none=True)


def check_cells(body):
    only_keys(body, ("cells",), "セルの書き込み")
    if "cells" not in body:
        fail("cells は必須です（{\"cells\": [{\"column_id\": 10, \"value\": \"8.3.36\"}]}）")
    cells = body["cells"]
    if not isinstance(cells, list):
        fail("cells は配列です")
    if not 1 <= len(cells) <= 100:
        fail("cells は1〜100件です（渡された件数: " + str(len(cells)) + "）")
    seen = []
    for i, c in enumerate(cells):
        where = "cells[" + str(i) + "]"
        if not isinstance(c, dict):
            fail(where + " は JSON オブジェクトです")
        only_keys(c, CELL_FIELDS, where)
        if "column_id" not in c:
            fail(where + " に column_id がありません")
        cid = want_int(c["column_id"], where + ".column_id")
        if cid in seen:
            fail("同じ column_id を1回の書き込みで2回指定しています（" + str(cid)
                 + "）。1回にまとめてください（docs §22-7）")
        seen.append(cid)
        if "date" in c:
            check_date(c["date"], where + ".date")
        if "comment" in c:
            want_str(c["comment"], where + ".comment", 2000, allow_none=True,
                     empty_hint="。消すときは null を書いてください（空文字は送りません）")
        if "value" in c:
            check_value(c["value"], where + ".value")


def check_value(v, name):
    if v is None:
        return
    if isinstance(v, bool):
        fail(name + " に true/false は使えません（JSON の文字列か数値です）")
    if isinstance(v, (int, Decimal, float)):
        # number 型の列だけが数値を受ける。桁は decimal(15,4)（§22-7）。
        # ★文字列の見た目で桁を数えないこと★＝`0.00001` は repr が "1e-05" になり
        #   「"." が無い」ので小数5桁が素通りしていた（2026-11-20 Codexレビュー🔴）。
        #   main() で parse_float=Decimal にして、十進のまま数える。
        d = v if isinstance(v, Decimal) else Decimal(str(v))
        if not d.is_finite():
            fail(name + " は有限の数値で指定してください（渡された値: " + str(v) + "）")
        if abs(d) >= Decimal(10) ** 11:
            fail(name + " の絶対値は 100,000,000,000 未満です（渡された値: " + str(d) + "）")
        places = -d.normalize().as_tuple().exponent   # 末尾の0は桁に数えない
        if places > 4:
            fail(name + " の小数は4桁までです（渡された値: " + str(d) + "）")
        return
    if not isinstance(v, str):
        fail(name + " は文字列か数値です。渡された値: " + json.dumps(v, ensure_ascii=False))
    # 型が分からなくても言えること＝255文字を超える文字列を受ける列は1つも無い
    # （text・version が255・select が50・date は10文字・number は数値）。
    if len(v.strip()) > 255:
        fail(name + " は255文字までです（どの型の列も255文字を超える文字列は受けません。"
             "渡された長さ: " + str(len(v.strip())) + "）")


CHECKS = {
    "group": check_group,
    "column": check_column,
    "key": check_key,
    "key-assign": check_key_assign,
    "cells": check_cells,
}


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in CHECKS:
        print(json.dumps({"success": False, "message":
              "使い方: hana-attr-body.py <" + " | ".join(CHECKS) + "> < 本文JSON"},
              ensure_ascii=False))
        return 1
    raw = sys.stdin.read()
    try:
        if not raw.strip():
            fail("本文が空です")
        scan_secrets(raw)
        try:
            body = json.loads(raw, object_pairs_hook=no_dup,
                              parse_float=Decimal, parse_constant=reject_constant)
        except Bad:
            raise
        except ValueError as e:
            fail("本文が JSON として読めません（" + str(e) + "）")
        if not isinstance(body, dict):
            fail("本文は JSON オブジェクト（{...}）で渡してください")
        # ★復号してからもう一度見る★（上の scan_secrets(raw) だけでは \uXXXX で隠せる）
        scan_secrets_deep(body)
        CHECKS[sys.argv[1]](body)
    except Bad as e:
        print(json.dumps({"success": False, "message": str(e)}, ensure_ascii=False))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
