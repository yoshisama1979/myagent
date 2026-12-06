#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""毎朝の脆弱性チェック ― 台帳にあるソフトだけを公表情報と突き合わせ、該当候補を報告する。

依頼＝便 M-20261119T173506-management-ef1ebb（社長ご指示 2026-11-19）②
      ＋ M-20261120T130011-management-046b29 ②（判定は hana-tools でなくこちらで持つ）
配信のご指示＝2026-11-20 社長「Slack 併送は critical だけ。Slack だけでは確認しないことも
      あるので、マネジメントに気づかせてもらえる仕組みも」

■ 何をするか
   ①公表情報を取ってくる（fetch・キャッシュに置く）
   ②台帳（既定＝hana-tools の設定項目を bin/vuln-attrs.py が読む。`--ledger` を付けたときは
     従来の Markdown 台帳を bin/vuln-ledger.py が読む）にあるソフトの名前が当たるものだけ拾う
   ③深刻度を CVE から引き、**critical / high だけ**を報告する
   ④「どのお客様の・どのサーバーが・何をすればよいか」まで書く
   ⑤該当が無い日は**何も出さない**（黙る）

■ 何をしないか（便の「やらないこと」）
   サーバーへの SSH・設定変更・認証情報の扱いはしない。**読むだけ**。
   版の範囲で確定できないものは「要確認」に置く＝**「該当なし」に倒さない**（仕様書 §6-2）。
   ディストリ・事業者が独自に振ったパッチ版は、上流の版だけで可否を決めない。

■ 気づかせ方（社長ご指示 2026-11-20）
   1. マネジメント窓口の受信箱へ送る（`--mailbox`）。**直るまで `--repeat-days` ごとに送り直す**
      ＝未読のまま沈まない（check-ssl.sh と同じ間引きの規律）。
   2. critical だけ Slack へも送る（`--slack`）。
   3. critical は hana-tools の ToDo にも起こす（`--todo`・**既定では動かさない**）
      ＝Slack も受信箱も開かれない日があるため、**社長とマネジメントが毎日見る場所**に残す。
   4. `open` で未対応の一覧が1コマンドで出る（**残っていれば終了コード1**）。

使い方:
  python3 bin/vuln-check.py fetch                 # 公表情報を取る（20時間以内のキャッシュは再取得しない）
  python3 bin/vuln-check.py check                 # 突き合わせて人が読む形で出す（配らない）
  python3 bin/vuln-check.py check --mailbox --slack --todo [--dry-run]
  python3 bin/vuln-check.py open                  # 未対応の警報（あれば終了コード1）
環境変数:
  VULN_TODO_WORK_ID  … --todo で起票する案件 ID（未設定なら起票しない）
  VULN_LOG           … cron のログ（置くと 256KB を超えた分を切り詰める）
  VULN_STALE_HOURS   … 取得が何時間止まったら「見張りが目を閉じた」と言うか（既定 48）
  python3 bin/vuln-check.py resolve <警報ID>       # 対応済みにする（鳴り止める）
