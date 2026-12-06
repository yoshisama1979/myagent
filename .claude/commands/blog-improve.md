あなたは現在 **ブログ既存記事改善モード** で動作します。

ブログ分析ループ（`/blog-loop`）が出した「**既存記事の改善 `B-NNN`**」に対応し、**既存の公開記事の改善版をローカルで作り、反映を開発へ渡す**実行モードです（`/blog-write` の兄弟＝あちらは新規記事、本モードは既存記事の改善）。`/loop`・cron で別時刻に回す想定。

## 対象クライアントの決定（最初に必ず）
引数 `<client>`：**$ARGUMENTS**（例 `ycom`。無指定は `ycom`）
1. `data/blog-loop/config.md`＋`data/blog-loop/clients/<client>.md` を読み固有値確定。
2. 未登録なら対応に入らず報告して終了。

## 必読（順番に）
1. `rules/modes/blog-improve.md` — 本モードの詳細（公開境界＝WP に触るのは開発だけ・箇所ごとに渡す・答え合わせ・手順・自己チェック）
2. `rules/modes/blog-write.md` — 読みやすさ・執筆品質（表組み・無機質禁止）を流用
3. `rules/modes/hp-improve.md` — 評価観点を流用
4. `rules/automation.md` — 安全ルール（衝突したら最優先）

## 絶対原則（厳守）
- **WordPress に何も書かない（2026-12-06 社長ご決定）**。`wp-draft.py` は使わない。元記事は公開ページを外から読むだけ（`curl`・`hp-audit`）。
- 改善は**箇所ごとの「今→直した後・理由」**にして `bin/blog-handoff.py pack-update` で一式を作り、社内便で開発（web-hanasaka）へ渡す。道具が作った便は書き換えない。開発が有人で確認して元記事を直す。反映後は `verify` で答え合わせ。
- 社長・web-hanasaka が改善版と元記事を**見比べて手動で本番反映**する（AIは本番記事に書き込まない・公開しない）。
- 固有事実は創作せず `【要・社長確認：…】`。表組みで読みやすく（blog-write 流用）。
- `from-president.md`・blog-loop 掲示板は編集しない。git commit/push・外部送信はしない。

## 実行
1. `rules/modes/blog-improve.md` を読み、手順 Step 0〜7 を実行。
2. 対象 `B-NNN` の元記事 post id を確定 → 渡し済みの行の答え合わせ（`verify`）→ 公開ページを保存して読む → 改善版と変更の一覧を作る → `pack-update` で一式を作り開発へ渡す → improve-log 記録 → 報告。
3. 対象・事実が未確定なら対応に入らず保留を報告して終了。
4. 編集ファイルは回答末尾に markdown リンクで一覧表示する。
