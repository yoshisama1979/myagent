# SYSTEM — このシステムの「動くモードの地図」

> **統括者（overseer）が毎ループ冒頭に読む入口。** 変わりにくい**構造**だけをここに置く。
> 滞り・版ズレ・未回答などの**変わりやすい状態は保存しない**（統括者が都度生成する＝[rules/modes/overseer.md](rules/modes/overseer.md)）。
> 役割分担：`OVERVIEW.md`＝ディレクトリの地図／`AI-INDEX.md`＝site/中身の地図／**本ファイル＝動くモード同士の関係の地図**。
> version 0.6（2026-09-14）｜ changelog は末尾。

---

## このシステムの捉え方

はなさかの AI 作業環境は、いつの間にか **複数の半自律モードの集合体** になっている。
各モードは「一次情報源」「出力先」「承認ゲート」「対話相手」を持ち、**非同期チャネル経由で人やほかのエージェントと会話**して案件を前へ進める。
統括者の仕事は、このモード群が **整合して・滞りなく・安全に** 回るよう見張り、改善を**提案**すること（実装は各モード／社長判断）。

土台原則（迷ったらこの順）：
1. **[rules/automation.md](rules/automation.md) が最優先**（外部送信・書き込み・破壊的操作・秘密情報）。
2. CLAUDE.md の行動指針。
3. 各モードのルール。

横断する設計思想（全モード共通）：
- **核と肉付けの二層**：CLAUDE.md に最小の核、詳細は参照ファイルへ外出し（CLAUDE.md を太らせない）。
- **記録と反映の分離（reviewer 型）**：気づきは記録し、ルール/本体への反映は社長判断でまとめて行う。都度反映しない。
- **台帳を二重に持たない**：一次情報源は1つ。ダッシュボード等は都度生成の読み取りビューにする（保存版は腐る）。
- **責務分離**：社長の領域とAIの領域を混ぜない（例：hp-loop は from-president.md を読むだけ）。
- **重複定義しない（流用）**：共通の評価観点・進め方・カイゼン台帳は元ファイルを流用し再記述しない（一方を直して他方に古い記述が残る版ズレを防ぐ。例：hp-loop は hp-improve を流用／blog-* は hp-improve・hp-loop を流用）。

---

## モード地図

