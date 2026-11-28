#!/usr/bin/env bash
#
# mailbox.sh ── 拠点横断メールボックス API のクライアント
#
# 各拠点のマシンに置き、Tailscale 経由で VPS の /tools/mailbox/ を叩く。
# .env から MAILBOX_URL / MAILBOX_TOKEN を「必要キーだけ」抽出して使う（automation.md §2）。
# トークンは画面・ログに出さない。
#
# 【2つ目のサーバーに繋ぐ】 bin/mailbox.sh --server <名前> <コマンド> ...
#   .env の MAILBOX_<名前>_URL／MAILBOX_<名前>_TOKEN を使う（例 --server hana）。
#   付けなければ MAILBOX_URL／MAILBOX_TOKEN。
#   このファイルを `mailbox-<名前>.sh` という名前で置くと、--server 無しでその名前に繋ぐ
#   （既にある bin/mailbox.sh を上書きせず、並べて置くため）。
#
# 【有効】
#   bin/mailbox.sh inbox [<agent>]
#       自分宛の未読(new/)を取得。<agent> は admin のみ他人指定可。
#
#   bin/mailbox.sh send --to <agent> --subject "件名" [options] [本文...]
#       メッセージを投函。本文は引数末尾 or 標準入力（パイプ）から。
#       options:
#         --type request|report|ack|fyi   既定 request
#         --thread <id>                    会話の束ね
#         --needs-approval                 外部送信/本番改変/書き込みを促す → hold/(社長承認待ち)
#       例: echo "本文" | bin/mailbox.sh send --to yoshida-dev --subject "依頼" --thread t1
#
#   bin/mailbox.sh local-send --from <agent> --to <agent> --subject "件名" [options] [本文...]
#       同一マシン(VPS)内の内部調整を HTTP 不経由で new/ へ直接投函（json安全・atomic・一意id）。
#       from を自己申告できる（同一マシン例外）。needs_approval は常に false。
#       外部送信/本番改変/書込を促すものは使わず、通常の send（+--needs-approval）を使うこと。
#       options: --type request|report|ack|fyi（既定 request）/ --thread <id>
#
#   bin/mailbox.sh done <id>
#       自分宛の new/<id> を処理済み(cur/)へ移動。本文は編集しない。
#
# 【スライス3以降・現在サーバが 501】
#   bin/mailbox.sh approve <id>      社長(admin)だけ hold/ → new/
#
# 規約・書式は rules/modes/mailbox.md を参照。

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="$ROOT_DIR/.env"

die() { echo "エラー: $*" >&2; exit 1; }

command -v curl >/dev/null 2>&1 || die "curl が見つかりません"
command -v python3 >/dev/null 2>&1 || die "python3 が見つかりません（送信のJSON生成に使用）"
[ -f "$ENV_FILE" ] || die ".env が見つかりません（$ENV_FILE）。.env.example を参照"

