#!/usr/bin/env bash
# bin/vuln-ledger.py（管理サーバー台帳の読み取り）の回帰テスト。
#
# 契機＝2026-11-20、便 M-20261119T173506-management-ef1ebb の②「毎朝の脆弱性チェック」。
# testing.md §2 の条件③に当たる＝**判定ロジックを持つツール**（どの版を突き合わせ対象に
# するかを決める）。ここが狂うと、毎朝の報告が**無い穴を報告する**か**ある穴を黙る**。
# 守りたい不変条件：
#   (1) **推測で確定させない**＝版が無い・書き方が揺れている・製品が疑わしいものは要確認へ
#   (2) 台帳が「もう使っていない」と書いている版（→・「…から」）は突き合わせない
#       ＝直したのに毎朝鳴り続ける警報を作らない
#   (3) ディストリのパッチ版には印を立てる（上流の版だけで可否を決めない＝仕様書 §6-2）
#   (4) 読めなかった行は落とさず返す（台帳を直すのは持ち主＝マネジメント）
#   (5) **ファイルを1つも書かない**（台帳はお客様名を含む git 外の資料＝読むだけ）
# ⚠️ 本物の台帳（data/management/servers.md）は使わない。**架空の名前**の台帳を組んで当てる。
# 触ったら必ず流すこと：bash bin/test-vuln-ledger.sh
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOL="$PROJ/bin/vuln-ledger.py"
[ -f "$TOOL" ] || { echo "❌ 道具が無い: $TOOL" >&2; exit 2; }