| モード | 目的 | 起動 | 一次情報源（読む） | 出力先（書く・誰が） | 承認ゲート | 対話相手 | ルール（版） |
|--------|------|------|------------------|--------------------|-----------|---------|-------------|
| **board（経営会議）** | **会社の向かう先を決める**（月〜四半期）。目標そのものを問い直し、決定を台帳に残して実行へ降ろす。**実行を持たない・定時実行しない**（＝partner が日次の締切で沈んだのと同じ経路を塞ぐ） | `/board`（**社長が呼んだときだけ**・cron 非搭載） | `data/board/decisions.md`（決定台帳＝正）・`site/business/goals.html`（北極星）・`data/partner/ledger.md` の §1/§2 だけ・finance-snapshot | `data/board/decisions.md`（AIが追記）・`site/business/goals.html`（**社長がその場で承認したときだけ**） | goals.html 更新・ToDo 起票・実行は社長（board は起票案まで） | 社長 | [rules/modes/board.md](rules/modes/board.md)（0.1） |
| **マネジメント（日々のタスク管理・業務フォロー）** | **日々のタスクを起こし、こなす**（起票・順位づけ・督促・詰まり外し）＋蓄積記録を運用・実装に反映。**確認列を片づけ、社長へのお伺いを直接行う**（2026-09-14「Main」から改名＝全セッションに載る既定ルールではなく、マネジメント窓口のセッションだけが従う）。**横（日次・全社）だけでなく縦（1案件を `work_id` 確定で深く回す）も持つ**＝2026-09-25 社長ご決定で旧 `task-partner` を吸収（別の器にしていた3ヶ月、起動口が無く一度も動かなかった。畳む前の原文＝[rules/modes/retired/task-partner-v0.4.md](rules/modes/retired/task-partner-v0.4.md)） | マネジメント窓口のセッション（宛名 `management`・`bin/session-desk.py`） | `data/partner/ledger.md` ヘッダ・`todo-brief.py hold`（確認列）・hana-tools・site/・data/ | hana-tools（合意後）・site/ 各所・コード | 外部送信/hana書込/本番は社長 | 社長 | [rules/modes/management.md](rules/modes/management.md)（0.9） |
| **chat（会話窓口）** | 社長Slackの会話・相談・質問に答える＝Slack既定受け先（`hanasaka-main`） | `/chat`（反応tick・`to: hanasaka-main`） | Slack新着・site/・data/ | Slackスレッド返信・mailbox転送（解析依頼を hp-loop 等へ） | 外部送信/本番は社長 | 社長（Slack） | [.claude/commands/chat.md](.claude/commands/chat.md) |
| **talk（相談窓口）** | 社長の相談・雑談・確認に**その場で即答**する軽い器。**起動時に台帳も掲示板も読まない**（必要になったときだけ取りに行く）＝1回$1〜2。重い調査は自分でやらず partner へ渡す | `/talk <thread_ts>`（`bin/talk-tick.sh`・毎分cron・`to: talk`。**agent-tick とは別ロック**＝hp-loop が25分回っていても待たされない） | 自分宛 mailbox（相談ch＝旧#partner の新規投稿）／答えるのに要る範囲だけ site/・data/ | 相談chのスレッド返信・partner への申し送り（mailbox）。**ファイルは1つも書かない**（フックが物理的に拒否） | 調査・実装・記録・外部送信はしない＝partner へ渡す | 社長（Slack 相談ch） | [.claude/commands/talk.md](.claude/commands/talk.md) |
| **partner（経営パートナー）** | 全社横断で「今日の一手」を出し実行まで伴走。日次レポート（朝礼）＋将来の週次・月次 | `/partner`（daily 07:00・`to: partner` の反応tick） | `data/partner/`（台帳・from-president）・掲示板・hana-tools・財務スナップ・各ループの頭出し・予定・talk からの申し送り | Slack **#report**・`site/business/partner/`・`data/partner/` | 外部送信/本番は社長 | 社長（Slack #report） | [rules/modes/partner.md](rules/modes/partner.md)（1.3） |
| **Memo** | 断片メモを精度高く記録（一次入力・手動） | `/memo` | 社長の口頭メモ | `site/notes.html`・`site/clients/*/memo.html`（AI追記のみ） | — | 社長 | [rules/modes/memo.md](rules/modes/memo.md) |
| **triage（社長との窓口・v1.0）** | **人間とのやりとりの窓口のトップ**（2026-09-12 社長ご指示で格上げ）。判断待ち（`pending-scan`）と器の異常（`ledger-watch`＝台帳サイズの推移・キューの滞留）を**機械で**集め、3つ（社長判断／AIが閉じる／その場でやる）に仕分け、**社長に出すのは1回5件まで**に絞り推薦をつけて決め切る。**実行は持たず下のセッションへ降ろす**（技術＝開発／日々＝マネジメント／方向＝board）。**見えていない置き場を毎回名指しで報告する**（地の文の印・overseer の O-NNN・comms は印の規約が無い・ID重複） | `/triage`（**社長が呼んだときだけ**・定時実行しない＝毎朝走らせると読むものが1本増えて、いま直そうとしている問題を増やす） | 各レーンの台帳・掲示板（`bin/pending-scan.py` が走査）・`data/triage/state.json`（**索引であって写しではない**＝ID・置き場・日付だけ） | 各レーンの `from-president.md`（回答を返す）・`data/triage/state.json` | **他モードの台帳を直接書き換えない**＝所有モードが自分で閉じる。閉じたかは次回 `verify` で実測 | 社長 | [rules/modes/triage.md](rules/modes/triage.md)（0.1） |
| **memo-triage** | #memo の新着メモを日中その場で会話返信・軽く点検（曖昧点だけ確認）→memo-stock へ退避 | `/memo-triage`（反応tick・`to: memo`） | `data/mailbox/new/`（`to: memo`） | #memo スレッド返信・`data/mailbox/memo-stock/` 退避（notes は書かない） | — | 社長（#memo） | [rules/modes/memo-triage.md](rules/modes/memo-triage.md)（0.3） |
| **memo-intake** | 夜バッチで memo-stock の当日メモを notes.html へまとめて清書＋#memo に要約1本 | `/memo-intake`（daily memo・23:00） | `data/mailbox/memo-stock/`（＋取りこぼし救済の new/） | `site/notes.html`（AI追記のみ）・#memo に要約投稿 | — | 社長（#memo・非同期） | [rules/modes/memo-intake.md](rules/modes/memo-intake.md)（0.4） |
| **Reviewer** | プロジェクトを俯瞰レビュー→改善提案 | `/reviewer-cycle` | `ai-loop/scope.md`・`exclusions.md` | `ai-loop/conversation.md`（AIはこれ1ファイルのみ） | 実装は Dev/社長 | Dev AI（非同期） | [rules/modes/reviewer.md](rules/modes/reviewer.md) |
| **hp-improve** | クライアントHPの診断→改善（単発） | `/hp-improve` | 対象URL・hp-audit・GSC/GA4 | `site/drafts/`・`site/clients/*/`（合意後） | 本番改変/送信は社長 | 社長 | [rules/modes/hp-improve.md](rules/modes/hp-improve.md)（0.4） |
| **hp-prospect（営業用単発）** | 見込み客HPを1回で解析し営業用レポート（クライアント提示用・です・ます調）を発行。受注後は hp-loop 登録へ卒業 | `/hp-prospect <URL>`（手動・単発。cron非搭載） | 対象URL・hp-audit・hp-shot・hp-serp（公開情報のみ・GETのみ）＋Codexクロスレビュー | `site/hp-analysis/prospects/<domain>/`（gitignore＝クライアント分析はgit外）・ハブに行追加 | 提示・送付は社長（外部送信・公開は不可） | 社長 | [rules/modes/hp-prospect.md](rules/modes/hp-prospect.md)（0.2） |
| **hp-loop**（マルチサイト） | HPを定期診断→提案→非同期会話。**サイト別に独立して回る** | `/hp-loop <site>`（+`/loop`・daily） | `data/hp-loop/config.md`・`sites/<site>.md`・`<site>/from-president.md`・hp-audit・GSC/GA4・`<site>/coverage.md` | `site/hp-analysis/<site>/{index,spec,archive}.html`（AIのみ・3層）・mailbox 配信（実装担当へ）・`data/hp-loop/cycles/<site>/` | 本番改変/送信は社長 | 社長＋サイト別実装担当（掲示板/mailbox `to: hp-loop-<site>` 経由） | [rules/modes/hp-loop.md](rules/modes/hp-loop.md)（0.18） |
| **hp-reply** | 社長コメントを from-president.md へ代筆転記 | `/hp-reply` | 社長コメント | `data/hp-loop/<site>/from-president.md`（例外的に書込可） | — | 社長 | [.claude/commands/hp-reply.md](.claude/commands/hp-reply.md) |
| **blog-loop**（マルチクライアント） | ブログ記事のコンテンツSEO診断→①既存改善 B ②新規テーマ＋構成 T を提案 | `/blog-loop <client>`（+daily・反応tick） | `data/blog-loop/config.md`・`clients/<client>.md`・`<client>/from-president.md`・GSC/GA4・記事HTML | `site/hp-analysis/<client>/blog/{index,spec,archive}.html`（AIのみ・3層）・mailbox 配信（執筆担当へ）・`drafts-log` | 本番改変/送信は社長 | 社長＋執筆/実装担当（mailbox `to: blog-loop-<client>`） | [rules/modes/blog-loop.md](rules/modes/blog-loop.md)（0.3） |
| **blog-write** | blog-loop の新規テーマ T に対応し**完成原稿ドラフト（本文まで）**を作成→WP下書き(draft)投稿 | `/blog-write <client>`（daily 05:30・強制専用） | blog-loop 掲示板の T／`from-president.md`／競合・既存記事（読取） | `site/drafts/blog/<client>/`・`drafts-log`・WP `status=draft`（合意・creds後） | **公開(publish)は人間**・WP書込は合意/creds後 | 執筆対象（人間レビュー） | [rules/modes/blog-write.md](rules/modes/blog-write.md)（0.2） |
| **blog-improve** | blog-loop の既存改善 B に対応。元記事は読むだけ・改善版を**下書き複製**で作成（本番反映は人間） | `/blog-improve <client>`（daily 06:00） | blog-loop 掲示板の B／元記事（`wp-draft.py get`・読取）／GSC | `site/drafts/blog/<client>/improve/`・`improve-log`・WP 改善版draft | **元の公開記事は不変**・公開は人間 | 執筆対象（人間レビュー） | [rules/modes/blog-improve.md](rules/modes/blog-improve.md)（0.1） |
| **Intake（取り込み）** | **走り書き・打ち合わせメモ・口頭報告を質問で補正しながら整理し、hana-tools と `site/` へ振り分けて登録**（入れる側） | `/intake`（**対話型・無人不可**） | 社長が渡す走り書き／`bin/hana-api.sh projects・search` | **hana-tools の ToDo・案件共有メモ（進行）**／`site/clients/*/`（議事録・経緯）／`site/drafts/`（登録できなかった分） | **登録案を提示して社長合意→実行**（hana-tools は共有システム） | 社長 | [rules/modes/intake.md](rules/modes/intake.md)（0.1） |
| **Comms（Chatwork蒸留）** | Chatwork新着を4分類（🔴自分ボール/🟢相手ボール/📌確定記録/✅完了→archive）で台帳化し掲示板で見える化 | `bin/comms-tick.sh`（2hおき 6-22時・**新着ゼロならclaude不起動**の純シェルガード→`daily comms`） | `data/comms/chatwork/raw/*.jsonl`（`chatwork-fetch.py poll` が2hおき自動蓄積・読取専用）・台帳 | `data/comms/chatwork/{ledger.md,archive.md}`（台帳が正）・`site/comms/index.html`（ビュー）＝**全て git外** | 外部送信なし（Slack/CW書込禁止）・ルール編集は社長 | 社長（掲示板閲覧・訂正） | [rules/modes/comms.md](rules/modes/comms.md)（0.3） |
| **Finance（経理）** | 財務データの取り込み検証・集計・経費棚卸し・仕訳案・財務の気づき起票（**登録・支払はしない＝提案と記録まで**） | `/finance`（手動）＋**サブエージェント委任**（Main/partner が Agent ツールで `finance` を起動＝`.claude/agents/finance.md`） | `data/financial/`（PL/BS・仕訳帳・カード明細・journal-rules）・`bin/finance-snapshot.py`・`bin/analyze-mf.py` | `data/financial/ledger.md`（**F-NNN 台帳が正・気づきは報告本文だけに残さない**）・`site/drafts/partner/monthly-cost-review.html`・`data/financial/generated/`（中間生成物・仕訳案）＝台帳/generated は git外。**reviews/ は partner 単独所有＝書かない** | MF登録・支払・外部送信は社長 | 社長・委任元（partner/Main） | [rules/modes/finance.md](rules/modes/finance.md)（0.1） |
| **Overseer（統括）** | システム全体の整合・健全性を見張り改善提案 | `/overseer`（+`/loop`・daily 01:00） | 本ファイル・各ルール・各掲示板・mailbox・git・Slack | `site/overseer/index.html`（AI追記・社長がWeb閲覧）・本ファイル保守（合意後） | ルール/本体改変は社長 | 社長 | [rules/modes/overseer.md](rules/modes/overseer.md)（1.3） |

