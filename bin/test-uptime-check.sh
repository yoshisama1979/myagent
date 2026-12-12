#!/usr/bin/env bash
# bin/uptime-check.py（サービスの生存確認）の回帰テスト。
#
# rules/testing.md §2 の必須に該当（無人で回る・状態を書く・判定を持つ・ToDo を自動で作る）。
# ★この道具が静かに壊れる形★
#   ① 1回つながらなかっただけで赤を出す（誤報が続くと画面が読まれなくなる）
#   ② 同じ障害で ToDo を何件も作る／戻ったのに赤が残る
#   ③ 対象の一覧が取れなかった・この VPS が外へ出られないだけなのに、全部止まったことにする
#   ④ 起票に失敗したのに「作った」と記録し、二度と作らない
#   ⑤ 設定項目に書かれた値で、このサーバーから内側（IP・社内の名前）を叩く
# ネットワークには出ない（叩く役と hana-tools は偽物）。本番の data/ にも書かない。
#
# 触ったら必ず流すこと：bash bin/test-uptime-check.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ -f "$PROJ/bin/uptime-check.py" ] || { echo "❌ uptime-check.py が無い" >&2; exit 2; }

python3 - "$PROJ" <<'PYEOF'
import datetime as dt, json, os, sys, tempfile

proj = sys.argv[1]
# ★ソースをそのまま読んで動かす（__pycache__ を使わない）★
#   import の仕組みは「更新時刻（秒）と大きさ」が同じなら古いコンパイル結果を使う。わざと壊して確かめる
#   とき、同じ秒のうちに同じ長さで書き戻すと、壊した版が残って別の結果になる（2026-12-12 に実際に起きた：
#   定数を 2→1 に変えて戻したあと、テストが「1」のまま動いた）。
import types
_src = os.path.join(proj, "bin/uptime-check.py")
up = types.ModuleType("up"); up.__file__ = _src
exec(compile(open(_src, encoding="utf-8").read(), _src, "exec"), up.__dict__)

P = N = 0
def ok(m):
    global P; P += 1; print(f"  ✅ {m}")
def ng(m, d=""):
    global N; N += 1; print(f"  ❌ {m}")
    if d: print(f"      → {d}")
def check(cond, m, d=""):
    (ok if cond else ng)(m) if cond else ng(m, d)

T = tempfile.mkdtemp()
assert not T.startswith(up.STATE_DIR), "テストの書き先が本番"
J = up.JST
def at(h, m):                       # 架空の日の時刻
    return dt.datetime(2026, 12, 20, h, m, tzinfo=J)

# 架空の対象（実在の会社名・ドメインを使わない）
TG = [{"key": "https://alpha.example.jp/", "url": "https://alpha.example.jp/", "project_id": 1, "name": "アルファ窓口"},
      {"key": "https://beta.example.jp/",  "url": "https://beta.example.jp/",  "project_id": 2, "name": "ベータ予約"}]
A, B = TG[0]["key"], TG[1]["key"]
UP, DOWN = (True, "HTTP 200"), (False, "HTTP 502")

print("=== 判定：1回の失敗では赤にしない／2回続いたら赤／戻ったら消える ===")
s, acts = up.step(None, TG, {A: DOWN, B: UP}, at(3, 15))
b = up.board(s, at(3, 15))
check(b["down"] == [] and b["up"] == 2 and not acts, "1回目の失敗では赤にしない・何もしない", str(b))
check(s["items"][A]["fails"] == 1 and B not in s["items"], "失敗した回数は覚えている・正常なものは何も持たない")
s, acts = up.step(s, TG, {A: DOWN, B: UP}, at(3, 20))
b = up.board(s, at(3, 20))
check([d["name"] for d in b["down"]] == ["アルファ窓口"] and b["up"] == 1, "2回続いたら赤", str(b))
check(b["down"][0]["since_label"] == "12/20 03:15", f"止まった時刻は最初に失敗した回（{b['down'][0]['since_label']}）")
check(not acts, "赤になっただけでは ToDo を作らない（30分たっていない）")
check(set(b["down"][0]) == {"name", "since", "since_label", "minutes"},
      f"画面へ渡すのは名前と時刻だけ（URL・理由・番号を出さない）（{sorted(b['down'][0])}）")
