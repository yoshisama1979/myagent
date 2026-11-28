#!/usr/bin/env python3
"""常時表示のテキストダッシュボード用のデータを作る（第1弾＝期限切れ ToDo のあるプロジェクト）。

依頼＝便 M-20261128T092921-management-138d1e（社長ご依頼・2026-11-28）。
  事務所のモニターに常時映し、**社長自身が思い出すきっかけ**にする（AI からの通知だけに頼らない）。
  契機＝11/26〜28 に、期日が過ぎた ToDo・手番が変わった ToDo の見落としが続いた。

■ このファイルが持つもの＝**判定と並べ方の全部**
  画面（site/todo-board/）と受け口（site/tools/todo-board/data.php）は薄くして、
  「どれが期限切れか・何日過ぎたか・どの順に並べるか」はここだけに置く
  （画面の JavaScript に判定を書くとテストできず、日付の罠を二重に持つことになる）。

■ 期限切れの定義（`bin/todo-count-log.py` と同じ＝画面の件数と毎朝の記録が一致する）
  未完了で、`next_work_date`（作業日）か `due_date`（期限）のどちらかが今日（JST）より前。
  ⚠️ 日付は UTC で入っている。**JST に直してから日付を取る**（`[:10]` で切ると1日早くなる＝2度実害）。
  両方過ぎているときは**古い方**を基準にする（長く放っている方の日数を出す）。

■ ★取れなかったことを「0件」と言わない★
  API が落ちた・形が変わったときは `{"ok": false, ...}` を出して終了コード 1。
  モニターに「期限切れ 0件」と出るのがいちばん危ない（片づいたのか壊れたのか区別が付かない）。

■ 読むだけ。hana-tools へは書かない。ファイルも書かない（キャッシュは受け口の仕事）。

使い方:
  python3 bin/todo-board.py json                       # 画面用の JSON を標準出力へ
  オプション（テスト用）: --todos-json PATH  --today YYYY-MM-DD  --counts PATH

触ったら必ず流すこと：bash bin/test-todo-board.sh
"""

import argparse
import csv
import datetime as dt
import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COUNTS = os.path.join(ROOT, "data", "management", "todo-counts.csv")
JST = dt.timezone(dt.timedelta(hours=9))
TREND_DAYS = 30


def jst_date(s):
    """API の日時（UTC）を JST の日付にする。読めなければ None。"""
    if not s:
        return None
    try:
        d = dt.datetime.fromisoformat(str(s).replace("Z", "+00:00"))
    except ValueError:
        return None
    if d.tzinfo is None:                      # 時刻帯の無い値は UTC とみなす（API の保存形式）
        d = d.replace(tzinfo=dt.timezone.utc)
    return d.astimezone(JST).date()


def overdue_basis(todo, today):
    """(基準の種類, 基準日, 超過日数) を返す。期限切れでなければ None。

    ★両方過ぎていれば古い方★＝長く放っている方が画面に出る。
    """
    if todo.get("completed_at"):
        return None
    cands = []
    for key, label in (("next_work_date", "作業日"), ("due_date", "期限")):
        d = jst_date(todo.get(key))
        if d and d < today:
            cands.append((d, label))
    if not cands:
        return None
    d, label = min(cands)
    return label, d, (today - d).days