> **マルチサイト/マルチクライアント**：hp-loop は6サイト（`ycom`＝はなさか自社／`yoshida`＝よしだ歯科／`fujisaka`＝藤阪ガス／`yokohawaii`＝ヨーコハワイ／`rally`＝全国スタンプラリー〔自社〕／`konjaku`＝今昔写語〔自社〕）が**各々独立・案件ごとの解析ペースで**回る（**2026-09-01 に日次→3日・2026-10-04 に3日→5日**。ペースの正は `data/hp-loop/config.md` の「解析ペース」表・判定は `bin/hp-loop-due.py`）。blog 系は現状 `ycom` のみ。登録表は各 config（`data/hp-loop/config.md`・`data/blog-loop/config.md`）が一次。
>
> **エージェントID（mailbox／Slack スレッド所有者）とトークン登録状況**：`president`（admin）・`hanasaka-main`（Slack既定受け先）・`overseer`・`hp-loop-ycom/yoshida/fujisaka`・`blog-loop-ycom`・実装担当 `web-hanasaka`・`yoshida-dev`・`fujisaka-dev`・`yokohawaii-dev` はトークン登録済。**`hp-loop-yokohawaii` は未登録（GSC/GA4 も蓄積待ち＝yokohawaii は配信・日報が制限付き）**。`blog-write-ycom`・`blog-improve-ycom` は daily 強制専用キー（mailbox受信なし・日報は `blog-loop-ycom` スレッドに相乗り）。`memo`（#memo 窓口）は **Slack投函＋filesystem 読み＝HTTP API 不経由のためトークン不要**。旧称 `hp-loop`（無印）トークンは後方互換で残存（孤児宛名の温床なので定点監視＝統括の健康シグナル）。

