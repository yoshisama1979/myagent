"""共有ヘルパー：営業日（土日・日本の祝日を除く日）の判定。

なぜ共有にするか
  「翌営業日」は `bin/todo-post.py`（自動起票の期日・作業日）が使い、今後 `todo-brief.py`
  などでも要る。同じ判定を2箇所に持つと**片方だけ祝日を知っている**状態になり、
  期日と督促の基準がずれる（[[rules/refactoring.md]] §6「不整合の芽」）。
  `.env` を読む `_env.py` と同じ方針＝**新しく営業日を数えるときは必ずここを使う**。

祝日表の持ち方（2026-11-23 社長ご承認・便 cbaa7a／c9e9b5）
  `config/jp-holidays.txt`（`YYYY-MM-DD<TAB>名称`・`#` で始まる行は注記）。
  出典＝内閣府の公式 CSV https://www8.cao.go.jp/chosei/shukujitsu/syukujitsu.csv
  （Shift-JIS）。**春分・秋分は計算で出すと天文計算が要る**ので、公式の表を持つ。

  ⚠️ **この表は必ず古くなる**（内閣府は毎年2月ごろに翌年分を足す）。
     それまでの実装は「祝日表が無い＝持てば古くなる」として**祝日を見ていなかった**が、
     見ないと 11/23（勤労感謝の日）を営業日に数える。古くなること自体は避けられないので、
     **古くなったことが分かる**形にした＝`table_warning()` が
       ①表が無い／読めない ②今日が表の範囲より後 ③表の終わりまで 60 日未満
     を文で返す。呼び出し側はこれを**人の目に出す**（黙って「祝日でない」に倒さない）。

  更新手順＝上の URL を取り直し、2026 年以降の行を書式どおりに並べ直すだけ。

触ったら必ず流すこと：bash bin/test-bizday.sh
"""

import datetime
import os
from pathlib import Path

PROJ = Path(__file__).resolve().parent.parent
# ⚠️ パスは**このファイルの位置から絶対で**解決する（相対で開くと cron のように作業
#    ディレクトリが違う環境で黙って読めなくなる＝`_env.py` が同じ注意を書いている）。
# `MYAGENT_JP_HOLIDAYS` で差し替えられる。用途は**テスト**＝「表が古くなったときに
# 呼び出し側の出力へ警告が出る」ことを確かめるには、古い表を見せる必要がある。
# 本番で指す先を変える使い方は想定していない（表の在処を2つにしないこと）。
TABLE = Path(os.environ.get("MYAGENT_JP_HOLIDAYS") or (PROJ / "config" / "jp-holidays.txt"))

# 表の終わりまでこの日数を切ったら「そろそろ更新を」と言う（＝切れてから気づかないため）
WARN_DAYS = 60


_CACHE = {}          # (パス, 更新時刻) → {date: 名称}。行ごとに open しないため


def load_holidays(table=None):
    """{date: 名称} を返す。読めなければ**空**（例外にしない＝呼び出し側が警告を出す）。"""
    path = Path(table) if table is not None else TABLE
    out = {}
    if not path.is_file():
        return out
    # ★更新時刻まで鍵に入れる★＝表を直したのに古いまま答える形を作らない
    key = (str(path), path.stat().st_mtime_ns)
    if key in _CACHE:
        return _CACHE[key]
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split("\t") if "\t" in line else line.split(None, 1)
        try:
            d = datetime.date.fromisoformat(parts[0].strip())
        except ValueError:
            continue                      # 読めない行は落とす（表全体を無効にしない）
        out[d] = (parts[1].strip() if len(parts) > 1 else "")
    _CACHE[key] = out
    return out


def coverage_end(table=None):
    """表に入っている最後の日。表が空なら None。"""
    hs = load_holidays(table)
    return max(hs) if hs else None


def is_holiday(d, table=None):
    return d in load_holidays(table)


def is_business_day(d, table=None):
    """土日でも祝日でもない日。★表が読めないときは祝日を**見落とす**＝警告は別で出す。"""
    return d.weekday() < 5 and d not in load_holidays(table)


def next_business_day(ref, table=None):
    """`ref` の**翌日以降**で最初の営業日。`ref` 自身は返さない。

    ★「翌日」から数えるのは、起票した当日を作業日・期日にしないため
      （その日はもう手が埋まっている＝社長ご決定 2026-11-03 の線を引き継ぐ）。
    """
    d = ref + datetime.timedelta(days=1)
    # 表の切れ目を越えて無限に進まないよう上限を置く（連休は最長でも10日程度）
    for _ in range(31):
        # ★判定は is_business_day にだけ置く★＝ここに同じ条件を書くと、
        #   祝日を見落とす直し漏れが**ヘルパーのテストだけに映って起票側は緑**になる
        #   （2026-11-23 の変異テストで実際にそうなった）。
        if is_business_day(d, table):
            return d
        d += datetime.timedelta(days=1)
    return d


def table_warning(ref=None, table=None):
    """祝日表の状態を文で返す（問題が無ければ空文字）。★黙らせないための関門★"""
    ref = ref or datetime.date.today()
    path = Path(table) if table is not None else TABLE
    end = coverage_end(table)
    if end is None:
        return ("祝日表（" + str(path) + "）が読めません＝祝日を営業日に数えます。"
                "内閣府の CSV から作り直してください")
    if ref > end:
        return ("祝日表が " + str(end) + " で切れています（今日 " + str(ref)
                + "）＝これより後の祝日を営業日に数えます。内閣府の CSV から更新してください")
    left = (end - ref).days
    if left < WARN_DAYS:
        return ("祝日表の終わりまで " + str(left) + " 日です（" + str(end)
                + " まで）＝内閣府の CSV から更新してください")
    return ""