# ── どのサーバーに繋ぐか（2026-11-28 追加・社長ご指摘）──────────────────────
# なぜ：1つのプロジェクトが**2つのサーバー**の便を受けることがある（例＝y-com.info の開発
#   エージェントは、開発の通信で Mac mini と、解析の受け渡しで VPS と話す）。設定が
#   MAILBOX_URL／MAILBOX_TOKEN の1組だけだと**どちらか一方にしか繋がらず**、片方の便が
#   誰にも読まれないまま溜まる（実測 2026-11-28＝VPS 側に 104通・最古 9/4）。
# 使い方：最初の引数に `--server <名前>` を付けると、.env の
#   `MAILBOX_<名前>_URL`／`MAILBOX_<名前>_TOKEN`（名前は大文字にして探す）を使う。
#     bash bin/mailbox.sh --server hana inbox      → MAILBOX_HANA_URL / MAILBOX_HANA_TOKEN
#   付けなければ従来どおり MAILBOX_URL／MAILBOX_TOKEN（既存の設定はそのまま動く）。
#   環境変数 MAILBOX_SERVER=<名前> でも同じ（引数が優先）。
# ★名前の付いたサーバーの設定が無いとき、既定のサーバーへ黙って送らない★
#   ＝別のサーバーに便を投げてしまう・別の受信箱を「空でした」と読む、を作らない。
MB_SERVER="${MAILBOX_SERVER:-}"
if [ "${1:-}" = "--server" ]; then
  [ $# -ge 2 ] || die "--server <名前> の名前がありません"
  MB_SERVER="$2"; shift 2
fi
# ★ファイル名でも繋ぎ先が決まる★（2026-11-28）＝`mailbox-<名前>.sh` という名前で置くと、
#   --server を付けなくても <名前> のサーバーに繋ぐ。
#   なぜ：既にその拠点の `bin/mailbox.sh` が別のサーバー用に使われているとき、上書きせずに
#   `bin/mailbox-hana.sh` として**並べて置く**ため。毎回 --server を付ける運用だと、
#   付け忘れた1回が既定のサーバーへ繋がる（別の受信箱を読む・別のサーバーへ便を投げる）。
#   引数（--server）と環境変数（MAILBOX_SERVER）が指定されていれば、そちらが優先。
if [ -z "$MB_SERVER" ]; then
  case "$(basename "${BASH_SOURCE[0]}")" in
    mailbox-*.sh) MB_SERVER="$(basename "${BASH_SOURCE[0]}" .sh)"; MB_SERVER="${MB_SERVER#mailbox-}" ;;
  esac
fi
MB_KEY="MAILBOX"
if [ -n "$MB_SERVER" ]; then
  case "$MB_SERVER" in *[!A-Za-z0-9]*) die "--server の名前は英数字のみです: $MB_SERVER" ;; esac
  MB_KEY="MAILBOX_$(printf '%s' "$MB_SERVER" | tr '[:lower:]' '[:upper:]')"
fi

# .env から必要キーだけ抽出（全体を source しない）
MAILBOX_URL="$(grep -E "^${MB_KEY}_URL=" "$ENV_FILE" | head -1 | cut -d= -f2- || true)"
MAILBOX_TOKEN="$(grep -E "^${MB_KEY}_TOKEN=" "$ENV_FILE" | head -1 | cut -d= -f2- || true)"
[ -n "$MAILBOX_URL" ]   || die "${MB_KEY}_URL が .env に未設定です"
[ -n "$MAILBOX_TOKEN" ] || die "${MB_KEY}_TOKEN が .env に未設定です"
MAILBOX_URL="${MAILBOX_URL%/}"  # 末尾スラッシュを正規化

# curl 共通：トークンは --config 経由で渡す。
# -H "Authorization: Bearer xxx" だとトークンが curl の argv に乗り、ps / /proc から他ユーザーに見える。
# umask 077 + mktemp の一時 config（owner only）に書き、curl に読ませてから消す。
auth_curl() {
  local cfg rc=0
  cfg="$(umask 077; mktemp)" || die "一時ファイル作成に失敗"
  printf 'header = "Authorization: Bearer %s"\n' "$MAILBOX_TOKEN" > "$cfg"
  curl -sS --max-time 15 --config "$cfg" "$@" || rc=$?
  rm -f "$cfg"
  return $rc
}

cmd="${1:-}"; shift || true