s2, acts2 = up.step(s, TG, {A: UP, B: UP}, at(3, 25))
check(up.board(s2, at(3, 25))["down"] == [] and not s2["items"] and not acts2,
      "戻ったら赤が消える（ToDo を作る前なら何も書かない）")
s3, _ = up.step(s2, TG, {A: DOWN, B: UP}, at(3, 30))
check(s3["items"][A]["fails"] == 1 and s3["items"][A]["first_fail_at"].startswith("2026-12-20T03:30"),
      "一度戻ったあとの失敗は、1回目から数え直す（止まった時刻も新しくなる）")

print("\n=== ToDo：30分で1回だけ／同じ障害で2件作らない／戻ったら復旧を書く ===")
calls = []
def fake_api(todos=None, fail=None):
    box = {"todos": todos if todos is not None else [], "next": 900}
    def api(*a):
        calls.append(a)
        if fail and a[0] in fail:
            return {"success": False, "message": "失敗"}
        if a[0] == "create-todo":
            box["next"] += 1
            t = dict(json.loads(a[1]), id=box["next"]); box["todos"].append(t)
            return {"success": True, "data": t}
        if a[0] == "todos":
            return {"success": True, "data": box["todos"]}
        if a[0] == "update-todo":
            t = next(x for x in box["todos"] if x["id"] == int(a[1])); t.update(json.loads(a[2]))
            return {"success": True, "data": t}
        raise AssertionError(f"想定外の呼び出し: {a}")
    api.box = box
    return api

s, _ = up.step(None, TG, {A: DOWN, B: UP}, at(3, 15))
for m in (20, 25, 30, 35, 40):
    s, acts = up.step(s, TG, {A: DOWN, B: UP}, at(3, m))
    check(not acts, f"3:{m}（{m - 15}分）ではまだ ToDo を作らない")
s, acts = up.step(s, TG, {A: DOWN, B: UP}, at(3, 45))
check([a["do"] for a in acts] == ["todo-create"] and acts[0]["down_since"].startswith("2026-12-20T03:15"),
      "30分たったら ToDo を1件作る", str(acts))
pay = up.todo_payload(acts[0], 199, (7, 3))
check(pay["content"] == "【障害】アルファ窓口 が止まっています（12/20 03:15〜）", f"題は短く（{pay['content']}）")
check(pay["due_date"] == pay["next_work_date"] == "2026-12-20" and pay["user_id"] == 7 and pay["assignee_user_id"] == 3
      and pay["work_id"] == 199, "期日と作業日は止まった日・起票者と担当を入れる（日付の無い ToDo にしない）")
check("HTTP 502" in pay["description"] and "03:15" in pay["description"], "詳細は事実（対象・時刻・状況）")
api = fake_api()
done = up.post_actions(acts, s, 199, (7, 3), api)
tid = s["items"][A]["todo_id"]
check(tid == 901 and s["items"][A]["todo_at"] and len(api.box["todos"]) == 1, f"作れたら番号を覚える（#{tid}）")
for m in (50, 55):
    s, acts = up.step(s, TG, {A: DOWN, B: UP}, at(3, m))
    up.post_actions(acts, s, 199, (7, 3), api)
s, acts = up.step(s, TG, {A: DOWN, B: UP}, at(9, 0))
up.post_actions(acts, s, 199, (7, 3), api)
check(len(api.box["todos"]) == 1 and s["items"][A]["todo_id"] == 901,
      f"止まったままでも2件目を作らない（{len(api.box['todos'])}件）")
s, acts = up.step(s, TG, {A: UP, B: UP}, at(16, 12))
check([a["do"] for a in acts] == ["todo-recover"] and acts[0]["todo_id"] == 901 and acts[0]["minutes"] == 777,
      f"戻ったら復旧を書く（停止 {acts[0]['minutes'] if acts else '?'}分）")
up.post_actions(acts, s, 199, (7, 3), api)
t = api.box["todos"][0]
check(t["description"].endswith("復旧 12/20 16:12（停止 777分・12/20 03:15〜）") and "止まった時刻" in t["description"],
      "復旧の1行は元の詳細の後ろに足す（元の文を消さない）", t["description"][-60:])
check("completed_at" not in t, "ToDo を完了にしない（閉じるのは人）")
check(not s["items"] and up.board(s, at(16, 12))["down"] == [], "復旧後は赤が消え、状態も空に戻る")
n_before = len(calls)
up.post_actions(acts, s, 199, (7, 3), api)
check(t["description"].count("復旧 12/20 16:12") == 1, "同じ復旧を2度書かない（応答だけ落ちてやり直した場合）")