> **claude-rules/ はこのシステムの対象外。** 弊社がクライアント向けに使う汎用 Claude ルールの置き場であり、上記モード群とは別物（混同しない）。
> **複数プロジェクトで共有・コピーして使う汎用テンプレ**なので、編集時は**固有値（エージェントID・サイト名・URL・DB名等）を本文に焼き込まず、各プロジェクトの `project-config.md` に置いて参照させる**（例：hp-loop 連携の宛先は `hp-loop-<site>` とし、実値は project-config.md。`hp-loop-ycom` 等を直書きしない）。

---

## 無人ディスパッチャ（cron が回す単一入口 `bin/agent-tick.sh`）

無人運用は cron が `bin/agent-tick.sh` を叩き、宛先 mailbox の新着 or daily 強制で各モードを起動する（[[project_unattended-loop-cron]]）。生存確認＝`site/overseer/last-tick.txt`。

| 種別 | スケジュール（cron） | 起動 |
|------|--------------------|------|
| 反応tick（normal） | 短間隔（例 `*/2`） | `to:` 新着があるモードだけ：`chat`(hanasaka-main)／`memo-triage`(memo)／`overseer`／`hp-loop:<4サイト>`／`blog-loop:ycom` |
| daily overseer | `0 1 * * *` | `/overseer`（精密診断） |
| daily hp-loop | `0 2`(ycom)／`0 2:30`(yoshida)／`0 3`(fujisaka)／yokohawaii（蓄積待ち） | `/hp-loop <site>`（サイト別に強制起動） |
| daily blog | `0 5`(blog-loop)／`30 5`(blog-write)／`0 6`(blog-improve)・ycom | ブログ診断→新規記事下書き→既存改善下書き |
| daily memo | `0 23 * * *` | `/memo-intake`（#memo 当日分を notes.html へまとめ） |
| chatwork取得 | `0 6-22/2 * * *`（純Python・claude不使用） | `chatwork-fetch.py poll`（新着を raw へ差分蓄積） |
| daily comms | `10 6-22/2 * * *`（ガード経由） | `comms-tick.sh`＝新着rawが無ければ即終了／あれば `/comms`（蒸留→台帳→掲示板） |

