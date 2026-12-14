# ルール通知トークン 発行台帳（rule-reporter）

`claude-rules` テンプレを使う案件が「ルールの問題」を目安箱（`rule-kaizen`）へ**一方向で**
通知するためのトークンの発行記録。**トークン値はここには書かない**（実体は
`data/secrets/mailbox-tokens.json`・git 追跡外）。このファイルは「誰に・いつ・いつまで出したか」
を社長がいつでも見られるようにするための台帳。

- 発行・失効・手当ての記録は `python3 bin/rule-reporter.py issue|revoke|migrated`（手で編集しない＝表と台帳がズレる）
- 最終使用（日時・接続元IP）は `python3 bin/rule-reporter.py list` で見る
- 失効は行を消さず「失効」に変える。**消すと後から「そんな番号あったか」が分からなくなる**
- 「手当て」列＝**案件側で1回だけ必要な手作業**の済み具合（例: TB-019＝更新スクリプトの自己上書き）。
  🚨 **印が入るのは案件からの申告があったときだけ。** こちらに残る記録（`list` の「最後に取りに来た版」）は
  **取りに来たこと**しか示さず、**適用できたことの証拠にならない**（TB-019 は取得の後で落ちる）。
  入れ方＝`python3 bin/rule-reporter.py migrated <RR-NNN|案件名> --item TB-019 [--on 済んだ日]`

| 番号 | 案件 | テンプレ | agent_id | 発行日 | 期限 | 状態 | 手当て | 失効日 | 備考・失効理由 |
|------|------|----------|----------|--------|------|------|--------|--------|----------------|
| RR-001 | 接続テスト | — | `rr-setup-check` | 2026-09-11 | 2026-09-12 | 失効 | — | 2026-09-11 | 疎通確認のための一時発行（確認済み） |
| RR-002 | 接続テスト（失効まで） | — | `rr-setup-check2` | 2026-09-11 | 2026-09-12 | 失効 | — | 2026-09-11 | 疎通確認のための一時発行（確認済み） |
| RR-003 | 接続テスト（レビュー反映後） | — | `rr-recheck` | 2026-09-11 | 2026-09-12 | 失効 | — | 2026-09-11 | 疎通確認のための一時発行（確認済み） |
| RR-004 | 疎通テスト（B） | — | `rr-e2e-check` | 2026-09-11 | 2026-09-12 | 失効 | — | 2026-09-11 | 疎通確認のための一時発行（確認済み） |
| RR-005 | 疎通テスト（B・修正後） | — | `rr-e2e2` | 2026-09-12 | 2026-09-13 | 失効 | — | 2026-09-12 | 疎通確認のための一時発行（確認済み） |
| RR-006 | 疎通テスト（配信） | website | `rr-e2e-dist` | 2026-09-12 | 2027-09-12 | 失効 | — | 2026-09-12 | 疎通確認のための一時発行（確認済み） |
| RR-007 | 全国スタンプラリー（starally） | websystem | `rr-starally` | 2026-09-13 | 2027-09-13 | 有効 | — |  |  |
| RR-008 | hana_tools | websystem | `rr-hana-tools` | 2026-09-14 | 2027-09-14 | 有効 | — |  |  |
| RR-009 | konjaku_photo | websystem | `rr-konjaku-photo` | 2026-09-14 | 2027-09-14 | 有効 | — |  |  |
| RR-010 | よしだ歯科 | website | `rr-yoshida` | 2026-09-18 | 2027-09-18 | 有効 | — |  |  |
| RR-011 | 大阪トヨペット toyopet-lp | website | `rr-toyopet-lp` | 2026-09-18 | 2027-09-18 | 有効 | — |  |  |
| RR-012 | earthraise_web | website | `rr-earthraise-web` | 2026-10-01 | 2027-10-01 | 有効 | — |  |  |
| RR-013 | hana-analysis-portal | websystem | `rr-rr-hana-analysis-portal` | 2026-10-08 | 2027-10-08 | 失効 | — | 2026-10-08 | 識別子の誤り（agent_id の接頭辞が二重 rr-rr-）。RR-014 で再発行 |
| RR-014 | hana-analysis-portal | websystem | `rr-hana-analysis-portal` | 2026-10-08 | 2027-10-08 | 有効 | — |  |  |
| RR-015 | tanoseemo | websystem | `rr-tanoseemo` | 2026-10-30 | 2027-10-30 | 有効 | — |  |  |
| RR-016 | hana-client-portal | websystem | `rr-hana-client-portal` | 2026-11-02 | 2027-11-02 | 有効 | — |  |  |
| RR-017 | site-analyzer | websystem | `rr-site-analyzer` | 2026-11-02 | 2027-11-02 | 有効 | — |  |  |
| RR-018 | 藤阪ガス | website | `rr-fujisaka` | 2026-11-05 | 2027-11-05 | 有効 | — |  |  |
| RR-019 | おもいでフォト | websystem | `rr-omoide-photo` | 2026-11-06 | 2027-11-06 | 有効 | — |  |  |
| RR-020 | オリジナルシャンパン | website | `rr-original-champagne` | 2026-11-06 | 2027-11-06 | 有効 | — |  |  |
| RR-021 | スタープライド（starpride.co.jp） | website | `rr-starpride` | 2026-11-12 | 2027-11-12 | 有効 | — |  |  |
| RR-022 | marukoma（marukoma.com） | website | `rr-marukoma` | 2026-11-13 | 2027-11-13 | 有効 | — |  |  |
| RR-023 | hana-chat（hana-chat.jp） | websystem | `rr-hana-chat` | 2026-11-16 | 2027-11-16 | 有効 | — |  |  |
| RR-024 | 姿勢チェックアプリ（梅木様） | websystem | `rr-posture-check` | 2026-11-20 | 2027-11-20 | 有効 | — |  |  |
| RR-025 | y-com.info | website | `rr-ycom` | 2026-11-28 | 2027-11-28 | 有効 | — |  |  |
| RR-026 | 横浜 今昔まち歩きキャンペーン | websystem | `rr-konjaku-machiaruki` | 2026-11-29 | 2027-11-29 | 有効 | — |  |  |
| RR-027 | marukoma-tool | websystem | `rr-marukoma-tool` | 2026-12-07 | 2027-12-07 | 有効 | — |  |  |
| RR-028 | 滋賀トヨタ（shigatoyota.co.jp） | website | `rr-shigatoyota` | 2026-12-14 | 2027-12-14 | 有効 | — |  |  |