print("\n=== 失敗したのに「済んだ」ことにしない ===")
s, _ = up.step(None, TG, {A: DOWN, B: UP}, at(1, 0))
s, acts = up.step(s, TG, {A: DOWN, B: UP}, at(1, 40))
api = fake_api(fail={"create-todo"})
done = up.post_actions(acts, s, 199, (7, 3), api)
check(done[0].get("error") and not s["items"][A]["todo_at"], "起票に失敗したら印を付けない")
s, acts = up.step(s, TG, {A: DOWN, B: UP}, at(1, 45))
check([a["do"] for a in acts] == ["todo-create"], "次の回にもう一度作ろうとする")
api = fake_api()
up.post_actions(acts, s, 199, (7, 3), api)
s, acts = up.step(s, TG, {A: UP, B: UP}, at(2, 0))
bad = fake_api(todos=api.box["todos"], fail={"update-todo"})
done = up.post_actions(acts, s, 199, (7, 3), bad)
check(done[0].get("error") and len(s.get("pending_recover", [])) == 1,
      "復旧の追記に失敗したら、次の回へ持ち越す")
gone = fake_api(todos=[])
s_g = {"checked_at": up.iso(at(2, 5)), "total": 2, "items": {}}
done = up.post_actions(acts, s_g, 199, (7, 3), gone)
check(done[0].get("skipped") and not s_g.get("pending_recover"),
      "ToDo が消されていたら追いかけない（毎回やり直さない）")

print("\n=== 対象の一覧：取れなければ何も書かない／控えがあれば続ける ===")
DEFS = [{"id": 3, "name": "サイト", "columns": [{"id": 21, "name": "サイトのURL"}, {"id": 40, "name": "生存確認"},
                                                 {"id": 28, "name": "状態"}]},
        {"id": 1, "name": "サーバー（本番）", "columns": [{"id": 9, "name": "状態"}]}]
def row(pid, name, url, watch=None):
    cells = {"21": {"value": url}} if url else {}
    if watch: cells["40"] = {"value": watch}
    return {"project": {"id": pid, "project_name": name}, "cells": cells}
TABLE = [row(1, "アルファ窓口", "alpha.example.jp", "する"),
         row(2, "ベータ予約", "https://beta.example.jp/reserve", "する"),
         row(3, "ガンマ（見張らない）", "gamma.example.jp", "しない"),
         row(4, "デルタ（欄が空）", "delta.example.jp"),
         row(5, "URLなし", None, "する"),
         row(6, "アルファの別名", "alpha.example.jp", "する"),
         row(7, "内側を指す値", "192.168.0.10", "する"),
         row(8, "内側を指す値2", "http://localhost:8080/admin", "する"),
         row(9, "変な値", "exa mple.jp;rm -rf", "する")]
tg, sk = up.build_targets(DEFS, TABLE)
check([t["url"] for t in tg] == ["https://alpha.example.jp/", "https://beta.example.jp/reserve"],
      "「生存確認＝する」で URL のある行だけ・同じ URL は1回", str([t["url"] for t in tg]))
check([x["project_id"] for x in sk] == [7, 8, 9], f"内側を指す値・変な値は叩かずに「読めません」へ（{[x['project_id'] for x in sk]}）")
for v, want in (("192.168.0.10", None), ("10.0.0.1/x", None), ("localhost", None), ("intra", None),
                ("box.ts.net", None), ("nas.local", None), ("a.example.jp:8443/x", "https://a.example.jp:8443/x"),
                ("HTTP://A.Example.JP", "https://a.example.jp/"), ("", None), ("a.example.jp/../../etc", "https://a.example.jp/../../etc")):
    got = up.normalize_url(v)
    check(got == want, f"URL の整形: {v!r} → {got!r}")
tg_all, _ = up.build_targets(DEFS, TABLE, all_with_url=True)
check(len(tg_all) == 4, f"試し用（--all-with-url）は URL のある行すべて（{len(tg_all)}件）")
nodef = [{"id": 3, "name": "サイト", "columns": [{"id": 21, "name": "サイトのURL"}]}]
try:
    up.build_targets(nodef, TABLE); ng("「生存確認」の列が無いのに黙って全件を見張る")
except RuntimeError:
    ok("「生存確認」の列がまだ無いときは止まる（黙って全件を見張らない）")