> daily は取りこぼすと「毎日忘れず」の規律が崩れるためロックを最大60分待つ。normal は前回稼働中なら静かにスキップ（次tickで拾う）。crontab 追加・`settings.local.json` 許可は社長作業。

---

## ハンドオフ・トポロジ（誰がどのチャネルで非同期会話するか）

```
社長(Slack) ──fetch──▶ mailbox ──▶ chat / talk / partner / overseer / hp-loop-<site>（各々スレッド返信で会話）

  ＊会話と重い処理はレーンごと別（2026-08-19 社長決定）：
    相談ch(旧#partner)へ新規投稿 ─▶ talk（軽い器・毎分・別ロック）─調べる必要あり─▶ partner
    #report / 朝礼スレッドへ返信 ─▶ partner（重い器・daily 07:00）
    ＊fetch は agent-tick のメインロックの外＝重い解析が回っていても会話は届く

Memo / memo-triage ──(memo-stock)──▶ memo-intake ──(site/notes.html追記)──▶ マネジメント（後で運用反映）

Reviewer ⇄ Dev AI               … ai-loop/conversation.md（提案↔人判断↔実装）
hp-loop  ⇄ サイト別実装担当       … 掲示板 site/hp-analysis/<site>/ + from-president.md ＋ mailbox to:hp-loop-<site>（社長が橋渡し）
blog-loop ⇄ 執筆/実装担当(web-hanasaka) … 掲示板 hp-analysis/<client>/blog/ ＋ mailbox to:blog-loop-<client>（fact質問も blog-loop が集約）
blog-write/blog-improve → WP下書き（公開は人間）
マネジメント（縦）⇄ プロジェクト側 … hana-tools の ToDo（一次）＋ 社長橋渡し
talk → partner                    … 深掘りが要る相談の申し送り（mailbox local-send・talk は自分で調べない）
全拠点エージェント間              … mailbox（VPS API・Tailscale・hold/=社長承認ゲート／同一VPS内は local-send）

社長 = すべてのハブ。AIの提案は社長を介して相手へ渡り、報告は社長を介して戻る。
```

各「対話相手側ルール」（実装側の動き方）：HP は `claude-rules/website/rules/modes/hp-loop-dialogue.md`、mailbox 作法は同 `mailbox.md`。案件の縦（マネジメントの「1案件を縦に深く回す」節）に対応する相手側ルールは未整備（論点）。

