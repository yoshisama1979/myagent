#!/usr/bin/env python3
"""サービスの生存確認（外から叩いて、止まっているものだけを事務所モニターへ出す）。

依頼＝便 M-20261208T161130-management-6ac2ac（2026-12-08 社長ご決定）。
  契機＝12/7 に自社のチャットサービスが約13時間止まり、社長が気づくまで誰も知らなかった。
  毎日届く「正常です」の通知は読まれなくなる＝**平常時は何も出さない。異常のときだけ出す。**

■ このファイルが持つもの＝**判定の全部**（画面は結果を映すだけ）
  1. 見張る対象＝hana-tools の設定項目（グループ「サイト」）。「サイトのURL」があり、
     「生存確認」の欄が「する」の行。足せば自動で監視に入る＝登録漏れを防ぐ。
  2. 叩く＝この VPS から HTTPS で1回ずつ。対象のサーバーとは別の場所なので一緒に落ちない。
  3. 状態は「変わり目」で持つ。**1回の失敗では赤にしない**（RED_AFTER 回続いて初めて赤）。
     止まった時刻は「最初に失敗した回」の時刻。戻ったら消す。
  4. 赤が TODO_AFTER_MIN 分続いたら ToDo を1件。**同じ障害で2件作らない。**
     戻ったら、その ToDo の詳細に「復旧 HH:MM（停止 N分）」を足す。閉じるのは人。

■ ★誤報を出さない★（どれも「何も書かない」に倒す）
  ・対象の一覧が取れず、控えも無い → 何も書かずに終了コード 1。
    （控えがあればそれで見張りを続ける＝hana-tools が落ちた日に見張りまで止めない）
  ・この VPS 自身が外へ出られない（基準の宛先がどれも届かない）→ その回は状態を変えない。
    全サービスが一斉に赤になり ToDo が何十件も立つのを防ぐ。

■ 書くもの
  data/management/uptime/state.json（git 管理外＝サービス名は取引先の情報）と targets.json（一覧の控え）。
  hana-tools へ書くのは `--post` を付けたときだけ。**付けなければ、作るはずの ToDo を表示するだけ**
  （本番の自動起票は社長のご確認のあと）。Slack・Chatwork・メールへは一切送らない。

使い方:
  python3 bin/uptime-check.py run             # 1回見回る（ToDo は作らず、作る内容を表示）
  python3 bin/uptime-check.py run --post      # 見回って、条件を満たせば ToDo を作る／復旧を書く
  python3 bin/uptime-check.py board           # モニター用の JSON（止まっているもの・正常の件数）
  python3 bin/uptime-check.py targets         # いま見張る対象の一覧
  オプション: --all-with-url（「生存確認」の欄がまだ無い間の試し用＝URL のある行すべて）
              --state-dir DIR  --now ISO時刻（テスト用）

触ったら必ず流すこと：bash bin/test-uptime-check.sh
"""

import argparse
import datetime as dt
import fcntl
import ipaddress
import json
import os
import re
import socket
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
API = os.path.join(ROOT, "bin", "hana-api.sh")
STATE_DIR = os.path.join(ROOT, "data", "management", "uptime")
JST = dt.timezone(dt.timedelta(hours=9))

RED_AFTER = 2            # 何回続けて失敗したら赤にするか（5分おきなら10分以内に赤）
TODO_AFTER_MIN = 30      # 赤になってからでなく「止まった時刻」から何分で ToDo にするか
TARGETS_TTL_MIN = 60     # 対象の一覧を取り直す間隔
STALE_MIN = 20           # 見回りがこれ以上止まっていたら、モニターに「見張りが止まっています」と出す
TIMEOUT = 15             # 1件あたりの待ち時間（秒）
WORKERS = 8
FALLBACK_WORK_ID = 199   # ToDo を付ける作業（todo-post.py の仮置きと同じ）。--work-id で変えられる
COL_URL, COL_WATCH, COL_STATE = "サイトのURL", "生存確認", "状態"
WATCH_ON = "する"
GROUP_SITE = "サイト"
# この VPS が外へ出られているかを確かめる宛先（どれか1つ届けばよい）
CONTROL_URLS = ("https://www.google.com/generate_204", "https://www.cloudflare.com/cdn-cgi/trace")
UA = "Mozilla/5.0 (compatible; uptime-check/1.0)"
SAFE_HOST = re.compile(r"^[a-z0-9]([a-z0-9.-]*[a-z0-9])?(:\d{1,5})?$")