D = os.path.join(T, "t1")
def boom(): raise RuntimeError("hana-tools に届きません")
try:
    up.load_targets(D, at(1, 0), fetch=boom); ng("一覧が取れず控えも無いのに続行した")
except RuntimeError:
    ok("一覧が取れず控えも無い → 例外（呼び出し側は何も書かずに終わる）")
check(not os.path.exists(os.path.join(D, "state.json")) and not os.path.exists(os.path.join(D, "targets.json")),
      "そのとき状態も控えも書かれていない（誤報も誤起票もしない）")
n = {"c": 0}
def good():
    n["c"] += 1; return DEFS, TABLE
tg1, note = up.load_targets(D, at(1, 0), fetch=good)
check(len(tg1) == 2 and note is None and n["c"] == 1, "取れたら控えを残す")
tg2, note = up.load_targets(D, at(1, 30), fetch=boom)
check(len(tg2) == 2 and note is None, "1時間以内は控えを使う（毎回 hana-tools を叩かない）")
tg3, note = up.load_targets(D, at(3, 0), fetch=boom)
check(len(tg3) == 2 and note and "控え" in note, f"取り直しに失敗しても控えで見張りを続ける（{note}）")
tg4, _ = up.load_targets(D, at(3, 0), fetch=good)
check(n["c"] == 2, "1時間たったら取り直す")
try:
    up.load_targets(D, at(3, 5), all_with_url=True, fetch=boom); ng("試し用の控えと本番の控えを取り違えた")
except RuntimeError:
    ok("試し用と本番の控えを取り違えない")

print("\n=== 叩き方：https が無いサイトを止まっていると言わない ===")
def once_factory(table):
    def once(url): return table[url]
    return once
r = up.probe("https://a.example.jp/", once_factory({"https://a.example.jp/": (True, True, "HTTP 200")}))
check(r == (True, "HTTP 200"), "https で応答があればそれで決まり")
r = up.probe("https://a.example.jp/", once_factory({"https://a.example.jp/": (False, False, "SSLCertVerificationError"),
                                                    "http://a.example.jp/": (True, True, "HTTP 200")}))
check(r[0] is True and "http" in r[1], f"https の証明書が無く http で動いているサイトは生きている（{r[1]}）")
r = up.probe("https://a.example.jp/", once_factory({"https://a.example.jp/": (True, False, "HTTP 502")}))
check(r == (False, "HTTP 502"), "https が 5xx を返したら止まっている（http を試して取り消さない）")
r = up.probe("https://a.example.jp/", once_factory({"https://a.example.jp/": (False, False, "TimeoutError"),
                                                    "http://a.example.jp/": (False, False, "TimeoutError")}))
check(r == (False, "TimeoutError"), "どちらも届かなければ止まっている")
r = up.probe("https://a.example.jp/", once_factory({"https://a.example.jp/": (False, False, "TimeoutError"),
                                                    "http://a.example.jp/": (True, False, "HTTP 503")}))
check(r[0] is False, "http が 5xx でも止まっている")
fake_dns = lambda ips: (lambda host, port: [(2, 1, 6, "", (ip, 0)) for ip in ips])
check(up.resolve_public("a.example.jp", fake_dns(["93.184.216.34"])) == (["93.184.216.34"], None), "外のアドレスを指す名前は叩く")
for ips in (["127.0.0.1"], ["10.1.2.3"], ["192.168.1.5"], ["100.123.104.87"], ["169.254.169.254"], ["::1"],
            ["93.184.216.34", "10.0.0.1"]):
    check(up.resolve_public("a.example.jp", fake_dns(ips))[0] is None,
          f"内側を指す名前は叩かない（{ips}）＝設定項目の値でこのサーバーの内側を探らせない")
def _nodns(host, port): raise OSError("引けない")
check(up.resolve_public("a.example.jp", _nodns) == (None, "名前を引けません"), "名前を引けないときは叩かない（引けないまま通信へ進まない）")
ran = []
def fake_run(rc, out):
    def run(cmd, **k):
        ran.append((cmd, k)); return type("R", (), {"returncode": rc, "stdout": out, "stderr": ""})()
    return run