---

## チャネル／一次情報の在処マップ

| チャネル | 実体 | 誰が書く | 性質 |
|---------|------|---------|------|
| 進行管理（案件タスク） | hana-tools API（`bin/hana-api.sh`） | 社長/システム（AI書込は合意後） | 一次台帳。site/に二重化しない |
| HP分析ループ会話 | `data/hp-loop/<site>/from-president.md`（社長）/ `site/hp-analysis/<site>/`（AI・3層） | 役割で分離 | 責務分離 |
| HP分析の判断state | `data/hp-loop/<site>/coverage.md`（カバレッジ台帳・判断のsource of truth） | hp-loop（AI） | 掲示板は報告ビュー／台帳が正 |
| ブログ分析ループ会話 | `data/blog-loop/<client>/from-president.md`（社長）/ `site/hp-analysis/<client>/blog/`（AI・3層） | 役割で分離 | 責務分離 |
| Reviewer会話 | `ai-loop/conversation.md` | Reviewer提案・人判断 | append中心 |
| 拠点横断メッセージ | `data/mailbox/{new,cur,hold}/`（API: `site/tools/mailbox/`） | 各エージェント（append-only） | hold/=社長ゲート。**登録窓口（有人セッション）の受信規律の核は CLAUDE.md の窓口の節・詳細は [rules/modes/mailbox.md](rules/modes/mailbox.md)**＝窓口ごとに写さない（2026-10-04 v0.5） |
| 日常メモ窓口 | Slack **#memo**（`SLACK_MEMO_CHANNEL_ID`）→ `to: memo` → `data/mailbox/memo-stock/` → `site/notes.html` | 社長(Slack)／memo-triage退避／memo-intake清書 | 2層（日中triage・夜intake） |
| 相談窓口 | Slack **相談ch**（`SLACK_TALK_CHANNEL_ID`／未設定なら旧 `SLACK_PARTNER_CHANNEL_ID`）→ 新規投稿は `to: talk` → `bin/talk-tick.sh`（毎分・別ロック） | 社長(Slack)／talk が返信 | **スレッド＝claudeセッション**（`--resume`）＝会話が続く。過去の朝礼スレッドへの返信は threads.json の持ち主に従い partner に届く |
| レポート窓口 | Slack **#report**（`SLACK_REPORT_CHANNEL_ID`）→ `to: partner` → daily 07:00 の `/partner` | partner（投稿）／社長（返信・追加情報） | 日次・将来の週次/月次も同じ場所。2026-08-19 に会話（相談ch）と分離＝#partner が朝礼に占領され相談の場が無くなっていたため |
| 社長⇄エージェント（Slack双方向） | Slack専用チャンネル ⇄ `bin/slack-poll.py`（fetch/post/reply）⇄ mailbox。`data/slack/last-seen.json`・`threads.json` で既読/追跡管理 | 社長(Slack)／エージェント(reply) | ループが各回 fetch。返信は元スレッドへ |
| メモ（横断/案件） | `site/notes.html` / `site/clients/*/memo.html` | Memo/memo-intake（追記のみ） | 履歴消さない |
| 統括所見 | `site/overseer/index.html`（統括レポート掲示板・Web閲覧） | Overseer（追記） | append・reviewer型 |

---

## ツール群（bin/・実行時は読み取り専用が原則）