case "$cmd" in
  inbox)
    to="${1:-}"
    url="${MAILBOX_URL}/?action=inbox"
    [ -n "$to" ] && url="${url}&to=${to}"
    auth_curl "$url"; echo
    ;;

  send)
    to="" subject="" type="request" thread="" needs_approval="false"
    body_args=()
    while [ $# -gt 0 ]; do
      case "$1" in
        --to)             to="${2:-}"; shift 2 ;;
        --subject)        subject="${2:-}"; shift 2 ;;
        --type)           type="${2:-}"; shift 2 ;;
        --thread)         thread="${2:-}"; shift 2 ;;
        --needs-approval) needs_approval="true"; shift ;;
        --) shift; body_args+=("$@"); break ;;
        *)  body_args+=("$1"); shift ;;
      esac
    done
    [ -n "$to" ] || die "--to <agent> は必須です"

    # 本文：引数末尾があればそれ、無ければ標準入力（パイプ）から
    if [ ${#body_args[@]} -gt 0 ]; then
      body="${body_args[*]}"
    elif [ ! -t 0 ]; then
      body="$(cat)"
    else
      body=""
    fi
    [ -n "$subject" ] || [ -n "$body" ] || die "件名(--subject)か本文のどちらかは必要です"

    # JSON 生成は python3（環境変数経由＝クォート/日本語崩れ・インジェクション防止）
    json="$(MB_TO="$to" MB_SUBJECT="$subject" MB_TYPE="$type" MB_THREAD="$thread" \
            MB_BODY="$body" MB_NA="$needs_approval" python3 -c '
import os, json
print(json.dumps({
    "to": os.environ["MB_TO"],
    "subject": os.environ["MB_SUBJECT"],
    "type": os.environ["MB_TYPE"],
    "thread": os.environ["MB_THREAD"],
    "body": os.environ["MB_BODY"],
    "needs_approval": os.environ["MB_NA"] == "true",
}, ensure_ascii=False))')"

    printf '%s' "$json" | auth_curl -X POST -H "Content-Type: application/json" \
      --data-binary @- "${MAILBOX_URL}/?action=send"; echo
    ;;

  local-send)
    # 同一マシン(VPS常駐)内の内部調整専用：HTTP を経由せず data/mailbox/new/ へ直接投函。
    # mailbox.sh(HTTP)の from はトークン由来＝1マシン1トークンで「相手の名」を名乗れないため、
    # 同居モード間の転送は from を自己申告でローカル投函する（規約 mailbox.md 同一マシン例外）。
    # needs_approval は常に false（外部送信/本番改変/書込を促すものはこの近道を使わず HTTP send + hold/ へ）。
    from="" to="" subject="" type="request" thread=""
    body_args=()
    while [ $# -gt 0 ]; do
      case "$1" in
        --from)    from="${2:-}"; shift 2 ;;
        --to)      to="${2:-}"; shift 2 ;;
        --subject) subject="${2:-}"; shift 2 ;;
        --type)    type="${2:-}"; shift 2 ;;
        --thread)  thread="${2:-}"; shift 2 ;;
        --) shift; body_args+=("$@"); break ;;
        *)  body_args+=("$1"); shift ;;
      esac
    done
    [ -n "$from" ] || die "local-send: --from <agent> は必須です"
    [ -n "$to" ]   || die "local-send: --to <agent> は必須です"
    # 早期拒否（多重防御の一段目）：from/to に識別子以外の文字が混ざっていたら弾く。
    # from はファイル名(mid)に入るため、ここを抜けないとパストラバーサル(../)の余地になる。
    case "$from" in *[!A-Za-z0-9_-]*) die "local-send: --from は英数字/_/- のみ" ;; esac
    case "$to"   in *[!A-Za-z0-9_-]*) die "local-send: --to は英数字/_/- のみ" ;; esac
    if [ ${#body_args[@]} -gt 0 ]; then
      body="${body_args[*]}"
    elif [ ! -t 0 ]; then
      body="$(cat)"
    else
      body=""
    fi
    [ -n "$subject" ] || [ -n "$body" ] || die "件名(--subject)か本文のどちらかは必要です"
    newdir="$ROOT_DIR/data/mailbox/new"
    [ -d "$newdir" ] || die "mailbox の new/ がありません（$newdir）"
    # 一意id・JSON安全生成・atomic 書き込み（tmp に書いて os.replace）を python3 で。
    # セキュリティ：from/to を厳格検証（正規表現＋登録エージェント許可リスト・president不可＝人間の代弁禁止）、
    # 格納先が new/ 直下に収まることを realpath で保証（パストラバーサル/なりすまし対策）。
    # tmp は .json 以外の接尾辞にして、書き込み途中を dispatcher(find -name '*.json') に拾わせない。
    MB_FROM="$from" MB_TO="$to" MB_SUBJECT="$subject" MB_TYPE="$type" \
    MB_THREAD="$thread" MB_BODY="$body" MB_NEWDIR="$newdir" python3 -c '
import os, json, datetime, uuid, tempfile, re, sys
ID = re.compile(r"^[A-Za-z0-9_-]{1,32}$")
# local-send を出せるのは VPS 常駐モードのみ。president(人間)は不可。受け手は実在エージェントのみ。
# 総称 hp-loop は複数サイト化で廃止：宛先は必ず hp-loop-<site>（消費する dispatch が存在する名のみ許可＝孤児化防止）。
# 各サイトループ hp-loop-<site> は「最新レポートを実装担当へ流す」ために送信者にもなる（同一VPS常駐＝local-send）。
# ブログ解析ループ blog-loop-<client> も同様（実装担当への配信＋fact質問の送信者）。VPS常駐＝local-send。
SENDERS    = {"overseer", "hanasaka-main",
              "hp-loop-ycom", "hp-loop-yoshida", "hp-loop-fujisaka", "hp-loop-yokohawaii",
              "hp-loop-rally", "hp-loop-konjaku", "hp-loop-shigatoyota",
              "blog-loop-ycom"}
RECIPIENTS = {"overseer", "hanasaka-main", "web-hanasaka", "yoshida-dev", "fujisaka-dev", "yokohawaii-dev",
              "rally-dev", "konjaku-dev", "shigatoyota-dev",
              "hp-loop-ycom", "hp-loop-yoshida", "hp-loop-fujisaka", "hp-loop-yokohawaii",
              "hp-loop-rally", "hp-loop-konjaku", "hp-loop-shigatoyota",
              "blog-loop-ycom"}
TYPES      = {"request", "report", "ack", "fyi"}
frm = os.environ["MB_FROM"]; to = os.environ["MB_TO"]; typ = os.environ["MB_TYPE"] or "request"
if not ID.match(frm) or frm not in SENDERS:
    sys.exit("local-send: 不正な --from（許可: %s）: %r" % (",".join(sorted(SENDERS)), frm))
if not ID.match(to) or to not in RECIPIENTS:
    sys.exit("local-send: 不正な --to（許可: %s）: %r" % (",".join(sorted(RECIPIENTS)), to))
if typ not in TYPES:
    sys.exit("local-send: 不正な --type（許可: %s）: %r" % (",".join(sorted(TYPES)), typ))
jst = datetime.timezone(datetime.timedelta(hours=9))
now = datetime.datetime.now(jst)
mid = "M-%s-%s-%s" % (now.strftime("%Y%m%dT%H%M%S"), frm, uuid.uuid4().hex[:6])
newdir = os.environ["MB_NEWDIR"]
dest = os.path.join(newdir, mid + ".json")
# 多重防御：格納先が必ず new/ 直下であることを保証（id 検証を抜けても外へ出さない）
if os.path.dirname(os.path.realpath(dest)) != os.path.realpath(newdir):
    sys.exit("local-send: 不正な格納先")
msg = {
    "id": mid, "thread": os.environ["MB_THREAD"], "from": frm, "to": to,
    "type": typ, "needs_approval": False, "ts": now.isoformat(),
    "subject": os.environ["MB_SUBJECT"], "body": os.environ["MB_BODY"],
}
fd, tmp = tempfile.mkstemp(dir=newdir, suffix=".tmp")
try:
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(msg, f, ensure_ascii=False, indent=2)
    os.replace(tmp, dest)
except BaseException:
    try: os.unlink(tmp)
    except OSError: pass
    raise
print(mid)'
    ;;

  done)
    id="${1:-}"
    [ -n "$id" ] || die "done <id> の id は必須です"
    auth_curl -X POST "${MAILBOX_URL}/?action=done&id=${id}"; echo
    ;;

  approve)
    echo "（approve はスライス3以降。現在サーバは 501 を返します）" >&2
    exit 2
    ;;

  ""|-h|--help|help)
    sed -n '2,36p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
    exit 1
    ;;
  *)
    die "不明なコマンド: $cmd（help を参照）"
    ;;
esac