"""

import argparse
import datetime
import html
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(ROOT, "data", "vuln-check", "cache")
STATE = os.path.join(ROOT, "data", "vuln-check", "state.json")
LEDGER_TOOL = os.path.join(ROOT, "bin", "vuln-ledger.py")
# ★既定の読み先は hana-tools の設定項目★（2026-11-24 社長ご承認・便 147eaa／11-28 切り替え）
#   11/24 に正が hana-tools へ移った。servers.md を読み続けると hana-tools だけ直した値と
#   食い違う。`--ledger <path>` を付けたときだけ従来の Markdown 台帳を読む（テストと、
#   切り替え前との見比べ用）。VULN_LEDGER_SOURCE=md で既定を戻せる（切り戻しの口）。
ATTRS_TOOL = os.path.join(ROOT, "bin", "vuln-attrs.py")
MAILBOX = os.path.join(ROOT, "bin", "mailbox.sh")
SLACK = os.path.join(ROOT, "bin", "slack.sh")
HANA = os.path.join(ROOT, "bin", "hana-api.sh")

# ★HTTP ヘッダは ASCII だけ★＝日本語を入れると latin-1 に変換できず、
#   「取得に失敗」が6件並ぶ（2026-11-20 実際にそうなった）。
UA = "hanasaka-vuln-check/1.0 (internal read-only inventory matching)"

# 見張りの取得が止まっていることを言うまでの猶予（時間）。既定48時間＝2日。
STALE_HOURS = float(os.environ.get("VULN_STALE_HOURS", "48"))
# 告知を持つ取得元（最新版の参照だけの wordpress・php は、古くても見張りは止まらない）
ADVISORY_SOURCES = ("jvn", "usn", "jpcert", "nginx")


def trim_log():
    """★cron のログを放置しない★（automation.md）。check-ssl.sh と同じ作法で、
    **inode を差し替えず中身だけ切り詰める**＝cron が `>>` で開いている fd は
    生きているので、mv で置き換えるとこの実行ぶんの出力が迷子の inode へ消える。"""
    path = os.environ.get("VULN_LOG", "")
    cap = int(os.environ.get("VULN_LOG_MAX_BYTES", str(256 * 1024)))
    if not path or not os.path.isfile(path):
        return
    try:
        if os.path.getsize(path) <= cap:
            return
        with open(path, "rb") as f:
            f.seek(-cap // 2, os.SEEK_END)
            keep = f.read()
        with open(path, "wb") as f:          # truncate＝inode は同じまま
            f.write(keep)
    except OSError:
        pass

SOURCES = {
    "jvn":       "https://jvndb.jvn.jp/ja/rss/jvndb_new.rdf",
    "usn":       "https://ubuntu.com/security/notices/rss.xml",
    "jpcert":    "https://www.jpcert.or.jp/rss/jpcert.rdf",
    "nginx":     "https://nginx.org/en/security_advisories.html",
    "wordpress": "https://api.wordpress.org/core/version-check/1.7/",
    "php":       "https://www.php.net/releases/feed.php",
}

# 台帳の製品名 → 公表情報の中での名乗り。
# ★本文（description）では照合しないこと★＝2026-11-20 の初回実行で、
#   「OpenEMR の portal_custom_report.php の脆弱性」が**PHP 本体の件**として
#   台帳の60サイトに配られた。46件すべて誤検知だった。本文には他製品のファイル名・
#   コード片が入るので、**構造化された製品名（JVN の CPE・USN のパッケージ名）**を
#   第一に見て、無いときだけ**題名**を厳しい形で見る。
#
# names … 製品名の完全一致（小文字・空白を詰めて比べる）
# title … 題名で見るときの形。`.php` `_php` `-php` のようなファイル名・識別子に当たらないよう、
#          直前に記号が来る場合も弾く（ここが 2026-11-20 の誤検知の正体）。
WATCH = {
    "PHP": {
        "names": {"php"},
        "title": re.compile(r"(?i)(?<![0-9A-Za-z._/\\-])php(?![0-9A-Za-z])"),
        # ★語での除外は置かない★＝`phpMyAdmin` `foo.php` は上の title の前後の条件で
        #   既に落ちる。ここに製品名（openemr 等）を足すと、**本物の PHP の告知が
        #   その製品に触れているだけで消える**（偽陰性）。守りは1枚で足りる。
        "exclude": None,
    },
    "WordPress": {
        "names": {"wordpress"},
        "title": re.compile(r"(?i)wordpress"),
        # プラグイン・テーマの件は本体の件ではない（台帳は本体の版だけを持つ）
        "exclude": re.compile(r"(?i)プラグイン|plug-?in|テーマ|theme"),
    },
    "nginx": {
        "names": {"nginx"},
        "title": re.compile(r"(?i)(?<![0-9A-Za-z._/\\-])nginx(?![0-9A-Za-z])"),
        "exclude": None,
    },
    "Apache": {
        # ★Struts・Tomcat・Log4j は**別の製品**＝「Apache」で拾わない
        "names": {"apachehttpserver", "apachehttpd", "apache2", "httpd"},
        "title": re.compile(r"(?i)apache\s*http\s*server|apache\s*httpd|(?<![0-9A-Za-z])apache2(?![0-9A-Za-z])"),
        # ★別製品の語で除外しない★＝製品名を**完全一致**で見るので Struts・Tomcat は
        #   そもそも当たらない。ここで語を弾くと「HTTP Server と Tomcat の両方に
        #   影響する告知」が消える（偽陰性）＝消すほうが高くつく。
        "exclude": None,
    },
    "phpMyAdmin": {
        "names": {"phpmyadmin"},
        "title": re.compile(r"(?i)phpmyadmin"),
        "exclude": None,
    },
    # ★Ubuntu・CentOS は警報の相手にしない★
    #   Ubuntu＝USN は毎日何件も出る。OS の行で当てると「Ubuntu 24.04 の全台」が毎朝鳴る。
    #     USN は**パッケージ名**（php8.3・nginx 等）で当て、OS の版は「どの修正版を見るか」
    #     を決める手がかりとして使う。
    #   CentOS 7＝供給元の告知が無い（サポート終了）。移行は台帳の「次の作業」に載っている
    #     ＝毎朝急かす相手ではない。
}


def norm_name(s):
    return re.sub(r"[\s_\-]+", "", (s or "").strip().lower())


SEV_ORDER = {"critical": 3, "high": 2, "medium": 1, "low": 0}
CVE_RE = re.compile(r"CVE-\d{4}-\d{4,7}")


# ----------------------------------------------------------------- 取得（読み取りのみ）
def fetch_one(url, dest, timeout=30):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        data = r.read()
    tmp = dest + ".part"
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, dest)      # 途中で切れたファイルを本番の名前に残さない
    return len(data)


def cmd_fetch(a):
    trim_log()
    os.makedirs(CACHE, exist_ok=True)
    names = [a.source] if a.source else list(SOURCES)
    rc = 0
    for name in names:
        if name not in SOURCES:
            print("知らない取得元です: " + name + "（使えるのは "
                  + " / ".join(SOURCES) + "）", file=sys.stderr)
            return 2
        dest = os.path.join(CACHE, name + ".dat")
        if os.path.exists(dest) and not a.force:
            age_h = (time.time() - os.path.getmtime(dest)) / 3600.0
            if age_h < a.max_age_hours:
                print("  そのまま使う %-10s （%.1f 時間前）" % (name, age_h))
                continue
        try:
            n = fetch_one(SOURCES[name], dest)
            print("  取得 %-10s %7d バイト" % (name, n))
        except (urllib.error.URLError, OSError, ValueError) as e:
            # ★1つ落ちても他を取る★＝全部やめると「その日は黙る」のと区別できない
            print("  ⚠️ 取得に失敗 %-10s %s" % (name, e), file=sys.stderr)
            rc = 1
    return rc


def read_cache(name):
    p = os.path.join(CACHE, name + ".dat")
    if not os.path.isfile(p):
        return None
    with open(p, encoding="utf-8", errors="replace") as f:
        return f.read()


# ----------------------------------------------------------------- 公表情報の読み取り
def tag_text(xml, tag):
    m = re.search(r"<" + tag + r"[^>]*>(.*?)</" + tag + r">", xml, re.S)
    return html.unescape(re.sub(r"<[^>]+>", "", m.group(1))).strip() if m else ""


def parse_jvn(text):
    out = []
    for m in re.finditer(r"<item\b.*?</item>", text, re.S):
        it = m.group(0)
        ident = tag_text(it, "sec:identifier")
        products = [html.unescape(x) for x in re.findall(r'<sec:cpe[^>]*product="([^"]*)"', it)]
        out.append({
            "source": "jvn", "id": ident or tag_text(it, "link"),
            "title": tag_text(it, "title"), "url": tag_text(it, "link"),
            "date": (tag_text(it, "dc:date") or "")[:10],
            "products": products, "cves": sorted(set(CVE_RE.findall(it))),
            "severity": None, "severity_from": "",
            "detail": tag_text(it, "description")[:400],
        })
    return out


def parse_usn(text):
    out = []
    for m in re.finditer(r"<item>.*?</item>", text, re.S):
        it = m.group(0)
        title = tag_text(it, "title")
        ident = title.split(":")[0].strip() if ":" in title else title
        date = ""
        pub = tag_text(it, "pubDate")
        for fmt in ("%a, %d %b %Y %H:%M:%S %z", "%a, %d %b %Y %H:%M:%S %Z"):
            try:
                date = datetime.datetime.strptime(pub, fmt).strftime("%Y-%m-%d")
                break
            except ValueError:
                pass
        # 「USN-9182-1: nginx vulnerabilities」の、コロンより後ろが対象のソフト。
        # 「vulnerability/vulnerabilities/regression」などの語を落として**パッケージ名**にする
        # （題名まるごとを製品名にすると、名前の完全一致が効かない）。
        subject = title.split(":", 1)[1] if ":" in title else title
        subject = re.sub(r"(?i)\b(vulnerabilit(?:y|ies)|regression|update|security"
                         r"|and|the)\b", " ", subject)
        subject = subject.strip(" .,:;-")
        out.append({
            "source": "usn", "id": ident, "title": title, "url": tag_text(it, "link"),
            "date": date, "products": [p for p in re.split(r"[,\s]+", subject) if p],
            "cves": sorted(set(CVE_RE.findall(it))),
            "severity": None, "severity_from": "",
            "detail": tag_text(it, "description")[:400],
        })
    return out


def parse_jpcert(text):
    out = []
    for m in re.finditer(r"<item\b.*?</item>", text, re.S):
        it = m.group(0)
        out.append({
            "source": "jpcert", "id": tag_text(it, "link").rstrip("/").split("/")[-1],
            "title": tag_text(it, "title"), "url": tag_text(it, "link"),
            "date": (tag_text(it, "dc:date") or "")[:10],
            "products": [tag_text(it, "title")],
            "cves": sorted(set(CVE_RE.findall(it))),
            "severity": None, "severity_from": "",
            "detail": tag_text(it, "description")[:400],
        })
    return out


def parse_nginx(text):
    """nginx.org の告知表。各行に深刻度と「Vulnerable / Not vulnerable」の版の範囲がある。"""
    out = []
    plain = re.sub(r"<[^>]+>", "\n", text)
    plain = html.unescape(plain)
    blocks = re.split(r"\n\s*(?=Severity:)", plain)
    for b in blocks:
        if "Severity:" not in b:
            continue
        sev = re.search(r"Severity:\s*(\w+)", b)
        cves = sorted(set(CVE_RE.findall(b)))
        vuln = re.search(r"Vulnerable:\s*([^\n]+)", b)
        fixed = re.search(r"Not vulnerable:\s*([^\n]+)", b)
        title = next((ln.strip() for ln in b.splitlines() if ln.strip()), "")
        out.append({
            "source": "nginx", "id": (cves[0] if cves else "nginx:" + title[:40]),
            "title": "nginx: " + title, "url": SOURCES["nginx"],
            "date": "", "products": ["nginx"], "cves": cves,
            "severity": (sev.group(1).lower() if sev else None),
            "severity_from": "nginx.org の告知",
            "detail": ("対象: " + vuln.group(1).strip() if vuln else "")
                      + ("／修正済み: " + fixed.group(1).strip() if fixed else ""),
        })
    return out


def latest_versions():
    """最新版の参照（やることの文面に使う）。告知ではないので警報にはしない。"""
    latest = {}
    wp = read_cache("wordpress")
    if wp:
        try:
            offers = json.loads(wp).get("offers") or []
            vs = [o.get("current") for o in offers if o.get("current")]
            if vs:
                latest["WordPress"] = sorted(set(vs))[-1]
        except ValueError:
            pass
    php = read_cache("php")
    if php:
        vs = re.findall(r"PHP\s+(\d+\.\d+\.\d+)", php)
        if vs:
            latest["PHP"] = sorted(set(vs), key=vkey)[-1]
    return latest


# ----------------------------------------------------------------- 深刻度（CVE から引く）
def nvd_severity(cve, allow_net=True, pause=6.0):
    """NVD から CVSS の深刻度を引く。1件ずつキャッシュする（取り直さない）。

    ★待ち時間を入れる★＝鍵なしの NVD は 30 秒に5回まで。詰めて叩くと 403 が返り、
      「深刻度が引けない＝要確認」が大量に出て報告が読めなくなる。
    """
    d = os.path.join(CACHE, "nvd")
    os.makedirs(d, exist_ok=True)
    p = os.path.join(d, cve + ".json")
    if os.path.isfile(p):
        try:
            with open(p, encoding="utf-8") as f:
                return json.load(f).get("severity"), "NVD（控え）"
        except ValueError:
            pass
    if not allow_net:
        return None, ""
    url = "https://services.nvd.nist.gov/rest/json/cves/2.0?cveId=" + cve
    try:
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        with urllib.request.urlopen(req, timeout=30) as r:
            data = json.loads(r.read().decode("utf-8"))
    except (urllib.error.URLError, OSError, ValueError):
        return None, ""
    finally:
        time.sleep(pause)
    sev = None
    for v in data.get("vulnerabilities") or []:
        metrics = (v.get("cve") or {}).get("metrics") or {}
        for key in ("cvssMetricV40", "cvssMetricV31", "cvssMetricV30", "cvssMetricV2"):
            for e in metrics.get(key) or []:
                s = (e.get("cvssData") or {}).get("baseSeverity") or e.get("baseSeverity")
                if s:
                    sev = s.lower()
                    break
            if sev:
                break
    with open(p, "w", encoding="utf-8") as f:
        json.dump({"severity": sev}, f)
    return sev, "NVD"


def resolve_severity(adv, allow_net=True, pause=6.0):
    if adv.get("severity"):
        return adv["severity"], adv.get("severity_from") or "告知そのもの"
    for cve in adv.get("cves") or []:
        sev, src = nvd_severity(cve, allow_net=allow_net, pause=pause)
        if sev:
            return sev, src + "（" + cve + "）"
    return None, ""


# ----------------------------------------------------------------- 台帳との突き合わせ
def vkey(v):
    """版の大小を比べるための鍵（ディストリの接尾辞は切り落とす）。"""
    head = re.split(r"[-+~]", v)[0]
    return tuple(int(x) if x.isdigit() else 0 for x in head.split("."))


def read_ledger(path=None):
    if path or os.environ.get("VULN_LEDGER_SOURCE") == "md":
        cmd = [sys.executable, LEDGER_TOOL, "--json"]
        if path:
            cmd.append(path)
    else:
        cmd = [sys.executable, ATTRS_TOOL, "--json"]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError("台帳を読めません: " + (r.stdout or r.stderr)[:300])
    return json.loads(r.stdout)


def hits_product(adv, product):
    """この告知が、台帳の product の件かを決める。

    ★本文は見ない★（誤検知の正体）。
      ①構造化された製品名（JVN の CPE・USN のパッケージ名）があれば**それだけ**で決める
      ②無ければ題名を厳しい形で見る
    どちらでも、除外語に当たれば落とす（別製品・プラグインの件を本体に混ぜない）。
    """
    rule = WATCH[product]
    title = adv.get("title", "")
    names = [norm_name(x) for x in (adv.get("products") or [])]
    if rule["exclude"] and rule["exclude"].search(title):
        return False
    if names:
        if any(n in rule["names"] for n in names):
            return True
        # USN のパッケージ名は php8.3 / php7.4-fpm のように版が付く＝頭で合わせる
        for n in names:
            base = re.sub(r"[0-9.].*$", "", n)
            if base and base in rule["names"]:
                return True
        # 製品名が分かっているのに当たらなかった＝この告知は別製品の件
        return False
    return bool(rule["title"].search(title))


def match(ledger, advisories, min_severity="high", since_days=3, today=None,
          allow_net=True, pause=6.0):
    today = today or datetime.date.today()
    gate = SEV_ORDER.get(min_severity, 2)
    by_product = {}
    for it in ledger["items"]:
        by_product.setdefault(it["product"], []).append(it)
    # ★版が分からないソフトも突き合わせの相手にする★
    #   台帳に nginx を使うサーバーはあるが版は未記載＝`items` に入らない。これを外すと、
    #   nginx の告知が出た日に**台帳に nginx が無いことにして黙る**（2026-11-20 実際に
    #   USN-9182-1 nginx を取りこぼした）。「該当なし」に倒さないため、版なしのまま並べる。
    for u in ledger.get("unsure") or []:
        if u.get("product") and u["product"] in WATCH:
            by_product.setdefault(u["product"], []).append(
                dict(u, version=u.get("version"), distro_patched=False,
                     version_unknown=True))
    latest = latest_versions()

    findings = []
    for adv in advisories:
        if adv.get("date"):
            try:
                d = datetime.date.fromisoformat(adv["date"])
                if (today - d).days > since_days:
                    continue
            except ValueError:
                pass
        products = [p for p in WATCH if p in by_product and hits_product(adv, p)]
        if not products:
            continue
        sev, sev_from = resolve_severity(adv, allow_net=allow_net, pause=pause)
        # ★深刻度が引けないものを捨てない★＝「該当なし」に倒さず要確認として出す
        if sev is not None and SEV_ORDER.get(sev, -1) < gate:
            continue
        for product in products:
            hosts = by_product[product]
            findings.append({
                "advisory": adv, "severity": sev or "要確認",
                "severity_from": sev_from or "深刻度を引けなかった（要確認）",
                "product": product,
                "hosts": hosts,
                "latest": latest.get(product, ""),
            })
    findings.sort(key=lambda f: -SEV_ORDER.get(f["severity"], -1))
    return findings


# ----------------------------------------------------------------- 報告の文面
def host_line(h):
    who = h.get("owner") or "（持ち主の記載なし）"
    note = ""
    if h.get("version_unknown"):
        note = "（★台帳に版が無い＝該当するか分かりません。まず版を確かめてください）"
    elif h.get("distro_patched"):
        note = "（ディストリのパッチ版＝上流の版だけでは可否を決められません）"
    return ("  - " + h["product"] + " " + (h.get("version") or "版の記載なし")
            + " … " + h["id"] + "／" + who + note)


def hosts_by_version(hosts, cap_per_version=6):
    """版ごとにまとめて並べる。★ホストを60行並べない★＝範囲に入るかは**版**で決まるので、
    版を軸にしたほうが判断が速く、報告も読める長さに収まる。"""
    groups = {}
    for h in hosts:
        groups.setdefault(h.get("version") or "版の記載なし", []).append(h)
    lines = []
    for v in sorted(groups, key=lambda x: (x == "版の記載なし", x)):
        g = groups[v]
        # ★お客様名を必ず添える★＝便の指示は「**どのお客様の**・どのサーバーが・
        #   何をすればよいか」まで。ホスト名だけでは、受け取った人が台帳を引き直す。
        who = "／".join((h.get("id") or "?")
                        + ("（" + h["owner"] + "）" if h.get("owner") else "")
                        for h in g[:cap_per_version])
        if len(g) > cap_per_version:
            who += "／ほか " + str(len(g) - cap_per_version) + "件"
        mark = ""
        if g[0].get("version_unknown"):
            mark = "★版が未記載＝まず版を確かめる "
        elif any(h.get("distro_patched") for h in g):
            mark = "※ディストリのパッチ版 "
        lines.append("  - " + v + "（" + str(len(g)) + "件）" + mark + ": " + who)
    return lines


def render(findings, ledger, today):
    L = []
    L.append("# 脆弱性チェック " + str(today))
    L.append("")
    if not findings:
        L.append("該当候補はありません。")
        return "\n".join(L)
    crit = [f for f in findings if f["severity"] == "critical"]
    L.append("critical " + str(len(crit)) + "件 ／ 合計 " + str(len(findings)) + "件")
    L.append("")
    for f in findings:
        adv = f["advisory"]
        mark = {"critical": "🔴", "high": "🟠"}.get(f["severity"], "⚪")
        L.append("## " + mark + " [" + f["severity"] + "] " + adv["title"])
        L.append("- 告知: " + adv["id"] + "（" + adv["source"] + "）" + adv.get("url", ""))
        if adv.get("cves"):
            L.append("- CVE: " + " ".join(adv["cves"][:6]))
        L.append("- 深刻度の出どころ: " + f["severity_from"])
        if adv.get("detail"):
            L.append("- 告知の要点: " + adv["detail"][:200])
        if f["advisory"]["source"] == "vuln-check":
            L.append("- やること: `python3 bin/vuln-check.py fetch` が通るか確かめる"
                     "（cron のログ＝data/vuln-check/check.log）。"
                     "**この状態では該当なしと判断できません**")
        else:
            L.append("- 台帳の該当候補（" + f["product"] + "・" + str(len(f["hosts"]))
                     + "件／版ごと）:")
            L.extend(hosts_by_version(f["hosts"]))
            L.append("- やること: " + action_text(f))
        L.append("")
    unsure = ledger.get("unsure") or []
    if unsure:
        L.append("## 台帳側で確かめたいこと（" + str(len(unsure)) + "件・突き合わせられない分）")
        for u in unsure[:15]:
            L.append("- " + u["id"] + "：" + u["reason"])
        if len(unsure) > 15:
            L.append("- （ほか " + str(len(unsure) - 15) + "件。全文は `python3 bin/"
                     + ("vuln-attrs.py" if ledger.get("source") == "attrs" else "vuln-ledger.py")
                     + "` で出ます）")
        L.append("")
    L.append("※ 版の範囲までは確定していません（候補です）。"
             "ディストリ・事業者のパッチ版は上流の版だけで可否を決めないでください。")
    L.append("※ この道具はサーバーに触りません（読み取りのみ）。")
    return "\n".join(L)


def action_text(f):
    adv, product = f["advisory"], f["product"]
    if adv["source"] == "usn":
        return ("告知（" + adv.get("url", "") + "）の修正版と台帳の版を見比べ、"
                "古いものを apt で更新する。**ディストリのパッチ版なので上流の版では判断しない**")
    if f["latest"]:
        return (product + " の最新は " + f["latest"] + "。台帳の版がこれより古い行から、"
                "告知の対象範囲に入るかを1件ずつ確かめる")
    return ("告知（" + adv.get("url", "") + "）の対象範囲と台帳の版を見比べ、"
            "入るものを「要確認」として残したまま順に確かめる")


# ----------------------------------------------------------------- 警報の間引きと配信
def load_state():
    if os.path.isfile(STATE):
        try:
            with open(STATE, encoding="utf-8") as f:
                return json.load(f)
        except ValueError:
            pass
    return {"alerts": {}}


def save_state(s):
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    tmp = STATE + ".part"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(s, f, ensure_ascii=False, indent=1)
    os.replace(tmp, STATE)


def due_findings(findings, state, today, repeat_days):
    """送るべきものだけ返す。

    ★check-ssl.sh と同じ規律★
      ①一度も送っていないものは必ず送る（状態ファイルが無い・壊れている＝初回扱い）
      ②まだ対応済みになっていないものは repeat_days ごとに送り直す（暦日で数える）
      ③**送信に成功したときだけ**送った印を付ける（失敗を印にすると翌日に再試行されない）
      ④resolve されたものは送らない
    """
    out = []
    for f in findings:
        key = f["advisory"]["id"] + "/" + f["product"]
        rec = state["alerts"].get(key)
        if rec and rec.get("resolved"):
            continue
        if not rec or not rec.get("last_notified"):
            out.append(f)
            continue
        try:
            last = datetime.date.fromisoformat(rec["last_notified"])
        except ValueError:
            out.append(f)
            continue
        if (today - last).days >= repeat_days:
            out.append(f)
    return out


def mark_notified(findings, state, today):
    for f in findings:
        key = f["advisory"]["id"] + "/" + f["product"]
        rec = state["alerts"].setdefault(key, {})
        rec.setdefault("first_seen", str(today))
        rec["last_notified"] = str(today)
        rec["severity"] = f["severity"]
        rec["product"] = f["product"]
        rec["hosts"] = len(f["hosts"])
        rec.setdefault("resolved", None)


def send_mailbox(body, subject, dry_run=False):
    cmd = ["bash", MAILBOX, "local-send", "--from", "dev", "--to", "management",
           "--type", "report", "--subject", subject]
    if dry_run:
        print("  [dry-run] 受信箱へ: " + " ".join(cmd[3:]))
        return True
    env = dict(os.environ, MYAGENT_AGENT="dev")
    r = subprocess.run(cmd, input=body, capture_output=True, text=True, env=env)
    if r.returncode != 0:
        print("  ⚠️ 受信箱へ送れません: " + (r.stderr or r.stdout)[:300], file=sys.stderr)
        return False
    print("  受信箱へ送りました（management）")
    return True


def send_slack(findings, today, dry_run=False):
    """★critical だけ★（2026-11-20 社長ご指示）。本文に認証情報は入らない。"""
    crit = [f for f in findings if f["severity"] == "critical"]
    if not crit:
        return True
    lines = ["🔴 脆弱性 critical " + str(len(crit)) + "件（" + str(today) + "）"]
    for f in crit:
        lines.append("・" + f["advisory"]["title"][:80]
                     + "（" + f["product"] + "・台帳 " + str(len(f["hosts"])) + "件）")
        lines.append("  " + f["advisory"].get("url", ""))
    lines.append("詳しくはマネジメント窓口の受信箱、または "
                 "`python3 bin/vuln-check.py open`")
    body = "\n".join(lines)
    cmd = ["bash", SLACK] + (["--dry-run"] if dry_run else []) + [body]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        print("  ⚠️ Slack へ送れません: " + (r.stderr or r.stdout)[:300], file=sys.stderr)
        return False
    print("  Slack へ送りました（critical " + str(len(crit)) + "件）"
          + ("＝dry-run" if dry_run else ""))
    return True


# ToDo は「株式会社はなさか > マイエージェント > エージェント開発」ではなく
# **保守の案件**に付けたいが、案件 ID は台帳側の決め事なので環境変数で渡す。
TODO_WORK_ID = os.environ.get("VULN_TODO_WORK_ID", "")

# 起票の名義と担当。`todo-post.py` と同じ台帳（数値だけ・氏名を持たない）を見る。
MEMBERS = os.path.join(ROOT, "config", "comms-members.json")


def todo_users():
    """(名義, 担当) を返す。読めなければ (None, None)＝**推測で起票しない**。

    名義＝エージェント（社長名義で作ると委任したのに社長の保有件数が増える
    ＝2026-08-24 社長ご指摘）。担当＝社長（critical を手当てするのは社長で、
    朝の一覧は担当で引かれる＝担当をエージェントにすると誰の目にも入らない）。
    """
    try:
        with open(MEMBERS, encoding="utf-8") as fh:
            ids = (json.load(fh) or {}).get("hana_user_ids") or {}
    except Exception:
        return None, None
    agent, pres = ids.get("agent"), ids.get("president")
    if not agent or not pres:
        return None, None
    return int(agent), int(pres)


def send_todo(findings, today, dry_run=False):
    """critical を hana-tools の ToDo にも起こす（Slack も受信箱も開かれない日のため）。

    ★既定では呼ばれない★（`--todo` を明示したときだけ）。外部システムへの書き込みなので
    automation.md の「手動テスト → 社長合意 → 重複防止 → 自動化」の順を守る。
    重複防止＝警報ID ごとに state.json の `todo` に印を残し、二度起こさない。
    """
    crit = [f for f in findings if f["severity"] == "critical"]
    if not crit:
        return True, []
    # ★int() を裸で呼ばないこと★＝打ち間違いの字面で ValueError が飛ぶと、
    #   受信箱へ送った後に cron が traceback で終わり、既報の印も付かない形で
    #   毎朝同じ所で転ぶ。未設定も字面違いも同じ出口（起票せず・既報にしない）に寄せる。
    if not re.fullmatch(r"[0-9]+", TODO_WORK_ID.strip()):
        why = "未設定です" if not TODO_WORK_ID.strip() else "数字ではありません"
        print("  ⚠️ ToDo を起こせません：環境変数 VULN_TODO_WORK_ID（案件 ID）が" + why
              + "。起票できなかった日は既報にしないので、翌朝もう一度出ます",
              file=sys.stderr)
        return False, []
    agent, pres = todo_users()
    if agent is None:
        print("  ⚠️ ToDo を起こせません：config/comms-members.json の hana_user_ids"
              "（agent・president）が読めません＝誰の名義で誰に起こすか不明のまま"
              "共有システムへ書き込みません", file=sys.stderr)
        return False, []
    made = []
    for f in crit:
        adv = f["advisory"]
        title = "【脆弱性 critical】" + f["product"] + "：" + adv["title"][:40]
        detail = "\n".join([
            "告知: " + adv["id"] + "（" + adv["source"] + "）" + adv.get("url", ""),
            "CVE: " + " ".join(adv.get("cves") or []),
            "台帳の該当候補: " + f["product"] + " " + str(len(f["hosts"])) + "件",
            "やること: " + action_text(f),
            "詳細はマネジメント窓口の受信箱の便、または python3 bin/vuln-check.py open",
        ])
        # ★項目名は docs §6 のまま★＝`title`/`detail`/`work_date` では 422 で弾かれる
        #   （2026-11-23 の実書き込みで判明。弾かれていたのに「起こしました」と言っていた）。
        body = json.dumps({"work_id": int(TODO_WORK_ID), "user_id": agent,
                           "assignee_user_id": pres, "content": title,
                           "description": detail, "next_work_date": str(today)},
                          ensure_ascii=False)
        if dry_run:
            print("  [dry-run] ToDo: " + title)
            made.append(adv["id"] + "/" + f["product"])
            continue
        r = subprocess.run(["bash", HANA, "create-todo", body],
                           capture_output=True, text=True)
        # ★終了コードだけ見ては足りない★＝2026-12-06（K-954）から hana-api.sh は HTTP 4xx/5xx を
        #   非0（22）で返すが、**200 で登録せずに返る応答**（requires_confirmation 等）は rc=0 のまま。
        #   当時は 422（項目名違い・必須漏れ）でも rc=0 だった。応答の中身まで見ないと
        #   「起こしました」と言いながら1件も作られていない形になる（2026-11-23 実発生）。
        res = {}
        try:
            res = json.loads(r.stdout or "{}")
        except ValueError:
            res = {}
        got = (res.get("data") or {}) if isinstance(res.get("data"), dict) else {}
        if r.returncode != 0 or not res.get("success") or not got.get("id"):
            why = res.get("message") or (r.stderr or r.stdout)[:300] or "応答が読めません"
            print("  ⚠️ ToDo を起こせません（API に弾かれました）: " + str(why),
                  file=sys.stderr)
            return False, made
        # ★作業日が落ちていないか応答で確かめる★＝空で返るなら朝の一覧に出ない
        #   ＝「起こしたつもり」で誰の目にも入らない（todo-post.py が踏んだ穴と同じ）。
        #   日付の中身は検算しない（JST の読み方を2箇所に持たない）＝空かどうかだけ見る。
        if not got.get("next_work_date"):
            print("  ⚠️ ToDo は作れましたが作業日が保存されませんでした（id="
                  + str(got.get("id")) + "・送った値 " + str(today)
                  + "）＝朝の一覧に出ません。手で日付を入れてください", file=sys.stderr)
        print("  ToDo を起こしました: " + title + "（id=" + str(got.get("id")) + "）")
        made.append(adv["id"] + "/" + f["product"])
    return True, made


# ----------------------------------------------------------------- サブコマンド
def collect_advisories():
    advs = []
    for name, parser in (("jvn", parse_jvn), ("usn", parse_usn),
                         ("jpcert", parse_jpcert), ("nginx", parse_nginx)):
        text = read_cache(name)
        if text is None:
            print("  ⚠️ キャッシュがありません: " + name
                  + "（先に `vuln-check.py fetch`）", file=sys.stderr)
            continue
        advs.extend(parser(text))
    return advs


def stale_sources(now=None):
    """告知の取得元のうち、古すぎる／そもそも無いものを返す。"""
    now = now if now is not None else time.time()
    out = {}
    for name in ADVISORY_SOURCES:
        p = os.path.join(CACHE, name + ".dat")
        if not os.path.isfile(p):
            out[name] = None                      # 一度も取れていない
            continue
        age = (now - os.path.getmtime(p)) / 3600.0
        if age > STALE_HOURS:
            out[name] = age
    return out


def stale_finding(stale, today):
    """★見張りが止まったことを、見張り自身に言わせる★
    取得が全部こけると「該当なし」と区別が付かず、**黙ったまま何日でも目を閉じる**。
    0件の日に黙るのは「取れているのに該当が無い」ときだけでよい。
    （memory: ゼロは観測の遅れかもしれない／分析ループは黙らない と同じ型）
    """
    detail = "／".join(
        n + "（" + ("一度も取れていません" if h is None else "%.0f 時間前" % h) + "）"
        for n, h in sorted(stale.items()))
    return {
        "advisory": {"source": "vuln-check", "id": "vuln-check/stale",
                     "title": "脆弱性情報の取得が止まっています（見張りが目を閉じています）",
                     "url": "", "date": str(today), "cves": [],
                     "detail": "取れていない取得元: " + detail},
        "severity": "要確認",
        "severity_from": "見張り自身の自己点検",
        "product": "（取得）", "hosts": [], "latest": "",
    }


def cmd_check(a):
    trim_log()
    today = datetime.date.fromisoformat(a.today) if a.today else datetime.date.today()
    ledger = read_ledger(a.ledger)
    advs = collect_advisories()
    findings = match(ledger, advs, min_severity=a.min_severity, since_days=a.since_days,
                     today=today, allow_net=not a.no_net, pause=a.nvd_pause)
    stale = stale_sources()
    if stale:
        findings.insert(0, stale_finding(stale, today))
    state = load_state()
    to_send = due_findings(findings, state, today, a.repeat_days)

    report = render(to_send if (a.mailbox or a.slack or a.todo) else findings, ledger, today)
    if not (a.mailbox or a.slack or a.todo):
        print(report)
        print()
        print("（突き合わせ " + str(len(findings)) + "件 ／ 今日送る分 "
              + str(len(to_send)) + "件。配るときは --mailbox --slack --todo）")
        return 0

    if not to_send:
        # ★該当が無い日は黙る★（便の指示）。送らず、状態も触らない。
        print("今日 送るものはありません（該当候補 " + str(len(findings))
              + "件はすべて既報・または対応済み）")
        return 0

    subject = ("【脆弱性】critical "
               + str(len([f for f in to_send if f["severity"] == "critical"]))
               + "件／合計 " + str(len(to_send)) + "件（" + str(today) + "）")
    ok = True
    if a.mailbox:
        ok = send_mailbox(report, subject, dry_run=a.dry_run) and ok
    if a.slack:
        ok = send_slack(to_send, today, dry_run=a.dry_run) and ok
    todo_made = []
    if a.todo:
        ok2, todo_made = send_todo(to_send, today, dry_run=a.dry_run)
        ok = ok2 and ok
    # ★送信に成功したときだけ印を付ける★（失敗を既報にすると翌日に再試行されない）
    if ok and not a.dry_run:
        mark_notified(to_send, state, today)
        for key in todo_made:
            state["alerts"].setdefault(key, {})["todo"] = str(today)
        save_state(state)
    elif a.dry_run:
        print("（dry-run なので「送った」印は付けていません＝明日もう一度出ます）")
    return 0 if ok else 1


def cmd_open(a):
    state = load_state()
    rows = [(k, v) for k, v in sorted(state["alerts"].items()) if not v.get("resolved")]
    if not rows:
        print("未対応の警報はありません。")
        return 0
    print("未対応の警報 " + str(len(rows)) + "件（対応したら "
          "`python3 bin/vuln-check.py resolve <ID>`）")
    for k, v in rows:
        print("- [" + (v.get("severity") or "?") + "] " + k
              + "／台帳の該当 " + str(v.get("hosts", "?")) + "件"
              + "／初出 " + (v.get("first_seen") or "?")
              + "／最後の通知 " + (v.get("last_notified") or "未"))
    return 1          # ★残っていれば終了コード1★＝監視・cron のログからも拾える


def cmd_resolve(a):
    state = load_state()
    if a.alert_id not in state["alerts"]:
        print("その警報 ID はありません: " + a.alert_id, file=sys.stderr)
        return 1
    state["alerts"][a.alert_id]["resolved"] = str(datetime.date.today())
    save_state(state)
    print("対応済みにしました: " + a.alert_id)
    return 0


def main(argv=None):
    p = argparse.ArgumentParser(description="毎朝の脆弱性チェック（読み取りのみ）")
    sub = p.add_subparsers(dest="cmd", required=True)

    f = sub.add_parser("fetch", help="公表情報を取る")
    f.add_argument("--source", choices=sorted(SOURCES))
    f.add_argument("--max-age-hours", type=float, default=20.0)
    f.add_argument("--force", action="store_true")

    c = sub.add_parser("check", help="台帳と突き合わせる")
    c.add_argument("--ledger")
    c.add_argument("--min-severity", default="high", choices=["critical", "high", "medium", "low"])
    c.add_argument("--since-days", type=int, default=3)
    c.add_argument("--repeat-days", type=int, default=3)
    c.add_argument("--today")
    c.add_argument("--no-net", action="store_true", help="NVD を引かない（テスト・手元確認用）")
    c.add_argument("--nvd-pause", type=float, default=6.0)
    c.add_argument("--mailbox", action="store_true")
    c.add_argument("--slack", action="store_true", help="critical だけ送る")
    c.add_argument("--todo", action="store_true", help="critical を ToDo にも起こす")
    c.add_argument("--dry-run", action="store_true")

    sub.add_parser("open", help="未対応の警報（あれば終了コード1）")
    r = sub.add_parser("resolve", help="対応済みにする")
    r.add_argument("alert_id")

    a = p.parse_args(argv)
    return {"fetch": cmd_fetch, "check": cmd_check,
            "open": cmd_open, "resolve": cmd_resolve}[a.cmd](a)


if __name__ == "__main__":
    sys.exit(main())