| ツール | 用途 | 区分 |
|--------|------|------|
| `agent-tick.sh` | 無人運用の単一ディスパッチャ（cron が回す・宛先mailbox/daily で各モード起動） | 起動制御（読取＋claude -p 起動） |
| `hana-api.sh` | hana-tools 連携（todos/projects/notes/clients/chatwork/outsources） | 読取✅／書込(create/update/chatwork)は社長合意 |
| `gsc-fetch.py` | Search Console 実データ取得（BigQuery・`--dataset` 必須） | 読取専用（T-006） |
| `ga4-fetch.py` | GA4 実データ取得（BigQuery・流入/CV） | 読取専用（T-007） |
| `hp-audit.sh` | オンページSEO監査（HTTP GET） | 読取専用（T-001） |
| `hp-shot.sh` | ヘッドレスChromeでPC/SP×fold/full のPNG取得（ビジュアル評価） | 読取専用（T-008・出力はgitignore） |
| `hp-serp.sh` / `hp-compete.py` | 競合トピック発掘（Yahoo検索）／競合対比 | 読取専用（T-011／T-010） |
| `hp-diff.py` | サイクル間の差分（効果検証・変化検知） | 読取専用（T-009） |
| `wp-draft.py` | WordPress 下書き(draft)の get/post/update/check（blog-write/improve 用・公開はしない） | 外部書込（draft限定・creds/合意後） |
| `check-ssl.sh` | SSL有効期限チェック | 読取専用 |
| `chatwork-fetch.py` | Chatwork 新着の差分取得（poll/tasks/rooms・2hおき 6-22時 cron）→ `data/comms/chatwork/raw/` | 読取専用（T-023・出力はgit外） |
| `comms-tick.sh` | Comms 蒸留の起動ガード（新着rawゼロなら claude 不起動→あれば `daily comms` へ委譲） | 起動制御（純シェル） |
| `mailbox.sh` | 拠点横断メールボックス client（inbox/send/done／同一VPSは local-send） | 内部書込（hold/で社長ゲート） |
| `slack.sh` | Slack Incoming Webhook 送信 | **外部送信**（automation.md準拠） |
| `slack-poll.py` | 社長Slackの双方向（fetch=新着→mailbox／post・reply=投稿・返信／stock・done・untrack=メモ運用） | 読取＋社長チャンネルへの内部報告。last-seenで新着だけ |
| `slack-listen.py` | Slack即時受信（Socket Mode常駐）。当面停止・将来の即時反応用に温存 | 読取（イベント受信）→mailbox投函 |
| `build-ai-index.py` | AI-INDEX.md 再生成 | 生成 |
| `build-recurring-revenue.py` / `build-skills.py` / `analyze-*.py` | 財務・案件・スキル集計 | data/ 入出力 |

詳細は [bin/README.md](bin/README.md)。ツール台帳（T-NNN）は `data/hp-loop/tools-log.md`。

---

## 統括者が見る「健康シグナル」候補（次段で健康チェック化する種）

保存せず**都度生成**で見る対象。スクリプト化（`bin/system-health.sh` 等・読み取り専用）は次段階。

- **版ズレ**：ルールが参照するパス/コマンドが実体とズレていないか。SYSTEM.md の版表と各ルールの実 version が一致するか。**共通部の流用整合**（hp-loop↔hp-improve、blog-*↔hp-improve/hp-loop が再記述でなく参照で繋がっているか）。
- **滞り**：各掲示板/会話に未回答 `Q-NNN`・未処理提案・期日超過 ToDo・mailbox の `new/`/`hold/` 滞留がないか。
- **往復切れ（宛名ドリフト）**：実装担当→ループの報告が**旧称 `to: hp-loop`（無印）等で孤児化**していないか（new/ に他サイト宛として滞留）。＝再発しやすい定点監視項目。
- **未完の型**：mailbox スライス3（approve）未実装、`hp-loop-yokohawaii` トークン/GSC 蓄積待ち 等、設計途中の宿題。
  ★ここに3ヶ月 載り続けた `/task-partner` コマンド未作成は、**2026-09-25 社長ご決定で「作る」でなく「畳む」で決着**した（マネジメントへ吸収）。
  **「未完」として毎サイクル報告し続けるものは、作るか畳むかを決める**＝起動口の無い器は誰も使わない。
- **地図ドリフト**：稼働モード/サイト/エージェントが SYSTEM.md に載っているか（`grep <新モード名> SYSTEM.md`＝0件で検出）。
- **相互リンク切れ／二重台帳化**：ハブ（hp-analysis）・案件記録・ルール間のリンク整合、一次情報源が複数化していないか。

---

## この地図の保守責任

モードの**追加・廃止・version 更新・一次情報源やチャネルの変更**が起きたら、**このファイルを同時に直す**（統括者の責務）。本体変更とドキュメント反映を分離しすぎてズレるのを防ぐため、構造が変わったら即・社長合意のうえ更新する。

---