def now_jst(s=None):
    if s:
        d = dt.datetime.fromisoformat(s)
        return d if d.tzinfo else d.replace(tzinfo=JST)
    return dt.datetime.now(JST)


def iso(d):
    return d.isoformat(timespec="seconds")


def minutes(a, b):
    return int((b - a).total_seconds() // 60)


def atomic_write(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".tmp-")
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(obj, fh, ensure_ascii=False, indent=1)
        fh.flush()
        os.fsync(fh.fileno())
    os.replace(tmp, path)


def read_json(path):
    """無ければ None。壊れていたら例外（勝手に作り直さない＝止まっている記録を黙って消さない）。"""
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


# ── 対象の一覧 ─────────────────────────────────────────────────────────────

def normalize_url(v):
    """設定項目の値（`example.com` や `https://example.com/path`）を叩ける URL にする。
    叩く先は https の公開ホストだけ。IP 直書き・社内の名前・変な文字は対象にしない
    （設定項目に書かれた値で、このサーバーから内側を叩かせない）。"""
    v = (v or "").strip()
    if not v:
        return None
    m = re.match(r"^(https?)://(.+)$", v, re.I)
    rest = m.group(2) if m else v
    host, _, path = rest.partition("/")
    host = host.lower()
    if not SAFE_HOST.match(host) or "." not in host:
        return None
    name = host.split(":")[0]
    if re.match(r"^[\d.]+$", name) or name == "localhost" or name.endswith((".local", ".internal", ".ts.net")):
        return None
    return "https://" + host + "/" + path


def api_json(*args):
    r = subprocess.run(["bash", API, *args], capture_output=True, text=True, timeout=120)
    if r.returncode != 0:
        raise RuntimeError(f"hana-api {args[0]} が失敗（rc={r.returncode}）")
    j = json.loads(r.stdout)
    if not j.get("success") or not isinstance(j.get("data"), list):
        raise RuntimeError(f"hana-api {args[0]} の応答が想定と違います")
    return j["data"]


def build_targets(definitions, table, all_with_url=False):
    """設定項目の定義と表 → 見張る対象の一覧。列は名前で探す（ID は環境で変わる）。"""
    group = next((g for g in definitions if g.get("name") == GROUP_SITE), None)
    if not group:
        raise RuntimeError(f"設定項目にグループ「{GROUP_SITE}」がありません")
    cols = {c.get("name"): str(c.get("id")) for c in group.get("columns") or []}
    if COL_URL not in cols:
        raise RuntimeError(f"グループ「{GROUP_SITE}」に列「{COL_URL}」がありません")
    watch_col = cols.get(COL_WATCH)
    if not watch_col and not all_with_url:
        raise RuntimeError(f"列「{COL_WATCH}」がまだありません（試すなら --all-with-url）")

    def cell(row, col):
        c = (row.get("cells") or {}).get(col) if col else None
        return (c.get("value") if isinstance(c, dict) else c) or None

    out, skipped, seen = [], [], set()
    for row in table:
        raw = cell(row, cols[COL_URL])
        if not raw:
            continue
        if not all_with_url and cell(row, watch_col) != WATCH_ON:
            continue
        url = normalize_url(str(raw))
        pid = (row.get("project") or {}).get("id")
        name = (row.get("project") or {}).get("project_name") or str(raw)
        if not url:
            skipped.append({"project_id": pid, "name": name, "reason": "URL の形が読めません"})
            continue
        if url in seen:
            continue
        seen.add(url)
        out.append({"key": url, "url": url, "project_id": pid, "name": name})
    return out, skipped


def load_targets(state_dir, now, all_with_url=False, fetch=None):
    """(対象, 取れなかった理由 or None)。取り直しに失敗しても控えがあれば控えで続ける。"""
    path = os.path.join(state_dir, "targets.json")
    cache = read_json(path)
    fresh = (cache and cache.get("all_with_url") == all_with_url and
             minutes(now_jst(cache["fetched_at"]), now) < TARGETS_TTL_MIN)
    if fresh:
        return cache["targets"], None
    try:
        defs, table = (fetch or (lambda: (api_json("attr-definitions"), api_json("attr-table"))))()
        targets, skipped = build_targets(defs, table, all_with_url)
        atomic_write(path, {"fetched_at": iso(now), "all_with_url": all_with_url,
                            "targets": targets, "skipped": skipped})
        return targets, None
    except Exception as e:                           # noqa: BLE001  理由は呼び出し側が出す
        if cache and cache.get("all_with_url") == all_with_url:
            return cache["targets"], f"一覧を取り直せませんでした（控えで続けます）: {str(e)[:120]}"
        raise


# ── 叩く ───────────────────────────────────────────────────────────────────

def resolve_public(host, resolve=socket.getaddrinfo):
    """(叩いてよいアドレスの一覧, 叩かない理由)。名前を1回だけ引き、**全部が外のアドレス**のときだけ返す。
    内側（このサーバー自身・社内・Tailscale）を1つでも指していたら叩かない。引けなければ叩かない。
    設定項目に書かれた名前で内側を探らせないため。"""
    try:
        addrs = sorted({ai[4][0].split("%")[0] for ai in resolve(host, None)}, key=lambda a: (":" in a, a))
    except Exception:                                # noqa: BLE001
        return None, "名前を引けません"
    if not addrs:
        return None, "名前を引けません"
    if not all(ipaddress.ip_address(a).is_global for a in addrs):
        return None, "内側のアドレスを指しています（叩きません）"
    return addrs, None


CURL_RC = {6: "名前を引けません", 7: "つながりません", 28: "時間切れ", 35: "TLS エラー", 51: "証明書エラー",
           52: "応答が空", 56: "通信が切れました", 60: "証明書エラー"}


def probe_once(url, resolve_fn=None, run=subprocess.run):
    """(応答があったか, 生きているか, 短い理由)。生きている＝HTTP の応答が返り、5xx でないこと。
    ログイン画面（401/403）や転送（3xx）は「応答している」ので生きている扱い。転送は追わない。

    ★確かめたアドレスにだけつなぐ★（2026-12-12 セキュリティ指摘）：名前を引いて確かめたあと、つなぐ時に
      もう一度引かせると、その間に内側のアドレスへ差し替えられる。curl の --resolve で、確かめた
      アドレスに固定する（Host・SNI・証明書の照合は元の名前のまま）。プロキシも通さない。
    ★1件にかける時間の上限は全体で TIMEOUT 秒★＝少しずつ返し続ける相手に見回り全体を止めさせない。"""
    m = re.match(r"^(https?)://([^/:]+)(?::(\d+))?(/.*)?$", url)
    if not m:
        return True, False, "URL の形が読めません"
    scheme, host, port = m.group(1), m.group(2), m.group(3) or ("443" if m.group(1) == "https" else "80")
    addrs, why = (resolve_fn or resolve_public)(host)
    if not addrs:
        # どちらも通信せずに失敗として返す。内側を指すときは「答えは出た」扱い＝http で叩き直さない
        return (why.startswith("内側")), False, why
    ip = addrs[0]
    pin = f"{host}:{port}:[{ip}]" if ":" in ip else f"{host}:{port}:{ip}"
    try:
        r = run(["curl", "-sS", "-o", "/dev/null", "-w", "%{http_code}", "--max-time", str(TIMEOUT),
                 "--connect-timeout", "10", "--noproxy", "*", "--proto", "=http,https", "--max-redirs", "0",
                 "--resolve", pin, "-A", UA, "--", url],
                capture_output=True, text=True, timeout=TIMEOUT + 5)
    except subprocess.TimeoutExpired:
        return False, False, "時間切れ"
    code = int(r.stdout) if r.stdout.strip().isdigit() else 0
    if code >= 100 and r.returncode in (0, 28, 18, 23, 63):
        # ヘッダまで返っていれば応答はあった（本文の途中で時間切れ・打ち切りでも生死は決まる）
        return True, code < 500, f"HTTP {code}"
    return False, False, CURL_RC.get(r.returncode, f"curl rc={r.returncode}")


def probe(url, once=probe_once):
    """(生きているか, 短い理由)。https で応答が無い（証明書が合わない・つながらない）ときだけ http でも叩く。
    実データ（2026-12-12・42件）で、保守契約のあるサイトのうち6件は https の証明書が無く http で動いていた
    ＝https だけで判定すると、動いているサイトを止まっていると誤報する。
    https が 5xx を返したときは http を試さない（応答はしている＝中身が壊れている）。"""
    answered, up, reason = once(url)
    if answered or not url.startswith("https://"):
        return up, reason
    answered2, up2, reason2 = once("http://" + url[len("https://"):])
    if answered2 and up2:
        return True, f"{reason2}（http。https は {reason}）"
    return False, reason


def network_ok(probe_fn=probe):
    return any(probe_fn(u)[0] for u in CONTROL_URLS)


# ── 判定（ここだけが状態を変える）──────────────────────────────────────────

def step(state, targets, results, now):
    """1回の見回りの結果で状態を進め、(新しい状態, やること) を返す。純粋な関数。

    state["items"][key] = {name, project_id, fails, first_fail_at, last_reason, todo_id, todo_at}
    やること = [{"do": "todo-create"|"todo-recover", ...}]  ← 実行は呼び出し側（--post のときだけ）
    """
    old = (state or {}).get("items") or {}
    items, actions = {}, []
    for t in targets:
        key = t["key"]
        prev = old.get(key) or {}
        up, reason = results[key]
        if up:
            if prev.get("todo_id"):
                actions.append({"do": "todo-recover", "key": key, "name": t["name"],
                                "todo_id": prev["todo_id"], "down_since": prev["first_fail_at"],
                                "recovered_at": iso(now),
                                "minutes": minutes(now_jst(prev["first_fail_at"]), now)})
            continue                                  # 正常は何も持たない（戻ったら消える）
        it = {"name": t["name"], "project_id": t.get("project_id"), "url": t["url"],
              "fails": int(prev.get("fails") or 0) + 1,
              "first_fail_at": prev.get("first_fail_at") or iso(now),
              "last_reason": reason,
              "todo_id": prev.get("todo_id"), "todo_at": prev.get("todo_at")}
        if (it["fails"] >= RED_AFTER and not it["todo_at"] and
                minutes(now_jst(it["first_fail_at"]), now) >= TODO_AFTER_MIN):
            actions.append({"do": "todo-create", "key": key, "name": it["name"],
                            "down_since": it["first_fail_at"], "reason": reason, "url": it["url"]})
        items[key] = it
    return {"checked_at": iso(now), "total": len(targets), "items": items}, actions


def hm(s):
    return now_jst(s).strftime("%-m/%-d %H:%M")


def todo_payload(a, work_id, user_ids):
    """作る ToDo の中身。題は短く・詳細は事実だけ（論評を書かない）。"""
    agent, assignee = user_ids
    day = now_jst(a["down_since"]).strftime("%Y-%m-%d")
    p = {"work_id": work_id,
         "content": f"【障害】{a['name']} が止まっています（{hm(a['down_since'])}〜）",
         "description": "\n".join([
             "生存確認（外から5分おきに叩く見張り）が検知しました。",
             f"・対象: {a['url']}",
             f"・止まった時刻: {hm(a['down_since'])}（最初に応答が無かった回）",
             f"・状況: {a['reason']}",
             f"・{TODO_AFTER_MIN}分たっても戻らないため起票しました。",
             "戻ったら、この欄に復旧時刻が自動で足されます。完了にするのは人です。"]),
         "due_date": day, "next_work_date": day}
    if agent:
        p["user_id"] = agent
    if assignee:
        p["assignee_user_id"] = assignee
    return p


def recover_line(a):
    return f"復旧 {hm(a['recovered_at'])}（停止 {a['minutes']}分・{hm(a['down_since'])}〜）"


def board(state, now, note=None):
    """モニター用。赤＝RED_AFTER 回以上続けて失敗しているものだけ。IP や理由の細部は出さない。"""
    if not state:
        return {"ok": False, "error": "生存確認はまだ一度も動いていません"}
    age = minutes(now_jst(state["checked_at"]), now)
    down = [{"name": it["name"], "since": it["first_fail_at"], "since_label": hm(it["first_fail_at"]),
             "minutes": minutes(now_jst(it["first_fail_at"]), now)}
            for it in state["items"].values() if it["fails"] >= RED_AFTER]
    down.sort(key=lambda d: d["since"])
    out = {"ok": True, "checked_at": state["checked_at"], "total": state["total"],
           "up": state["total"] - len(down), "down": down, "stale": age >= STALE_MIN,
           "stale_minutes": age if age >= STALE_MIN else 0}
    if note:
        out["note"] = note
    return out


# ── 実行 ───────────────────────────────────────────────────────────────────

def post_actions(actions, state, work_id, user_ids, api=None):
    """ToDo を作る／復旧を足す。**作れたものだけ state に印を付ける**（失敗したら次の回にやり直す）。"""
    api = api or (lambda *a: json.loads(subprocess.run(
        ["bash", API, *a], capture_output=True, text=True, timeout=180).stdout))
    done = []
    for a in actions:
        try:
            if a["do"] == "todo-create":
                res = api("create-todo", json.dumps(todo_payload(a, work_id, user_ids), ensure_ascii=False))
                tid = (res.get("data") or {}).get("id") if res.get("success") else None
                if not tid:
                    raise RuntimeError("起票の応答に id がありません")
                state["items"][a["key"]].update(todo_id=tid, todo_at=state["checked_at"])
                done.append({**a, "todo_id": tid})
            else:
                # ToDo を1件だけ読む口は無い＝付けた作業の一覧から番号で探す（完了済みも含めて）
                cur = api("todos", f"--work_id={work_id}", "--status=all")
                if not cur.get("success") or not isinstance(cur.get("data"), list):
                    raise RuntimeError("ToDo の一覧を読めません")
                hit = next((t for t in cur["data"] if t.get("id") == a["todo_id"]), None)
                if hit is None:
                    # 人が消した・別の作業へ移した＝追いかけない（毎回やり直して騒がない）
                    done.append({**a, "skipped": "ToDo が見つかりません（消されたか、別の作業へ移されています）"})
                    continue
                desc = hit.get("description") or ""
                if recover_line(a) in desc:
                    done.append(a)                    # 前の回に書けていた（応答だけ落ちた）＝二重に書かない
                    continue
                res = api("update-todo", str(a["todo_id"]), json.dumps(
                    {"description": (desc + "\n" if desc else "") + recover_line(a)}, ensure_ascii=False))
                if not res.get("success"):
                    raise RuntimeError("復旧の追記に失敗")
                done.append(a)
        except Exception as e:                       # noqa: BLE001
            done.append({**a, "error": str(e)[:120]})
            if a["do"] == "todo-recover":
                # 追記できなかった復旧は、次の回にもう一度試せるよう記録を残す
                state.setdefault("pending_recover", []).append(a)
    return done


def cmd_run(a):
    now = now_jst(a.now)
    state_path = os.path.join(a.state_dir, "state.json")
    try:
        targets, note = load_targets(a.state_dir, now, a.all_with_url)
    except Exception as e:                           # noqa: BLE001
        print(f"❌ 対象の一覧を取得できず、控えもありません＝何も書きません: {str(e)[:160]}", file=sys.stderr)
        return 1
    # 前の回がまだ動いていたら、この回は何もしない（重なって状態を書き合わない）
    os.makedirs(a.state_dir, exist_ok=True)
    lock = open(os.path.join(a.state_dir, ".run.lock"), "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        print("ℹ️ 前の回の見回りがまだ動いています＝この回は何もしません")
        return 4
    state = read_json(state_path)
    with ThreadPoolExecutor(max_workers=WORKERS) as ex:
        res = dict(zip([t["key"] for t in targets], ex.map(lambda t: probe(t["url"]), targets)))
    failed = [k for k, (up, _) in res.items() if not up]
    if failed and not network_ok():
        print(f"⚠️ この VPS から外へ出られません＝今回は状態を変えません（{len(failed)}/{len(targets)} 件に届かず）")
        return 3
    new, actions = step(state, targets, res, now)
    # 前の回に書けなかった復旧の追記を持ち越す
    actions = list((state or {}).get("pending_recover") or []) + actions
    done = []
    if a.post:
        done = post_actions(actions, new, a.work_id, user_ids())
    atomic_write(state_path, new)
    b = board(new, now, note)
    print(f"生存確認 {now.strftime('%m/%d %H:%M')}: 対象 {b['total']}件・正常 {b['up']}件・停止 {len(b['down'])}件"
          + (f"・1回だけ失敗（まだ赤にしない）{len(failed) - len(b['down'])}件" if len(failed) > len(b["down"]) else ""))
    if note:
        print("  ⚠️ " + note)
    for d in b["down"]:
        print(f"  🔴 {d['name']}（{d['since_label']}〜・{d['minutes']}分）")
    for x in (done if a.post else actions):
        if x["do"] == "todo-create":
            head = "ToDo を作りました" if a.post and not x.get("error") else "ToDo を作ります（--post なし＝表示だけ）"
            print(f"  📝 {head}: " + json.dumps(todo_payload(x, a.work_id, (None, None)), ensure_ascii=False))
        else:
            head = "復旧を書きました" if a.post and not x.get("error") else "復旧を書きます（--post なし＝表示だけ）"
            print(f"  ✅ {head}: ToDo #{x['todo_id']} ← {recover_line(x)}")
        if x.get("error"):
            print(f"     ⚠️ 失敗＝次の回にやり直します: {x['error']}")
        if x.get("skipped"):
            print(f"     ℹ️ {x['skipped']}")
    return 0


def user_ids():
    """(起票者, 担当)＝(エージェント, 社長)。config に数値が無ければ None（API の既定に任せる）。"""
    try:
        with open(os.path.join(ROOT, "config", "comms-members.json"), encoding="utf-8") as fh:
            ids = (json.load(fh) or {}).get("hana_user_ids") or {}
        return ids.get("agent"), ids.get("president")
    except Exception:                                # noqa: BLE001
        return None, None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["run", "board", "targets"])
    ap.add_argument("--post", action="store_true")
    ap.add_argument("--all-with-url", action="store_true")
    ap.add_argument("--state-dir", default=STATE_DIR)
    ap.add_argument("--work-id", type=int, default=FALLBACK_WORK_ID)
    ap.add_argument("--now")
    a = ap.parse_args()
    if a.cmd == "run":
        return cmd_run(a)
    now = now_jst(a.now)
    if a.cmd == "board":
        try:
            print(json.dumps(board(read_json(os.path.join(a.state_dir, "state.json")), now), ensure_ascii=False))
        except Exception as e:                       # noqa: BLE001
            print(json.dumps({"ok": False, "error": "生存確認の記録を読めません: " + str(e)[:120]}, ensure_ascii=False))
            return 1
        return 0
    try:
        targets, note = load_targets(a.state_dir, now, a.all_with_url)
    except Exception as e:                           # noqa: BLE001
        print(f"❌ {str(e)[:200]}", file=sys.stderr)
        return 1
    for t in targets:
        print(f"{t['project_id']}\t{t['url']}\t{t['name']}")
    print(f"計 {len(targets)}件" + (f"（{note}）" if note else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