T="$(mktemp -d)"
case "$T" in /tmp/*) ;; *) echo "❌ 作業先が /tmp の外: $T" >&2; exit 2 ;; esac
trap 'rm -rf "$T"' EXIT

P=0; N=0
say_ok(){ P=$((P+1)); printf '  ✅ %s\n' "$1"; }
say_ng(){ N=$((N+1)); printf '  ❌ %s\n' "$1"; if [ -n "${2:-}" ]; then printf '      → %s\n' "$2"; fi; }
has(){ case "$2" in *"$1"*) return 0 ;; *) return 1 ;; esac; }
want_in(){     if has "$1" "$2"; then say_ok "$3"; else say_ng "$3" "$(printf '%s' "$2" | tr '\n' ' ' | cut -c1-260)"; fi; }
want_not_in(){ if has "$1" "$2"; then say_ng "$3" "$(printf '%s' "$2" | tr '\n' ' ' | cut -c1-260)"; else say_ok "$3"; fi; }
want_eq(){     if [ "$1" = "$2" ]; then say_ok "$3"; else say_ng "$3" "実際=[$1] 期待=[$2]"; fi; }

# ---- 架空の台帳（実在の取引先名・ホスト名は使わない）----------------------------
cat > "$T/ledger.md" <<'LEDGER'
# 架空の台帳

## A. VPS

### A-1 架空クラウド

| ホスト名 | 顧客・用途 | IP | メモリ | OS / 構成 | PHP 等 | 状態（最終確認） | 次の作業 |
|---|---|---|---|---|---|---|---|
| alpha-prod | アルファ商会（alpha.example.jp） | 10.0.0.1 | 6GB | Ubuntu 24.04 / nginx + PHP-FPM | php8.3 8.3.6-0ubuntu0.24.04.12 | 適用済み | — |
| bravo-prod | ブラボー工業 | 10.0.0.2 | 2GB | Ubuntu 22.04 / Apache + mod_php | 7.4.33-31（確認済）・8.3.36 併存／WordPress 6.4.7 | 適用済み | — |
| charlie-prod | チャーリー社 | 10.0.0.3 | 2GB | Docker | Laravel 8.3.36 | 適用済み | — |
| delta-prod | デルタ堂 | 10.0.0.4 | 2GB | Ubuntu 26.04 / nginx | 未確認 | 未着手 | 構成を確認 |
| echo-prod | 同上 | 10.0.0.5 | 2GB | 同上 | 同上 | 未着手 | — |
| foxtrot-prod | フォックス屋 | 10.0.0.6 | 2GB | 利用期限 10/31 表記 | — | 未着手 | 用途を確認 |

## B. 共用

| ドメイン | アカウント | PHP | 状態（最終確認） | 次の作業 |
|---|---|---|---|---|
| golf.example.jp | acct1 | 5.1.6→**5.6.40**（10/23） | 最低限の対応 | 8.3 提案 |
| hotel.example.jp | acct1 | 8.3.36（10/30 に 8.0.30 から） | 完了 | — |
| india.example.jp | acct2 | 7.4.33 | 未着手 | 8.3 へ |
| juliet.example.jp | acct2 | 8.3.36／WP 5.4.2（/blog）・4.4.1（/old） | 適用済み | WP 更新 |

## D. ドメイン（ソフトを持たない表＝見ない）

| ドメイン | 契約期限 | 推定サーバー | 次の作業 |
|---|---|---|---|
| kilo.example.jp | 2027/01/01 | alpha-prod | dig で IP 確認 |
LEDGER

OUT="$(python3 "$TOOL" "$T/ledger.md" 2>&1)"
JSON="$(python3 "$TOOL" --json "$T/ledger.md" 2>&1)"
j(){ printf '%s' "$JSON" | python3 -c "import json,sys;print($1)"; }

echo "=== 使い方・入口 ==="
OUT_NG="$(python3 "$TOOL" "$T/nosuch.md" 2>&1)"; RC=$?
want_eq "$RC" "1" "台帳が無ければ終了コード1"
want_in "台帳が見つかりません" "$OUT_NG" "台帳が無い理由を言う"
printf '%s' "$JSON" | python3 -c 'import json,sys; json.load(sys.stdin)' \
  && say_ok "--json は JSON として読める" || say_ng "--json は JSON として読める" ""

echo
echo "=== ★ファイルを1つも書かない（台帳はお客様名を含む資料＝読むだけ）==="
BEFORE="$(find "$T" -type f | sort)"
python3 "$TOOL" "$T/ledger.md" >/dev/null 2>&1
python3 "$TOOL" --json "$T/ledger.md" >/dev/null 2>&1
AFTER="$(find "$T" -type f | sort)"
want_eq "$AFTER" "$BEFORE" "★実行してもファイルが増えない"

echo
echo "=== 版の取り出し ==="
want_in '"version": "8.3.6-0ubuntu0.24.04.12"' "$JSON" "ディストリのパッチ版をそのまま1つに取る"
want_in '"distro_patched": true' "$JSON" "★ディストリのパッチ版に印を立てる（上流の版だけで決めない）"
want_not_in '"version": "8.3"' "$JSON" "★系列だけの表記（php8.3）は版として数えない"
want_in '"version": "7.4.33-31"' "$JSON" "事業者が独自に振った版も1つに取る"
want_in '"version": "6.4.7"' "$JSON" "同じセルの WordPress の版を PHP と混ぜない"
PHPVERS="$(j 'json.dumps(json.load(sys.stdin)["summary"]["PHP"], ensure_ascii=False)')"
want_in '"8.3.36"' "$PHPVERS" "PHP の一覧に 8.3.36 が入る"
want_not_in '"6.4.7"' "$PHPVERS" "★PHP の一覧に WordPress の版が混ざらない"
WPVERS="$(j 'json.dumps(json.load(sys.stdin)["summary"]["WordPress"], ensure_ascii=False)')"
want_in '"5.4.2"' "$WPVERS" "WP の複数サイト分の版を取る"
want_in '"4.4.1"' "$WPVERS" "WP の2つ目の版も取る"

echo
echo "=== ★もう使っていない版は突き合わせない（直したのに鳴り続けないため）==="
SUP="$(j 'json.dumps(json.load(sys.stdin)["superseded"], ensure_ascii=False)')"
want_in '"5.1.6"' "$SUP" "★矢印の手前（5.1.6→5.6.40）は旧版"
want_in '"8.0.30"' "$SUP" "★括弧の「…から」（8.3.36（…8.0.30 から））は旧版"
want_not_in '"5.1.6"' "$PHPVERS" "★旧版は突き合わせの一覧に入れない"
want_not_in '"8.0.30"' "$PHPVERS" "★「…から」の版も突き合わせない"
want_in '"5.6.40"' "$PHPVERS" "矢印の先（現役）は突き合わせる"

echo
echo "=== ★推測で確定させない（要確認へ回す）==="
UNSURE="$(j 'json.dumps(json.load(sys.stdin)["unsure"], ensure_ascii=False)')"
want_in "Laravel の版に PHP の版" "$UNSURE" "★Laravel 8.3.36 を黙って PHP に読み替えない"
want_not_in '"product": "Laravel", "version": "8.3.36", "segment"' "$PHPVERS" "Laravel を確定の山に入れない"
want_in "台帳に書かれていない（未確認）" "$UNSURE" "未確認は要確認へ"
want_in "「同上」" "$UNSURE" "★「同上」の指し先を機械で決めない"
want_in "nginx は名前だけで版が書かれていない" "$UNSURE" "版がどこにも無い nginx は要確認に残す"
want_not_in "PHP は名前だけで版が書かれていない" "$UNSURE" \
  "★構成の「PHP-FPM」は、隣の列に版があるなら二重に報告しない"

echo
echo "=== 読めなかった行は落とさず返す ==="
UNREAD="$(j 'json.dumps(json.load(sys.stdin)["unreadable"], ensure_ascii=False)')"
want_in "foxtrot-prod" "$UNREAD" "ソフトが1つも読めない行は一覧で返す"
want_not_in "kilo.example.jp" "$JSON" "★ソフトを持たない表（ドメイン一覧）は見ない"

echo
echo "=== 人が読む出力 ==="
want_in "## 突き合わせに使える" "$OUT" "見出し：使える"
want_in "## 要確認＝確定させない" "$OUT" "見出し：要確認"
want_in "## 読めなかった行＝台帳を直してください" "$OUT" "見出し：読めなかった行（直す主体を書く）"
want_in "合計: 使える" "$OUT" "合計行を出す"

echo
echo "合計: 合格 $P ／ 不合格 $N"
[ "$N" -eq 0 ] || exit 1