## 変更履歴
| version | 日付 | 内容 |
|---------|------|------|
| 0.6 | 2026-09-14 | **「Main」を窓口「マネジメント」へ改名し、窓口＝セッションを地図に反映**（triage 依頼・社長ご承認）。「Main」は窓口ではなく CLAUDE.md が全セッションに載せる既定ルールで、役割がマネジメント（日々のタスク）と triage（全窓口のトップ）に分かれた後も手順だけが全セッションに載り、**2回の実害**（09-11 ルール専用セッションが手順を持ち込み／09-13 triage とマネジメントが同じ受信箱を取り合い）を出した。①モード表の Main 行→マネジメント（`rules/modes/management.md` 0.2）②受信箱の身元＝セッションID→窓口の対応表（`config/session-desks.json`・`bin/session-desk.py`・commit 3ffbd5e）③CLAUDE.md の着火を「`python3 bin/session-desk.py whoami` → 出た窓口のルール」へ ④他モードに残る「Main」表記を意味で振り分けて追随（お伺い・タスク＝マネジメント／実装＝開発／判断＝`/triage`。memo・memo-triage・memo-intake・finance・comms・board と各コマンド＝**表記の追随のみ**で各ファイルの版は据え置き・過去の変更履歴の行は歴史として残す） |
| 0.5 | 2026-09-06 | **board（経営会議）モードを新設し地図の最上層へ追加（社長ご指示）**＝「経営判断や会社運営など総括的なやり取りをするためのエージェント。partner よりもっと上の層」。契機＝**モード19本が全部「日」か「案件」の単位**で、「月〜四半期 × 会社の方向」を持つ器が無かった。partner は「経営横断・能動・頂点」と定義されているのに 2026-09-06 の今日の一手は「ある外注先へ1行送る（3分）」＝**毎朝という締切がある器は日次で完結する話しか出せない**。沈まないための設計は2点のみ＝**定時実行しない・実行を持たない**。実装＝`data/board/decisions.md`（決定台帳・7列固定・見直し期日と降ろし先が必須）＋`bin/board-brief.py`（現在地を機械で出す・exit 0/1/2・ToDo 完了照会は JST 換算）＋`bin/test-board-brief.sh`（33項目）。**降ろし先は「社長が別ウィンドウで Main を立て『board の D-00N を読んで』」**＝新しい配管を作らない。`goals.html` を問い直せる唯一のモードとし、partner が毎朝それを見るので**上下は既存の結線で繋がる** |
| 0.4 | 2026-08-21 | **talk（相談窓口）と partner（経営パートナー）をモード表へ追加（社長ご指示）**。⚠️ **partner は毎朝7:00に走っているのに、これまで地図に一度も載っていなかった**（＝統括の点検・改善提案から漏れていた）。talk 追加のために表を開いて初めて気づいた。あわせて①ハンドオフ図に「会話と重い処理はレーンごと別」を明記（相談ch新規投稿→talk／#report・朝礼スレッド返信→partner／fetch はメインロックの外＝重い解析中でも会話は届く）②チャネル表に相談ch・#report を追加。**未反映の既知の漏れ**＝`/do`（振り分け窓口）と `/intake` の一部は別エージェントが整備中のため本版では触っていない。 |
| 0.1 | 2026-06-18 | 初版。モード地図・ハンドオフトポロジ・チャネル/一次情報マップ・ツール一覧・健康シグナル候補・保守責任を定義 |
| 0.3 | 2026-07-28 | **Finance（経理）モード追加（社長合意・同日）**＝`/finance`＋サブエージェント委任（`.claude/agents/finance.md`・本システム初のサブエージェント型）。台帳 `data/financial/ledger.md`（F-NNN・git外）新設。partner との棲み分け＝数字の整備・検証=finance／経営判断への翻訳・督促=partner。報告は4部構成（結論/根拠/🔍気づき/記録）＝サブエージェントの見聞をメインへ確実に伝える設計 |
| 0.2 | 2026-06-26 | **O-008 反映（社長承認）＝地図を実態に同期**。①新モード追加：chat・memo-triage(0.3)・memo-intake(0.4)・blog-loop(0.1)・blog-write(0.1)・blog-improve(0.1)。②版ズレ修正：hp-loop 0.1→**0.5（マルチサイト4サイト ycom/yoshida/fujisaka/yokohawaii）**・overseer 0.1→0.2。③無人ディスパッチャ（agent-tick.sh）と cron スケジュール節を新設。④エージェントID/トークン登録状況・旧称hp-loop孤児の定点監視を明記。⑤ツール群に ga4-fetch/hp-shot/hp-serp/hp-compete/hp-diff/wp-draft/agent-tick を追加。⑥チャネルマップに coverage台帳・ブログ会話・#memo 2層を追加。⑦健康シグナルに往復切れ・地図ドリフト・流用整合を追加 |