r = up.probe_once("https://a.example.jp/", lambda h: (None, "内側のアドレスを指しています（叩きません）"), fake_run(0, "200"))
check(r[1] is False and "内側" in r[2] and not ran, "内側を指していたら通信しない（curl を起動しない）")
r = up.probe_once("https://a.example.jp/", lambda h: (None, "名前を引けません"), fake_run(0, "200"))
check(r == (False, False, "名前を引けません") and not ran, "名前を引けなければ通信しない")
r = up.probe_once("https://a.example.jp:8443/x", lambda h: (["93.184.216.34"], None), fake_run(0, "200"))
cmd, kw = ran[-1]
check(r == (True, True, "HTTP 200") and cmd[cmd.index("--resolve") + 1] == "a.example.jp:8443:93.184.216.34",
      "確かめたアドレスにだけつなぐ（つなぐ時に名前を引き直させない）", str(cmd))
check(cmd[cmd.index("--noproxy") + 1] == "*" and cmd[cmd.index("--max-redirs") + 1] == "0" and cmd[-2] == "--",
      "プロキシを通さない・転送を追わない・URL をオプションとして読ませない")
check(cmd[cmd.index("--max-time") + 1] == str(up.TIMEOUT) and kw.get("timeout") == up.TIMEOUT + 5,
      "1件にかける時間は全体で上限つき（少しずつ返す相手に見回りを止めさせない）")
up.probe_once("http://a.example.jp/", lambda h: (["2001:db8::1"], None), fake_run(0, "301"))
check(ran[-1][0][ran[-1][0].index("--resolve") + 1] == "a.example.jp:80:[2001:db8::1]", "IPv6 のアドレスも固定できる")
check(up.probe_once("https://a.example.jp/", lambda h: (["93.184.216.34"], None), fake_run(0, "502")) == (True, False, "HTTP 502"),
      "5xx は応答あり・止まっている")
check(up.probe_once("https://a.example.jp/", lambda h: (["93.184.216.34"], None), fake_run(60, "000")) == (False, False, "証明書エラー"),
      "証明書エラーは応答なし（http で確かめ直す対象）")
check(up.probe_once("https://a.example.jp/", lambda h: (["93.184.216.34"], None), fake_run(28, "000")) == (False, False, "時間切れ"),
      "時間切れは応答なし")
def _hang(cmd, **k): raise up.subprocess.TimeoutExpired(cmd, 1)
check(up.probe_once("https://a.example.jp/", lambda h: (["93.184.216.34"], None), _hang) == (False, False, "時間切れ"),
      "curl ごと固まっても、その1件の失敗で終わる")
check(up.network_ok(lambda u: (False, "x")) is False and up.network_ok(lambda u: (u.endswith("trace"), "x")) is True,
      "外へ出られるかは、基準の宛先のどれか1つに届けばよい")

print("\n=== 通しで1回（run）：外へ出られない回は状態を変えない／取得失敗は何も書かない ===")
import argparse, contextlib, io
def run(state_dir, now, results, net=True, post=False, fetch=good):
    o_probe, o_net, o_api = up.probe, up.network_ok, up.api_json
    up.probe = lambda url: results[url]
    up.network_ok = lambda probe_fn=None: net
    up.api_json = lambda name: fetch()[0 if name == "attr-definitions" else 1]
    buf = io.StringIO(); err = io.StringIO()
    try:
        with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(err):
            rc = up.cmd_run(argparse.Namespace(now=up.iso(now), state_dir=state_dir, all_with_url=False,
                                               post=post, work_id=199))
    finally:
        up.probe, up.network_ok, up.api_json = o_probe, o_net, o_api
    return rc, buf.getvalue() + err.getvalue()