def build(todos, today):
    """プロジェクト → 案件 → ToDo の3段にまとめる。並びは超過日数の大きい順。"""
    projects = {}
    total = 0
    for t in todos:
        basis = overdue_basis(t, today)
        if basis is None:
            continue
        label, d, days = basis
        total += 1
        work = t.get("work") or {}
        proj = work.get("project") or {}
        # ★名前が取れない行を落とさない★＝「（プロジェクト不明）」の箱に入れて件数を合わせる
        pid = proj.get("id") if proj.get("id") is not None else "none"
        wid = t.get("work_id") if t.get("work_id") is not None else "none"
        # ★会社名を添える★＝プロジェクト名だけでは区別が付かない（実測 2026-11-28＝
        #   「コーポレートサイト」が別々の会社で2つ並んだ）。
        company = ((proj.get("client") or {}).get("company") or {}).get("company_name") or ""
        p = projects.setdefault(pid, {"id": pid, "name": proj.get("project_name") or "（プロジェクト不明）",
                                      "client": company, "works": {}})
        w = p["works"].setdefault(wid, {"id": wid, "name": work.get("name") or "（案件不明）", "todos": []})
        w["todos"].append({"id": t.get("id"), "content": t.get("content") or "（題なし）",
                           "kind": label, "date": d.isoformat(), "days": days})
    out = []
    for p in projects.values():
        works = []
        for w in p["works"].values():
            # 同じ日数なら ID の小さい順＝毎回同じ並びになる（更新のたびに行が入れ替わらない）
            w["todos"].sort(key=lambda x: (-x["days"], x["id"] or 0))
            works.append({"id": w["id"], "name": w["name"], "count": len(w["todos"]),
                          "max_days": w["todos"][0]["days"], "todos": w["todos"]})
        works.sort(key=lambda x: (-x["max_days"], str(x["id"])))
        out.append({"id": p["id"], "name": p["name"], "client": p["client"],
                    "count": sum(w["count"] for w in works),
                    "max_days": works[0]["max_days"], "works": works})
    out.sort(key=lambda x: (-x["max_days"], str(x["id"])))
    return out, total


def trend(counts_path, today, overdue_now):
    """毎朝の記録（todo-counts.csv）から前日比・7日前比と直近30日の系列を作る。

    ★記録が無い日を 0 で埋めない★＝無い日は「無い」（None）。比べる相手が無ければ差も None。
    """
    rows = {}
    try:
        with open(counts_path, encoding="utf-8") as fh:
            for r in csv.DictReader(fh):
                try:
                    rows[dt.date.fromisoformat(r["date"])] = int(r["overdue"])
                except (KeyError, ValueError, TypeError):
                    # 読めない行だけ落とす。★TypeError も捕まえる★＝列の足りない行は値が None で
                    #   入ってくる（int(None)）。ここで落ちると画面全体が「取得できません」になる。
                    continue
    except OSError:
        return {"available": False, "d1": None, "d7": None, "series": [],
                "note": "毎朝の記録（todo-counts.csv）が読めません"}

    def diff(days):
        prev = rows.get(today - dt.timedelta(days=days))
        return None if prev is None else overdue_now - prev

    series = [{"date": d.isoformat(), "overdue": rows[d]}
              for d in sorted(rows) if today - dt.timedelta(days=TREND_DAYS) < d <= today]
    return {"available": True, "d1": diff(1), "d7": diff(7), "series": series,
            "recorded_days": len(rows)}


def fetch_todos():
    r = subprocess.run(["bash", os.path.join(ROOT, "bin", "hana-api.sh"), "todos", "--status=all"],
                       capture_output=True, text=True, cwd=ROOT, timeout=90)
    return json.loads(r.stdout)


def extract(raw):
    """API の応答から ToDo の配列を取り出す。形がおかしければ ValueError。"""
    if isinstance(raw, dict):
        if raw.get("success") is False:
            raise ValueError("hana-tools が失敗を返しました: " + str(raw.get("message"))[:120])
        if "data" not in raw:
            raise ValueError("応答に data がありません（認証切れの可能性）")
        raw = raw["data"]
    if not isinstance(raw, list):
        raise ValueError("ToDo の一覧が配列ではありません")
    return raw


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["json"])
    ap.add_argument("--todos-json")
    ap.add_argument("--today")
    ap.add_argument("--counts", default=COUNTS)
    a = ap.parse_args()
    now = dt.datetime.now(JST)
    today = dt.date.fromisoformat(a.today) if a.today else now.date()
    try:
        if a.todos_json:
            with open(a.todos_json, encoding="utf-8") as fh:
                raw = json.load(fh)
        else:
            raw = fetch_todos()
        todos = extract(raw)
    except Exception as e:                    # noqa: BLE001  取れなかった理由を画面へ渡す
        print(json.dumps({"ok": False, "error": "ToDo を取得できませんでした: " + str(e)[:200],
                          "generated_at": now.isoformat(timespec="seconds")}, ensure_ascii=False))
        return 1
    projects, total = build(todos, today)
    print(json.dumps({
        "ok": True,
        "as_of": today.isoformat(),
        "generated_at": now.isoformat(timespec="seconds"),
        "totals": {"todos": total, "projects": len(projects),
                   "works": sum(len(p["works"]) for p in projects)},
        "trend": trend(a.counts, today, total),
        "projects": projects,
    }, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
