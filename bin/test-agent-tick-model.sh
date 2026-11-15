#!/usr/bin/env bash
# agent-tick.sh の「エージェント別モデル指定」の回帰テスト（2026-11-15）。
#
# rules/testing.md §2：無人ループの判定ロジックなので回帰テスト必須。
#
# ★このしかけで一番怖いのは「対応表はあるのに起動行へ渡っていない」こと★
#   その場合テストの無い世界では**黙って既定モデルのまま回り続ける**（エラーも警報も出ない）。
#   だから対応表の値そのものより先に、①起動行が model_args を展開しているか
#   ②model_args が agent_model の戻り値で組まれているか を固定する。
set -u
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$PROJ/bin/agent-tick.sh"
[ -f "$SRC" ] || { echo "❌ agent-tick.sh が無い: $SRC" >&2; exit 2; }
P=0; N=0
ok() { P=$((P+1)); echo "  ✅ $1"; }
ng() { N=$((N+1)); echo "  ❌ $1"; [ $# -ge 2 ] && echo "      → $2"; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

echo "■ 1. 対応表（agent_model）の戻り値"
# 本体から関数だけを取り出して持ち込む（ロジックを書き写さない＝二重管理を避ける）
sed -n '/^agent_model() {/,/^}/p' "$SRC" > "$T/fn.sh"
[ -s "$T/fn.sh" ] || { echo "❌ agent_model 関数が見つからない（名前が変わった？）" >&2; exit 2; }
# shellcheck disable=SC1090
. "$T/fn.sh"

[ "$(agent_model overseer)" = "claude-fable-5-2" ] \
  && ok "overseer → claude-fable-5-2（2026-11-15 社長ご指示）" \
  || ng "overseer のモデルが fable 5.2 でない" "実際: $(agent_model overseer)"

# ★エイリアスで固定していないこと＝'fable' は最新を指すので版が黙って変わる
case "$(agent_model overseer)" in
  *-5-2) ok "完全名で固定されている（エイリアスでない）" ;;
  *)     ng "版まで固定されていない" "実際: $(agent_model overseer)" ;;
esac

[ "$(agent_model overseer-followup)" = "claude-fable-5-2" ] \
  && ok "overseer-followup（追跡tick）も同じモデル" \
  || ng "追跡tickのモデルが統括と揃っていない" "実際: $(agent_model overseer-followup)"

for a in partner comms memo chat "hp-loop:ycom" "blog-loop:ycom"; do
  if [ -z "$(agent_model "$a")" ]; then ok "$a は空＝既定モデルのまま（従来の挙動を変えない）"
  else ng "$a に意図しないモデル指定が入っている" "実際: $(agent_model "$a")"; fi
done

# 環境変数での上書き（テスト・一時切り替え用）。空文字の明示指定は「指定なし」に戻せること
[ "$(OVERSEER_MODEL=claude-opus-5 agent_model overseer)" = "claude-opus-5" ] \
  && ok "OVERSEER_MODEL で上書きできる" || ng "OVERSEER_MODEL の上書きが効かない"
[ -z "$(OVERSEER_MODEL= agent_model overseer)" ] \
  && ok "OVERSEER_MODEL='' で既定モデルへ戻せる（- 展開を使っている）" \
  || ng "空文字の明示指定が既定値に化けている（:- を使っている）"

echo "■ 2. 起動行への結線（ここが切れると黙って既定モデルで回る）"
RUNLINE=$(grep -n 'MYAGENT_UNATTENDED=1 MYAGENT_AGENT=' "$SRC")
[ -n "$RUNLINE" ] || { echo "❌ claude 起動行が見つからない" >&2; exit 2; }
echo "$RUNLINE" | grep -q '"\${model_args\[@\]}"' \
  && ok "起動行が \"\${model_args[@]}\" を展開している" \
  || ng "起動行にモデル指定が渡っていない＝対応表が無効" "$RUNLINE"

grep -q 'model_args=(); local _m; _m=$(agent_model "$label")' "$SRC" \
  && ok "model_args が agent_model の戻り値から組まれている" \
  || ng "model_args の組み立てが対応表に基づいていない"

grep -q '\[ -n "$_m" \] && model_args=(--model "$_m")' "$SRC" \
  && ok "空のときは --model を付けない（配列が空のまま）" \
  || ng "空のときの分岐が無い＝--model '' を渡して落ちる恐れ"

echo "■ 3. 追跡tickの結線（出力が短い設計なので完了署名が無いと誤報になる）"
sed -n '/^done_signature() {/,/^}/p' "$SRC" | grep -q "overseer-followup) printf 'followup done:'" \
  && ok "overseer-followup に完了署名が登録されている" \
  || ng "完了署名が無い＝短い出力を「黙って落ちた」と誤報する（O-099 と同型）"
grep -q 'dispatch "overseer-followup" "/overseer-followup" "overseer-followup"' "$SRC" \
  && ok "振り分けに overseer-followup がある" || ng "振り分けに登録されていない"
[ -f "$PROJ/.claude/commands/overseer-followup.md" ] \
  && ok "スラッシュコマンドが存在する" || ng "/overseer-followup が無い＝起動しても何も読まない"
[ -x "$PROJ/bin/followup-tick.sh" ] \
  && ok "前段スクリプトが実行可能" || ng "followup-tick.sh が無い／実行権限が無い"

echo "■ 4. 構文"
bash -n "$SRC" && ok "bash -n を通る" || ng "構文エラー"

echo
echo "合計: 合格 $P ／ 不合格 $N"
[ "$N" -eq 0 ]