R_OK = {"https://alpha.example.jp/": UP, "https://beta.example.jp/reserve": UP}
R_A = dict(R_OK, **{"https://alpha.example.jp/": DOWN})
R_ALL = {k: (False, "URLError") for k in R_OK}
D2 = os.path.join(T, "t2")
rc, out = run(D2, at(4, 0), R_OK, fetch=boom)
check(rc == 1 and not os.path.exists(os.path.join(D2, "state.json")), f"hana-tools の取得に失敗 → 何も書かず rc=1（rc={rc}）")
rc, out = run(D2, at(4, 0), R_OK)
check(rc == 0 and "正常 2件・停止 0件" in out, "全部正常の回")
rc, out = run(D2, at(4, 5), R_A)
st = json.load(open(os.path.join(D2, "state.json")))
check(rc == 0 and "停止 0件" in out and "1回だけ失敗" in out, "1回目の失敗は赤にしない（通しでも）", out)
rc, out = run(D2, at(4, 10), R_ALL, net=False)
st2 = json.load(open(os.path.join(D2, "state.json")))
check(rc == 3 and st2 == st, f"この VPS が外へ出られない回は状態を1文字も変えない（rc={rc}）")
rc, out = run(D2, at(4, 15), R_A)
check("🔴 アルファ窓口（12/20 04:05〜" in out, "次の回で2回目＝赤（外へ出られなかった回は数えない）", out)
import fcntl as _f
_lk = open(os.path.join(D2, ".run.lock"), "w"); _f.flock(_lk, _f.LOCK_EX)
_before = open(os.path.join(D2, "state.json")).read()
rc, out = run(D2, at(4, 20), R_OK)
check(rc == 4 and open(os.path.join(D2, "state.json")).read() == _before, f"前の回が動いている間は重ねて走らない（rc={rc}）")
_f.flock(_lk, _f.LOCK_UN); _lk.close()
rc, out = run(D2, at(4, 40), R_A)
check("ToDo を作ります（--post なし＝表示だけ）" in out and "【障害】アルファ窓口" in out,
      "--post なしでは ToDo の中身を表示するだけ")
st3 = json.load(open(os.path.join(D2, "state.json")))
check(not st3["items"]["https://alpha.example.jp/"]["todo_at"], "--post なしでは「作った」印を付けない")
src = open(os.path.join(proj, "bin/uptime-check.py"), encoding="utf-8").read()
check(not any(w in src for w in ("slack", "chatwork", "smtplib", "sendmail", "webhook")),
      "Slack・Chatwork・メールへ送るコードを持たない")
check(src.count('"create-todo"') == 1 and src.count('"update-todo"') == 1 and "completed_at" not in src,
      "hana-tools へ書くのは起票と詳細の追記だけ（完了にするコードを持たない）")

print("\n=== モニター用の出力 ===")
check(up.board(None, at(1, 0)) == {"ok": False, "error": "生存確認はまだ一度も動いていません"},
      "一度も動いていないのに「全サービス正常」と言わない")
b = up.board({"checked_at": up.iso(at(1, 0)), "total": 5, "items": {}}, at(1, 10))
check(b["ok"] and b["up"] == 5 and not b["stale"], "平常時は件数だけ（正常 5件）")
b = up.board({"checked_at": up.iso(at(1, 0)), "total": 5, "items": {}}, at(1, 30))
check(b["stale"] and b["stale_minutes"] == 30, "見回りが止まっていたら「止まっている」と分かる印を出す（古い結果で正常と言い続けない）")
b = up.board({"checked_at": up.iso(at(5, 0)), "total": 3, "items": {
    "k1": {"name": "後から", "fails": 2, "first_fail_at": up.iso(at(4, 0))},
    "k2": {"name": "先に", "fails": 9, "first_fail_at": up.iso(at(2, 0))},
    "k3": {"name": "まだ1回", "fails": 1, "first_fail_at": up.iso(at(4, 55))}}}, at(5, 0))
check([d["name"] for d in b["down"]] == ["先に", "後から"] and b["up"] == 1,
      "赤は古く止まった順・1回だけの失敗は出さない")

print("\n=== 画面と受け口（判定を持たない・人の書いた文字を HTML として入れない）===")
html = open(os.path.join(proj, "site/todo-board/index.html"), encoding="utf-8").read()
php = open(os.path.join(proj, "site/tools/todo-board/uptime.php"), encoding="utf-8").read()
check("innerHTML" not in html and "insertAdjacentHTML" not in html and "document.write" not in html,
      "画面はサービス名を textContent でしか入れない（名前に HTML が混ざっても実行されない）")
check("u.enabled === false" in html and "'enabled' => false" in php,
      "見回りがまだ始まっていないときは、画面に何も出さない（エラーも「正常」も出さない）")
check("curl" not in php and "http://" not in php and "https://" not in php and "uptime-check.py', 'board'" in php,
      "受け口は外のサイトを叩かない（記録を読むだけ＝画面を開いても通信が増えない）")
check("（見本）" in html and "demo=1" in html, "見本表示（?demo=1）は架空の名前で、見本と分かる")

print(f"\n合計: 合格 {P} ／ 不合格 {N}")
sys.exit(1 if N else 0)
PYEOF
