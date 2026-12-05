# カイゼン台帳：判断待ちの索引（生成物・手で書かない）

`python3 bin/kaizen.py index --rebuild` が原文から作る。**1行＝1件・未採否の全件**（絞り込まない）。
経緯（原文）は `python3 bin/kaizen.py show K-NNN` で全文が出る。要約し直さず見出しをそのまま載せる。

| ID | 日付 | レーン | 見出し（原文のまま） | 🙋 | 原文の在処 | 照合 |
|---|---|---|---|---|---|---|
| K-513 | 2026-08-10 | blog-loop:ycom | （blog-loop ycom・2026-08-10 Cycle 061）｜🙋要・社長判断＝許可リストの「bash 前置」ギャップを当ループでも同日再現（K-511・rally と同型／[[reference_allo | 🙋 | data/hp-improve/kaizen/2026-08.md:17 | 6d33de521081 |
| K-515 | 2026-08-10 | partner | （partner・2026-08-10 Cycle 136 夜tick）｜社長の「どちらが効率いい？」は、8/4 の A-057② と<u>同じ問いの2回目</u>だった＝答えは既に測ってあったのに、私はそれを社長が使 | 🙋 | data/hp-improve/kaizen/2026-08.md:20 | acd7fccac2af |
| K-553 | 2026-08-17 | overseer | （overseer・2026-08-17 Cycle 063）｜**「✅クローズ」は数値が閾値内に戻ったことでなく、閾値内に留まる仕組みが入ったことで判定する** | 🙋 | data/hp-improve/kaizen/2026-08.md:38 | fea22773c171 |
| K-525 | 2026-08-12 | partner | （partner・2026-08-12 Cycle 138）｜🙋要・社長判断＝**無人ループは「器を全部更新してから配達する」順序だと、時間切れで<u>成果物が1件も届かない</u>**（C137 が実例） | 🙋 | data/hp-improve/kaizen/2026-08.md:43 | 6df6b036981d |
| K-528c | 2026-08-14 | partner | （partner・2026-08-14 Cycle 140）｜🙋要・社長判断＝**器のトリップワイヤ「70KB」が10進/1024換算で解釈が割れる** | 🙋 | data/hp-improve/kaizen/2026-08.md:48 | 1981e83ba8cc |
| K-534 | 2026-08-15 | blog-loop:ycom | （blog-loop ycom・2026-08-15 Cycle 066）｜🙋要・社長判断＝**「1分でできる小さな作業」を毎日積み上げる出し方は、2週間で1件も動かなかった** | 🙋 | data/hp-improve/kaizen/2026-08.md:54 | 5464dbd8c80f |
| K-550 | 2026-08-16 | partner | （partner・2026-08-16 Cycle 142）｜**同じ相手の別件は、片方が壊れた瞬間にもう片方の期日を道連れにする＝「相手で束ねる」の第2形** | 🙋 | data/hp-improve/kaizen/2026-08.md:131 | 255c4436a18f |
| K-563 | 2026-08-17 | blog-write:ycom | （blog-write ycom・2026-08-17）｜**同じルールファイルの中に「保留」と「毎サイクル実行」が同居していると、安全側の記述が勝ち続けて 46日間 何も起きない — 段階導入の表は"卒業した Pha | 🙋 | data/hp-improve/kaizen/2026-08.md:241 | 3ebb8c3d4ac6 |
| K-564 | 2026-08-17 | blog-improve:ycom | （blog-improve ycom・2026-08-17）｜**「人間の1アクション」を解除条件にしたゲートは、期限も再判定もなければ待機列を静かに凍らせる — K-563 と同型の"安全側が勝ち続ける"構造** | 🙋 | data/hp-improve/kaizen/2026-08.md:248 | c8e483d25e7d |
| K-584 | 2026-08-20 | overseer | （overseer・2026-08-20）他エージェントからの起票は「転記」でなく「裏取り＋副作用潰し＋一段深掘り」までが受理 | 🙋 | data/hp-improve/kaizen/2026-08.md:353 | 6a013ec98f01 |
| K-589 | 2026-08-21 | partner | （partner・2026-08-21 Cycle 146）｜**「横ばい」と3週間書き続けた指標が、悪化に転じてから初めて打ち手の話になった** | 🙋 | data/hp-improve/kaizen/2026-08.md:393 | 575e6ecfdafd |
| K-590 | 2026-08-21 | partner | （partner・2026-08-21 Cycle 146）｜**朝礼が1日まるごと未配達だったのに、翌朝まで誰も気づかなかった（「完成と配達は別」の2例目）** | 🙋 | data/hp-improve/kaizen/2026-08.md:400 | 3dbc733afded |
| K-594 | 2026-08-21 | partner | （partner・2026-08-21 Cycle 147）｜**器の閾値は「追記の前に退避」だけでは足りない（追記量を先に見積もる）** | 🙋 | data/hp-improve/kaizen/2026-08.md:415 | 76306d62d58f |
| K-595b | 2026-08-23 | blog-loop:ycom | （blog-loop-ycom・2026-08-23）｜締切のある実行では「連絡」を最後に置かない | 🙋 | data/hp-improve/kaizen/2026-08.md:439 | cce66882e23e |
| K-611 | 2026-08-24 | partner | 🙋要・社長判断 — 朝礼の未配達が3例目＝K-525（Step 5→6 の順の入れ替え）は実データで裏づけ済み（partner 2026-08-24 Cycle 151） | 🙋 | data/hp-improve/kaizen/2026-08.md:467 | 8b2b313fe55c |
| K-602c | 2026-08-25 | partner | （partner・2026-08-25 Cycle 156）🙋要・社長判断｜台帳の"床"が2サイクル連続で閾値に戻らない | 🙋 | data/hp-improve/kaizen/2026-08.md:473 | 5f88fece1e30 |
| K-610b | 2026-08-26 | partner | （partner・2026-08-26 Cycle 158）社長の仮説が**言葉の線引き**でできているとき、諫言は「その線は間違い」でなく<u>「効いている線は別のここ」</u>と<b>引き直す</b> | 🙋 | data/hp-improve/kaizen/2026-08.md:480 | b1042ed53af4 |
| K-615b | 2026-08-26 | partner | （partner・2026-08-26 Cycle 159）🙋要・社長判断＝Shift-JIS の財務CSVを<u>正しく読む手段が無い</u>（文字化けで勘定科目名が確定できない） | 🙋 | data/hp-improve/kaizen/2026-08.md:487 | 190c7c7c5403 |
| K-617 | 2026-08-26 | partner | 🙋要・社長判断 — 「自動化してほしい」の依頼は、着手前に<u>物理的に不可能な部分</u>をコードで切り分ける（partner 2026-08-26 Cycle 160） | 🙋 | data/hp-improve/kaizen/2026-08.md:492 | bfb62f69c859 |
| K-624 | 2026-08-27 | blog-loop:ycom | 🙋要・社長判断 — 掲示板が 80KB を割れないのは怠慢ではなく**ルール同士の衝突**。3日続いたら解き方を出す（blog-loop-ycom 2026-08-27 Cycle 077） | 🙋 | data/hp-improve/kaizen/2026-08.md:498 | 62d1d951c6df |
| K-629 | 2026-08-28 | WIP | 🙋要・社長判断 — 在庫上限（WIP）の機械チェックが**許可リストに無く流せない**＝ルール v0.20 の要（宣言でなく終了コード）が全レーンで機能していない（hp-loop-rally・2026-08-28 C | 🙋 | data/hp-improve/kaizen/2026-08.md:519 | 70dc54db4983 |
| K-637 | 2026-08-28 | partner | 🙋要・社長判断｜K番号の採番が衝突したままで、この行自体が安全に採番できていない（partner 2026-08-28 Cycle 162） | 🙋 | data/hp-improve/kaizen/2026-08.md:549 | fe79ecddadf9 |
| K-649 | 2026-08-30 | WIP | 🙋要・社長判断｜在庫上限（WIP）が**未回答の質問を1件も数えていない**＝「未決着のすべてを数える」という v0.21 の決定と実装がズレている（hp-loop-yoshida 2026-08-30 Cycle | 🙋 | data/hp-improve/kaizen/2026-08.md:567 | efae56bb9a22 |
| K-653 | 2026-08-30 | partner | （partner・2026-08-30 Cycle 164）🙋要・社長判断｜器の閾値は「退避量の上限」を実測してから決める | 🙋 | data/hp-improve/kaizen/2026-08.md:576 | 5bd557312b0a |
| K-654 | 2026-08-31 | overseer | 「今の⚠️」しか見ない監視は、✅に戻った項目が再び壊れたことを検知できない（overseer・2026-08-31） | 🙋 | data/hp-improve/kaizen/2026-08.md:589 | 60baea08a1ee |
| K-662 | 2026-08-31 | partner | 新しい規律で古い規律を上書きしてしまい、3日連続で一手が空振りした（partner・2026-08-31 Cycle 165） | 🙋 | data/hp-improve/kaizen/2026-08.md:602 | 2d7f96d91908 |
| K-768 | 2026-09-11 | overseer | （overseer・2026-09-11 Cycle 077）｜他エージェントからの起票を受理するとき、**掲示板の既存カードと突き合わせる手順が無い**＝同じ事象に2つ目の番号を振りかける経路が開いている | 🙋 | data/hp-improve/kaizen/2026-09.md:3 | a03c68b81074 |
| K-664 | 2026-09-01 | overseer | 軽い巡回で新しい綻びを安価に見つける定石＝「状態ファイルと、それを写しているビューの mtime を突き合わせる」（overseer・2026-09-01 Cycle 072） | 🙋 | data/hp-improve/kaizen/2026-09.md:9 | ed1972e5bd4b |
| K-673 | 2026-09-01 | partner | （partner・2026-09-01 Cycle 167）「誰が抜けると何が止まるか」が機械で出せない | 🙋 | data/hp-improve/kaizen/2026-09.md:32 | ef04aaa1b7d5 |
| K-678 | 2026-09-01 | partner | 器の閾値超過をお伺いにするな＝先に「残っている行は誰待ちか」を数える。 | 🙋 | data/hp-improve/kaizen/2026-09.md:47 | 80ac9af0955d |
| K-681 | 2026-09-01 | partner | 「受注済みだが ToDo にも会話台帳にも無い案件」は、どちらの入口からも検出できない — 静かに止まる。 | 🙋 | data/hp-improve/kaizen/2026-09.md:71 | a73e91c327de |
| K-688 | 2026-09-02 | blog-loop:ycom | （2026-09-02・blog-loop-ycom / Cycle 083）社長への質問は、出したあとで「自分で解けないか」を定期的に洗い直す | 🙋 | data/hp-improve/kaizen/2026-09.md:141 | 49b6af6afa58 |
| K-689 | 2026-09-03 | blog-loop:ycom | （2026-09-03・blog-loop-ycom / Cycle 084）順位の変化を語るときは、同一窓の前後半だけで済ませない — 比較窓が短いと「窓の中にある出来事」に原因を引き寄せてしまう | 🙋 | data/hp-improve/kaizen/2026-09.md:155 | 292d8bcde309 |
| K-692 | 2026-09-02 | partner | （partner・2026-09-02 Cycle 170）hana-tools の期日は UTC で返る＝そのまま読むと1日早くずれる | 🙋 | data/hp-improve/kaizen/2026-09.md:201 | 25fd9e4290bb |
| K-701 | 2026-09-03 | partner | （partner Cycle 171・2026-09-03）— 「これが残された唯一の場です」と朝礼に書いても、その場では何も起きない。書くべきなのは判定ではなく、貼る1行 | 🙋 | data/hp-improve/kaizen/2026-09.md:281 | e56aeae6f7be |
| K-702 | 2026-09-03 | partner | （partner Cycle 171・2026-09-03）— 器のローテが「作業として正しく」回っているのに、閾値から遠ざかっている。3サイクル連続で退避量より起票量が多い | 🙋 | data/hp-improve/kaizen/2026-09.md:288 | 21eb816b4819 |
| K-721 | 2026-09-05 | blog-loop:ycom | （blog-loop ycom Cycle 086・2026-09-05）— 「本文に案内が無い」と書く前に、テンプレ由来と本文由来のリンクを機械で分ける（同型の取り違えが2度目） | 🙋 | data/hp-improve/kaizen/2026-09.md:319 | 92cd921b19d6 |
| K-partner-736 | 2026-09-06 | partner | 「送るだけに固めた」下ごしらえは、<u>固めた瞬間から中身が更新されなくなる</u>＝再掲する日は文面の「事実の主張」だけを台帳と突き合わせる | 🙋 | data/hp-improve/kaizen/2026-09.md:422 | a8398baa2038 |
| K-742 | 2026-09-07 | overseer | （overseer・2026-09-07 Cycle 075）🙋要・社長判断 — 「読むと決めた」だけでは届かない。起こされる経路が無い器は、週1の cron 分しか目を覚まさない | 🙋 | data/hp-improve/kaizen/2026-09.md:516 | 387f57cf4c67 |
| K-752 | 2026-09-07 | blog-write:ycom | （blog-write ycom・2026-09-07）「レビュー用の印」は、置き場所を1つ間違えると本番の文章になる — 見えるか見えないかを目で判定しない | 🙋 | data/hp-improve/kaizen/2026-09.md:523 | 605c8981d25c |
| K-753 | 2026-09-07 | blog-improve:ycom | （blog-improve ycom・2026-09-07）「本文に入っているから流用できる」は、描画後の画面だけを見て言ってはいけない — 出どころ（post content か、仕組み側か）まで確かめる | 🙋 | data/hp-improve/kaizen/2026-09.md:536 | 03957af7aa45 |
| K-partner-740 | 2026-09-07 | partner | （2026-09-07 partner Cycle 175）「明日は空いている」を一手を倒す根拠にしない | 🙋 | data/hp-improve/kaizen/2026-09.md:564 | 065e7fc5223a |
| K-partner-741 | 2026-09-07 | partner | （2026-09-07 partner Cycle 175）ローテの純減がゼロになった＝器の規律は「増やさない」ことしかできていない | 🙋 | data/hp-improve/kaizen/2026-09.md:572 | ee6a7a31eab4 |
| K-756 | 2026-09-07 | partner | **観察**：4日 追いかけた一手（P-083 樋口様へ1行）が、**「未達」ではなく「不要」で終わった**。社長は 9/4 の時点で外注しないと決めておられ、その決定が partner に届いたのは **9/7 16:20（3日後）**。その3日間、私は毎朝きちんと実測（room `312621303` に発言ゼロ）を取り、「なぜ出ないか」の仮説（月曜の予定が埋まる／催促に劣化する／置き場所を変える）を練り直し続けていた。**「動いていない」ことは正しく測れていたが、仮説の候補に「もう要らない」が1つも入っていなかった。 | 🙋 | data/hp-improve/kaizen/2026-09.md:580 | 3346999ff81d |
| K-761 | 2026-09-08 | blog-loop:ycom | （2026-09-08・blog-loop-ycom Cycle 089）実需の判定を「記事側の語」だけで行っていた ― 受け皿ページ側を見れば8週間 早く分かった | 🙋 | data/hp-improve/kaizen/2026-09.md:673 | ffa5e440a36b |
| K-762 | 2026-09-08 | blog-loop:ycom | （2026-09-08・blog-loop-ycom Cycle 089）許可リストに無いツールの代わりを「対照実験」で作る | 🙋 | data/hp-improve/kaizen/2026-09.md:687 | b7c5dbc22dfc |
| K-766b | 2026-09-09 | partner | （partner / Cycle 177・2026-09-09）🙋要・社長判断 — 見えない経路がある以上、「未着手かどうか」に賭けない一手を選ぶ | 🙋 | data/hp-improve/kaizen/2026-09.md:880 | 70dd15f19043 |
| K-782 | 2026-09-10 | blog-loop:ycom | （blog-loop ycom Cycle 091・2026-09-10）🙋要・社長判断　掲示板（spec）に確定を書いても、**毎サイクル冒頭で読む正本（ルール本体）が古いまま**なら、誤った前提から毎朝 出発する | 🙋 | data/hp-improve/kaizen/2026-09.md:951 | 96a3f0119e7e |
| K-partner-702 | 2026-09-10 | partner | （2026-09-10 partner Cycle 178）数え方が確立していない指標は、前回と同じ名前で出さない | 🙋 | data/hp-improve/kaizen/2026-09.md:998 | 1516850b0ef1 |
| K-804 | 2026-09-13 | blog-loop:ycom | （blog-loop ycom Cycle 093・2026-09-13）K-803 の2例目＋「提案を積む前に、同型の稼働中施策の結果を先に見る」 | 🙋 | data/hp-improve/kaizen/2026-09.md:1268 | 2a1a8ceea1f9 |
| K-806 | 2026-09-13 | partner | （partner Cycle 181・2026-09-13）先方が置いた日付は「⚠️滞り」欄に置くと7日間 誰も拾わない | 🙋 | data/hp-improve/kaizen/2026-09.md:1291 | dc6d0ac452aa |
| K-812 | 2026-09-14 | partner | （partner Cycle 182・2026-09-14）無人の partner では `todo-brief.py outside`・`calendar-fetch.py show`・絶対パスの `hana-api.s | 🙋 | data/hp-improve/kaizen/2026-09.md:1333 | 97f72a2d8077 |
| K-partner-743 | 2026-09-15 | partner | **CLAUDE.md の「会話の最初に1回 `python3 bin/session-desk.py whoami`」が、cron 起動の /partner では許可リストに無く実行できない**（本サイクルで承認要求になり不実行）。本サイクルは「/partner で起動された＝partner の器」として続行した。**選択肢＝【a】`Bash(python3 bin/session-desk.py whoami)` を allow に1行足す（読み取り専用）／【b】無人の定時モード（cron）は whoami を免除と CLAUDE.md に明記**。どちらも設定・ルールの変更＝社長のご承認が要る。あわせて、無人の書き込みは `/tmp` へのリダイレクトも拒否される（作業ファイルはプロジェクト内に置く必要がある）。 | 🙋 | data/hp-improve/kaizen/2026-09.md:1386 | a935a0e95539 |
| K-821 | 2026-09-16 | web-hanasaka | 🙋要・社長判断 「開発側の作業待ち」と書く前に、実装担当が受信箱を取りに来ているかを見る（web-hanasaka は 09-04 以降13通未取得＝10サイクル気づかず）（hp-loop:ycom・2026-09- | 🙋 | data/hp-improve/kaizen/2026-09.md:1397 | e527dea6c7a8 |
| K-827 | 2026-09-16 | partner | 予定×用件の突合に、対面予定のクライアントの解析掲示板（本番反映の停滞・未回答Q）を含める（partner・2026-09-16） | 🙋 | data/hp-improve/kaizen/2026-09.md:1437 | ada46c1b49be |
| K-832 | 2026-09-17 | partner | 無人の partner で hana-api.sh todos が承認要になり ToDo 件数・期日が取れなかった（partner・2026-09-17） | 🙋 | data/hp-improve/kaizen/2026-09.md:1469 | 7cc1cd4aa89d |
| K-835 | 2026-09-18 | partner | 対策の一覧を書いたら、その下に「真因に効くのはどれか」を1行書く（無ければ「無い」と書く）（partner・2026-09-18） | 🙋 | data/hp-improve/kaizen/2026-09.md:1501 | db64308fc87b |
| K-840 | 2026-09-19 | partner | 🙋要・社長判断 partner 無人実行で hana-api todos 読み取りが3サイクル連続で承認要＝件数・期日が出せない（partner・2026-09-19） | 🙋 | data/hp-improve/kaizen/2026-09.md:1542 | c1b5bdf69caa |
| K-844 | 2026-09-20 | partner | 台帳の 70KB トリップワイヤと「未完了は本体に残す」規律が両立していない（13サイクル連続超過）（partner・2026-09-20） | 🙋 | data/hp-improve/kaizen/2026-09.md:1566 | 3551e2fa478c |
| K-847 | 2026-09-21 | overseer | 報告の「静か＝故障」を、道具が成功時に何を書く設計かで裏取りしてから受ける（overseer・2026-09-21） | 🙋 | data/hp-improve/kaizen/2026-09.md:1635 | 922d4cf51492 |
| K-855 | 2026-09-21 | partner | 🙋要・社長判断 社長が「器の問題にするな」と仰った論点を18日間 朝礼に出し続けていた＝ご指示の撤回条件を行に持つ（partner・2026-09-21） | 🙋 | data/hp-improve/kaizen/2026-09.md:1781 | 1ff9027905bb |
| K-860 | 2026-09-22 | partner | partner Step 0 に board 決定台帳（decisions.md）の差分確認が無い＝決定が翌朝に効かない（partner・2026-09-22） | 🙋 | data/hp-improve/kaizen/2026-09.md:1825 | 66865b441d6f |
| K-888 | 2026-09-27 | dev | 関数名の潰し（shadowing）の静的検査を bin/*.py 全体へ広げる（dev・2026-09-27） |  | data/hp-improve/kaizen/2026-09.md:2021 | f8b6279dfb40 |
| K-890 | 2026-09-27 | dev | mailbox の「処理した時刻」を記録する（cur/ の ctime 推定をやめる）（dev・2026-09-27） |  | data/hp-improve/kaizen/2026-09.md:2042 | 3425bf35dca4 |
| K-891 | 2026-09-27 | dev | kaizen list に 🙋 の件数・割合・👉動くもの欠落数を持たせる（規律 v0.5 §7 を道具で支える）（dev・2026-09-27） | 🙋 | data/hp-improve/kaizen/2026-09.md:2056 | 8a56161aa8bb |
| K-893 | 2026-09-27 | dev | 「その指示を処理した」証跡を所有側に持たせる（規律 v0.5 §3 の条件2を機械で確かめられる形に）（dev・2026-09-27） |  | data/hp-improve/kaizen/2026-09.md:2074 | 338058233f2b |
| K-902 | 2026-09-29 | blog-loop | blog-loop: 未診断記事の突き合わせ（GSC×掲示板言及数）を読み取り専用の道具にし許可リストへ（K-896 の続き・今日は手作業で代替）（blog-loop・2026-09-29） | 🙋 | data/hp-improve/kaizen/2026-09.md:2147 | cc37885bea00 |
| K-912 | 2026-10-01 | partner | partner Step 0 の calendar-fetch.py show が許可リストで拒否された（events.json 直読みで代替）（partner・2026-10-01） | 🙋 | data/hp-improve/kaizen/2026-10.md:31 | 0a3e43a1a961 |
| K-921 | 2026-10-03 | dev | ローテの一時ファイルは作業ディレクトリ内に置く（/dev/shm は不許可で空振りする）（partner・2026-10-03） |  | data/hp-improve/kaizen/2026-10.md:93 | 7eed5ffb9cad |
| K-925 | 2026-10-04 | curl | S&P: 全体クリックが動いたら先に指名語の順位とCTRを見る／無人起動で sed -i・curl 単体・session-desk whoami が通らず台帳ローテを Edit で代替（hp-loop:shigato | 🙋 | data/hp-improve/kaizen/2026-10.md:119 | 044aa1a45267 |
| K-926 | 2026-10-04 | local-send | 🙋要・社長判断 partner は mailbox で受け取れるが返せない（local-send の送信者名簿に無い）／D-027 を「積まない」とだけ読み「集めて出す」を作らなかった（partner・2026-10 | 🙋 | data/hp-improve/kaizen/2026-10.md:125 | 52202f7f7a87 |
| K-927 | 2026-10-04 | dev | 窓口のルールの「起動時にこの順」が CLAUDE.md の共通初動を上書きして見える（受信箱が各窓口の手順に現れない）（dev・2026-10-04） |  | data/hp-improve/kaizen/2026-10.md:130 | b5141dddefef |
| K-928 | 2026-10-04 | dev | work 窓口が受信手順を2箇所に持ち、どちらにも local-done が無い（読む手順はあるが処理済みにする手順が無い）（dev・2026-10-04） |  | data/hp-improve/kaizen/2026-10.md:147 | 943c3b2159cc |
| K-940 | 2026-10-05 | dev | /commit-pipeline ステップ3 の差分確認コマンドが作業ツリー比較＝同居環境で他エージェントの未コミット分を拾う（dev・2026-10-05） |  | data/hp-improve/kaizen/2026-10.md:268 | e12d7b7da44f |
| K-941 | 2026-10-05 | dev | gsc-fetch.py の queries モードが url_impression を集計＝Search Console 画面と表示回数が大きくずれる（dev・2026-10-05） |  | data/hp-improve/kaizen/2026-10.md:299 | 5b2190df9786 |
| K-952 | 2026-10-07 | dev | test-all が数えられないサマリ書式が5スイートに増えた（306項目が合計から漏れている）（dev・2026-10-07） |  | data/hp-improve/kaizen/2026-10.md:401 | edfd3ec1a9d3 |
| K-953 | 2026-10-07 | work | 回帰スイート3本が赤のまま放置されている（command-map の /work 未掲載・system-map の生成忘れ・ga4-fetch の偽args追随漏れ）（dev・2026-10-07） |  | data/hp-improve/kaizen/2026-10.md:435 | 779ccb0bb6d9 |
| K-954 | 2026-10-07 | dev | hana-api.sh は HTTP 404/422 でも終了コード0＝「コマンド成功」と誤認できる（--fail-with-body の検討）（dev・2026-10-07） |  | data/hp-improve/kaizen/2026-10.md:468 | 97d6f53e8c35 |
| K-962 | 2026-10-09 | partner | 有人 /partner で whoami・calendar show が許可待ちで実行できない（2日連続）（partner・2026-10-09） | 🙋 | data/hp-improve/kaizen/2026-10.md:558 | 0cd433f5a988 |
| K-974 | 2026-10-11 | dev | slack-poll: 小数部の無い thread_ts を入口で弾いていない（O-078 の引き金）（dev・2026-10-11） |  | data/hp-improve/kaizen/2026-10.md:633 | a276790859d4 |
| K-975 | 2026-10-11 | dev | backup-crontab.sh：健全な無変化と黙った故障を外から区別できない（O-085 誤報の原因）（dev・2026-10-11） |  | data/hp-improve/kaizen/2026-10.md:649 | 6d3ad4e5f53f |
| K-976 | 2026-10-11 | dev | slack-poll: 期限掃除の削除が「走査後に更新されていないこと」を確かめていない（生きた追跡を消す）（dev・2026-10-11） |  | data/hp-improve/kaizen/2026-10.md:668 | c01ce19463af |
| K-977 | 2026-10-11 | dev | agent-tick: daily がロックを60分待って諦めた日が、警報なしで1日ぶん消える（dev・2026-10-11） |  | data/hp-improve/kaizen/2026-10.md:690 | ea34f71c12b9 |
| K-978 | 2026-10-11 | dev | crontab の控えが37日間 git に入っていなかった（A-065② の目的が未達・ファイルの自称と実態が逆）（dev・2026-10-11） |  | data/hp-improve/kaizen/2026-10.md:711 | f8ffdee26c28 |
| K-982 | 2026-10-12 | cron | 🙋要・社長判断 hp-loop：定期実行（cron 02:30）を「手動起動」と誤認して Slack 日報を落としていた疑い（yoshida C101〜C103）＋連日起動の理由が自分から確かめられない（hp-loo | 🙋 | data/hp-improve/kaizen/2026-10.md:758 | 098394f74992 |
| K-987 | 2026-10-12 | dev | ledger-watch【3】の「最後に開いた日」を確定値にする＝セッション起動時に1行の記録を足す（dev・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:792 | cab5797bc994 |
| K-988 | 2026-10-12 | dev | /overseer は cron でも起動する＝ledger-watch【3】の overseer 行が放置の合図として読めない（dev・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:807 | c3329ba2594c |
| K-989 | 2026-10-12 | dev | 窓口の対応表が1箇所壊れると全登録情報を失う＝部分回復の読み方が要る（dev・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:821 | 737ea1d583f0 |
| K-990 | 2026-10-12 | dev | ledger-watch の警告が文字列1本で情報が潰れる＝構造化して --json に出す（dev・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:834 | f34e897a5751 |
| K-991 | 2026-10-12 | dev | 窓口の対応表の読み手を純粋な共有モジュールへ分離する（importlib で実行スクリプトを読む形をやめる）（dev・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:844 | 7678cf0df3ef |
| K-1002 | 2026-10-15 | partner | 台帳170KBは「器」でなく行の型の問題＝未完了行の経緯を archive へ逃がす作業を1サイクルで回し切れない（partner・2026-10-15） | 🙋 | data/hp-improve/kaizen/2026-10.md:932 | a1da89313db3 |
| K-1024 | 2026-10-23 | blog-loop | 🙋要・社長判断 blog-loop の無人実行で公式ドキュメントの読み取り確認ができない（WebSearch/WebFetch 未許可）（blog-loop・2026-10-23） | 🙋 | data/hp-improve/kaizen/2026-10.md:1085 | 6e6fd56d95d2 |
| K-1026 | 2026-10-24 | blog-loop | blog-loop: 掲示板ローテ(index→archive移動)が実行環境のpython3許可で止まる＝移動専用の小道具を許可リストへ（blog-loop・2026-10-24） | 🙋 | data/hp-improve/kaizen/2026-10.md:1097 | 4cadcd90ce65 |
| K-1033 | 2026-10-26 | partner | 🙋要・社長判断 有人起動の /partner で calendar-fetch.py show・session-desk.py whoami が2サイクル連続で許可外（partner・2026-10-26） | 🙋 | data/hp-improve/kaizen/2026-10.md:1142 | 49c74b787304 |
| K-1047 | 2026-11-01 | partner | ToDo の作業日を切り出すと1日早く読む＋board 見直し日の測定を partner が肩代わりできる範囲の整理（partner・2026-11-01） | 🙋 | data/hp-improve/kaizen/2026-11.md:10 | 68c582a78279 |
| K-1059 | 2026-11-05 | blog-loop | 既出照合に記事番号→B/T番号の対応表が要る（表示の多い記事5本がすべて既出・長い行でgrepの文脈表示が失敗）（blog-loop・2026-11-05） |  | data/hp-improve/kaizen/2026-11.md:87 | 5c23e4781879 |
| K-1060 | 2026-11-05 | partner | 🙋要・社長判断 partner 台帳 180KB＝70KB の2.5倍・旧版退避では縮まない（§4 約73KB・§3 約51KB）（partner・2026-11-05） | 🙋 | data/hp-improve/kaizen/2026-11.md:92 | 5538d6898a20 |
| K-1061 | 2026-11-06 | blog-loop | blog-loop: 表示のある記事に未診断が残っていた（?p=4516・90日約320表示）＝「表示上位だが番号の無い記事」を1回で引ける仕組みが無い（blog-loop・2026-11-06） |  | data/hp-improve/kaizen/2026-11.md:97 | 0be6f4c3c3e4 |
| K-1062 | 2026-11-06 | partner | 🙋要・社長判断 台帳180KBの畳み直しが2サイクル連続で権限不足により不可（partner・2026-11-06） | 🙋 | data/hp-improve/kaizen/2026-11.md:103 | 528ead00ace8 |
| K-1063 | 2026-11-07 | blog-loop | blog-loop: 作った道具（undiag.py）が次のサイクルに知られず「道具が無い」と誤記した（blog-loop・2026-11-07） |  | data/hp-improve/kaizen/2026-11.md:108 | d2ff153818b9 |
| K-1064 | 2026-11-07 | partner | 席が終わった約束は「実施」で閉じず、金額が文字になったかまで追う（partner・2026-11-07） |  | data/hp-improve/kaizen/2026-11.md:114 | aa6254d513ec |
| K-1065 | 2026-11-08 | partner | partner が comms の ✅ を ToDo と照合せず、期日つきの客先依頼（#550）を18日間台帳に載せなかった（partner・2026-11-08） |  | data/hp-improve/kaizen/2026-11.md:119 | 749d4e5e5cfa |
| K-1066 | 2026-11-09 | blog-improve | 対象記事が他の未決Bと重なるかを差分作成時に確かめる手順がない（B-135 の 8192⇔B-049）（blog-improve・2026-11-09） |  | data/hp-improve/kaizen/2026-11.md:122 | 5406bc2b0330 |
| K-1067 | 2026-11-09 | overseer | 統括の無人実行で読み取り専用3本（session-desk whoami・comms-rotate plan・codex --version）が許可外＝毎回「未確認」が残る（overseer・2026-11-09） | 🙋 | data/hp-improve/kaizen/2026-11.md:125 | 5bac5ac8ac04 |
| K-1068 | 2026-11-09 | blog-loop | blog-loop: コードを載せた記事は「写すと動くか」を構文で点検する観点が無い（blog-loop・2026-11-09） |  | data/hp-improve/kaizen/2026-11.md:129 | 558fa6579e2f |
| K-1069 | 2026-11-09 | partner | ToDo の題だけで「未着手」と書かず、会話台帳の社長発信と照らしてから滞りに上げる（partner・2026-11-09） |  | data/hp-improve/kaizen/2026-11.md:133 | f94c6379d56d |
| K-1070 | 2026-11-10 | hp-loop:ycom | 方針で事業の柱が変わったら、§2a 観測表に柱ごとの行があるか点検する（hp-loop:ycom・2026-11-10） |  | data/hp-improve/kaizen/2026-11.md:138 | e01e1c2583fb |
| K-1071 | 2026-11-10 | blog-loop | hp-audit に「本文に指定文字列があるか」だけ返す選択肢を（長い記事の末尾の定点が --text の12,000字切れで確かめられない）（blog-loop・2026-11-10） |  | data/hp-improve/kaizen/2026-11.md:143 | af2054bad6a1 |
| K-1072 | 2026-11-11 | blog-loop | blog-loop：未診断の記事の候補一覧を機械で出す（ページ別上位×掲示板3ファイルの記事番号の突き合わせ）（blog-loop・2026-11-11） |  | data/hp-improve/kaizen/2026-11.md:148 | df38428f043f |
| K-1073 | 2026-11-11 | partner | partner: 外部の公開サイト調査（見積の数量取り）が許可外で、下ごしらえが空欄の表止まりになる（partner・2026-11-11） | 🙋 | data/hp-improve/kaizen/2026-11.md:152 | c20b1dfa91f7 |
| K-1074 | 2026-11-12 | blog-loop | blog-loop: 未診断記事の候補は許可済みコマンド1行で出せる（K-1072 の新ツール不要の見込み）（blog-loop・2026-11-12） |  | data/hp-improve/kaizen/2026-11.md:156 | 53e300a4dfd3 |
| K-1075 | 2026-11-12 | partner | 有人 /partner で python/unzip が許可外＝xlsx の見積本体を照合できず survey.md の記載に頼った（partner・2026-11-12） |  | data/hp-improve/kaizen/2026-11.md:161 | f60821298c9c |
| K-1076 | 2026-11-13 | blog-loop | blog-loop を対話セッションから起動すると python3 の手元道具・curl・sed -i が承認待ちで止まる＝掲示板ローテは head/tail/cat で代替できた（blog-loop・2026-1 |  | data/hp-improve/kaizen/2026-11.md:167 | 79eeeb12401f |
| K-1077 | 2026-11-14 | partner | 朝礼の曜日を日付から機械で出す（11/15を土曜と誤記）（partner・2026-11-14） |  | data/hp-improve/kaizen/2026-11.md:174 | b7408135c1bd |
| K-1078 | 2026-11-15 | hp-loop:ycom | GSC --days 28 は今日起点＝データ遅れで実日数が24〜26日に揺れ、前回比が見かけの増減になる（hp-loop:ycom・2026-11-15） |  | data/hp-improve/kaizen/2026-11.md:179 | 8785f2bc504f |
| K-1079 | 2026-11-15 | blog-loop | ブログ記事の中の自社の金額が4件目（B-101/103/104/158）＝全記事を「円」で横に洗う手段が要る（blog-loop・2026-11-15） |  | data/hp-improve/kaizen/2026-11.md:183 | 68922f81bafb |
| K-1080 | 2026-11-15 | partner | 翌営業日の一覧に「作業日が過去のまま」の金額・期限つきToDoが漏れる＝前日夜/週末朝に拾う（partner・2026-11-15） |  | data/hp-improve/kaizen/2026-11.md:188 | cca2fb46c3c4 |
| K-1081 | 2026-11-16 | blog-improve:ycom | blog-improve：急がない差分のキューが消化の数倍で積まれている（約22件・待ち約11週）（blog-improve-ycom・2026-11-16） |  | data/hp-improve/kaizen/2026-11.md:193 | 80952bde525d |
| K-1082 | 2026-11-16 | overseer | 統括：「許可が無く未確認」が2サイクル続いたら、その理由を所見として数える（overseer・2026-11-16） | 🙋 | data/hp-improve/kaizen/2026-11.md:198 | 6a4535e57d13 |
| K-1083 | 2026-11-16 | blog-loop | サービス終了・料金改定の撤去がブログ記事本文に届かない（出張撮影 6月終了→ブログ8本・リンク12本が残存）（blog-loop・2026-11-16） |  | data/hp-improve/kaizen/2026-11.md:203 | fcb58f79a853 |
| K-1084 | 2026-11-16 | partner | 返事を要する一手が2日続けて無返答＝月曜は返事不要の実行型（電話カード）に切り替えた（partner・2026-11-16） |  | data/hp-improve/kaizen/2026-11.md:209 | db42e79dfa3b |
| K-1085 | 2026-11-17 | overseer | 予測つきで起票したカードは、次の巡回の最初に「当たったか」を確かめる（overseer・2026-11-17） |  | data/hp-improve/kaizen/2026-11.md:212 | c49cebc6ecd3 |
| K-1086 | 2026-11-17 | blog-loop | hp-serp が承認待ちから「タイムアウト」に止まり方が変わった＝T の競合欄が空のまま続く（blog-loop・2026-11-17） |  | data/hp-improve/kaizen/2026-11.md:215 | 69c9a0ec0c44 |
| K-1087 | 2026-11-17 | partner | partner: 社長の「明日リマインドして」は他窓口が ToDo 詳細欄に書く＝前日更新の ToDo の「社長ご指示」節を毎朝拾う（partner・2026-11-17） |  | data/hp-improve/kaizen/2026-11.md:221 | 26a18a021728 |
| K-1088 | 2026-11-18 | blog-loop | blog-loop: T の競合欄が3日連続で空（hp-serp が承認待ち→タイムアウト→承認待ちと止まり方が揺れる）（blog-loop・2026-11-18） |  | data/hp-improve/kaizen/2026-11.md:225 | f8b053b6ecb0 |
| K-1089 | 2026-11-18 | partner | 掲示板 index が 79.9KB＝80KB 直前。毎朝の退避では減らない（最上部の繰り越し欄が重い）（partner・2026-11-18） |  | data/hp-improve/kaizen/2026-11.md:229 | 257492c5e6a1 |
| K-1090 | 2026-11-19 | blog-loop | blog-loop: T を書く前に出し済みの T の題を一覧で引ける道具が無い（C158 で T-081 と重複しかけた）（blog-loop・2026-11-19） |  | data/hp-improve/kaizen/2026-11.md:235 | fd783182e27a |
| K-1091 | 2026-11-19 | partner | 有人 /partner で python3 の一時スクリプト・awk・複合コマンドが許可されず、ToDo の突合を jq で代用した（partner・2026-11-19） |  | data/hp-improve/kaizen/2026-11.md:241 | afd5bbfde88f |
| K-1092 | 2026-11-20 | hp-loop:ycom | 社長に事実を問う前に、対象サイト内の告知・更新記事を検索する（R-059 ①は自社記事に答えがあった）（hp-loop:ycom・2026-11-20） |  | data/hp-improve/kaizen/2026-11.md:244 | 12b4b343fed1 |
| K-1093 | 2026-11-20 | blog-loop | 技術記事のBで一次情報の確認を診断側で済ませられず、2日連続「確かめてから」を執筆担当へ渡した（blog-loop・2026-11-20） |  | data/hp-improve/kaizen/2026-11.md:248 | 21ee888bbdac |
| K-1094 | 2026-11-20 | partner | 先方から金額の幅まで出た月額の申し出が、partner の一手に上がるまで1日かかった（C-225 11/19 09:45→11/20 朝）（partner・2026-11-20） |  | data/hp-improve/kaizen/2026-11.md:252 | b27a87306a31 |
| K-1095 | 2026-11-21 | blog-loop | blog-loop: hp-serp・undiag.py・WebFetch が無人起動で許可されず、競合と一次情報の確認が空欄になった（C160）（blog-loop・2026-11-21） | 🙋 | data/hp-improve/kaizen/2026-11.md:255 | 4ea193bc95ed |
| K-1096 | 2026-11-22 | blog-loop | blog-loop: 公開記事の本文は wp-draft.py get（許可済み・読み取り）で読める／hp-serp はブラウザ起動タイムアウトに症状が変化（blog-loop・2026-11-22） |  | data/hp-improve/kaizen/2026-11.md:263 | 7a4a7c418ea4 |
| K-1097 | 2026-11-22 | partner | 無人の /partner が自分自身を「別の実行」と誤認して停止（11/21 朝礼欠落）（partner・2026-11-22） |  | data/hp-improve/kaizen/2026-11.md:269 | 7bd0d5747d8d |
| K-1098 | 2026-11-22 | partner | 🙋要・社長判断 Claude のログイン期限の警告がどこにも起票されない（partner・2026-11-22） | 🙋 | data/hp-improve/kaizen/2026-11.md:274 | e067c2c1842c |
| K-1099 | 2026-11-23 | overseer | 精密診断で各ログの Warning 行を1回 grep する（ログイン期限の警告が6夜 計測の外にあった）（overseer・2026-11-23） |  | data/hp-improve/kaizen/2026-11.md:278 | ca1a2e0b3a8c |
| K-1100 | 2026-11-23 | blog-loop | blog-loop: 掲示板の未言及記事の洗い出しとローテを読み取り専用の道具に（自作スクリプト・sed -i に許可が出ず手作業で代替）（blog-loop・2026-11-23） |  | data/hp-improve/kaizen/2026-11.md:281 | 7affe95f0970 |
| K-1101 | 2026-11-23 | partner | 会話台帳の蒸留は同じC番号の後続便まで読んでから予定に載せる（福岡様MTGを「火曜」と誤報）（partner・2026-11-23） |  | data/hp-improve/kaizen/2026-11.md:287 | ea892d68fe09 |
| K-1102 | 2026-11-24 | overseer | 期限つきの社長のお手は「済んだか」を機械で読める印で追う（O-116＝再ログインの済否を統括は警告行の有無からしか読めない）（overseer・2026-11-24） |  | data/hp-improve/kaizen/2026-11.md:291 | d40142d3e913 |
| K-1103 | 2026-11-24 | blog-loop | 見送った記事に「何が変わったら見直すか」を1語添える（C096 の ?p=6642 を D-035 後に偶然拾い直した）（blog-loop・2026-11-24） |  | data/hp-improve/kaizen/2026-11.md:294 | e1e772a404ba |
| K-1104 | 2026-11-24 | blog-loop | hp-serp のブラウザ起動が直近3サイクルで2回失敗（WS endpoint 30秒タイムアウト・C161/C163）（blog-loop・2026-11-24） |  | data/hp-improve/kaizen/2026-11.md:299 | 47c9c41e82b7 |
| K-1105 | 2026-11-24 | partner | 台帳ヘッダ差し替えで Edit の old_string を行の先頭だけにして残骸が出た（無人では sed -i も不可）（partner・2026-11-24） |  | data/hp-improve/kaizen/2026-11.md:305 | 1ee2e0888aca |
| K-1106 | 2026-11-25 | hp-loop:ycom | 指名・製品名の語は page-queries でなく query-pages で着地を割る（hanachat の初クリックが製品ページでなくブログ著者一覧だった）（hp-loop:ycom・2026-11-25） |  | data/hp-improve/kaizen/2026-11.md:310 | 7c350d8c81c7 |
| K-1107 | 2026-11-25 | blog-loop | hp-serp のブラウザ起動タイムアウトが直近4サイクルで3回（C161/C163/C164）＝K-1104 の続き・競合欄が常態的に空（blog-loop・2026-11-25） |  | data/hp-improve/kaizen/2026-11.md:315 | 827dd40361d7 |
| K-1108 | 2026-11-25 | partner | 再ログイン警告の出どころ（tick.log）の場所が台帳に無く、無人サイクルで確かめ直せなかった（partner・2026-11-25） |  | data/hp-improve/kaizen/2026-11.md:320 | e62a44ba3bed |
| K-1109 | 2026-11-26 | blog-loop | Bの効果見積に「見えている語のクリック割合」を1行添える（匿名語でページ全体のクリックが見えない）（blog-loop・2026-11-26） |  | data/hp-improve/kaizen/2026-11.md:324 | 553e2cfe4f04 |
| K-1110 | 2026-11-26 | partner | partner: 先方明示の期日（「明日中に」）の新規依頼は前日の朝礼で拾えない＝取り込み時刻と朝礼の間に1日の死角（partner・2026-11-26） |  | data/hp-improve/kaizen/2026-11.md:328 | df88d3463135 |
| K-1111 | 2026-11-28 | partner | 朝礼の欠落日（11/27）を翌朝に検出する仕組みが無い（partner・2026-11-28） |  | data/hp-improve/kaizen/2026-11.md:332 | d2a864219321 |
| K-1112 | 2026-11-29 | blog-loop | blog-loop: 配信先が便を読んでいるかを3か月近く確かめずに出し続けた（web-hanasaka 9/4〜11/27 未読）（blog-loop・2026-11-29） |  | data/hp-improve/kaizen/2026-11.md:337 | dbc82b68042c |
| K-1113 | 2026-11-29 | partner | 約束日は朝礼の後に生まれる＝前日の一手を写す前に会話台帳の「社長の発信」を読み直す（partner・2026-11-29） |  | data/hp-improve/kaizen/2026-11.md:344 | 10ab014941c0 |
| K-1114 | 2026-11-30 | blog-improve | 無人の blog-improve は「ブラウザで動かして確かめる」指定を満たせない（Chrome・hp-shot・画像取得とも通らず）（blog-improve・2026-11-30） |  | data/hp-improve/kaizen/2026-11.md:348 | 3a3746dc42be |
| K-1115 | 2026-11-30 | MF | 統括：社長のお手が済んだかを「警告行が消えた」で読んでいたため、11-27 の認証切れ当日まで再ログイン未了と確定できなかった／MF の MCP 認可切れも export.log を開くまで見えない（oversee |  | data/hp-improve/kaizen/2026-11.md:351 | 13f60b35138b |
| K-1116 | 2026-11-30 | blog-loop:ycom | 掲示板のローテを「その場で書いたスクリプト」に頼っていて、無人の回で実行の許可が下りないと移せない（blog-loop ycom C168）（blog-loop・2026-11-30） | 🙋 | data/hp-improve/kaizen/2026-11.md:354 | 554112eadc76 |
| K-1117 | 2026-11-30 | partner | 許可されない操作が4つ続くと朝礼が head／tail／cat＋cp の組み立てに化ける（whoami・sed -i・curl・WebSearch）（partner・2026-11-30） | 🙋 | data/hp-improve/kaizen/2026-11.md:360 | 03b5b60ade97 |
| K-1118 | 2026-12-01 | overseer | 統括が見つけた「数字の鮮度に関わる故障」を、その数字を使うモードへ渡す道が無い（overseer・2026-12-01） |  | data/hp-improve/kaizen/2026-12.md:3 | 20a87bc213ff |
| K-1119 | 2026-12-01 | blog-loop | blog-loop ycom：ローテの道具が動かず index に3サイクルが堆積（2日目・約510KB）＝K-1116 の続報（blog-loop・2026-12-01） | 🙋 | data/hp-improve/kaizen/2026-12.md:6 | 97165b86715e |
| K-1120 | 2026-12-01 | partner | 月初の朝礼で過去月の受注の書き換わり（9月 745万→293万）に気づけたのは先月レビューの数字と並べたから＝スナップは前回値との差を自分で出さない（partner・2026-12-01） |  | data/hp-improve/kaizen/2026-12.md:13 | 862d53498273 |
| K-1121 | 2026-12-02 | blog-loop | blog-loop ycom：ローテ不能が3日目（index に4サイクル）＋ hp-serp がブラウザ起動せず（K-1116・K-1119 の続報）（blog-loop・2026-12-02） | 🙋 | data/hp-improve/kaizen/2026-12.md:18 | 16b32f924598 |
| K-1122 | 2026-12-02 | partner | 日付が割れている一手は「その日にやる」と置かず、実施日の確認を最初の一歩にする（12/1 移行の読み違い）（partner・2026-12-02） |  | data/hp-improve/kaizen/2026-12.md:25 | ddf8023811d4 |
| K-1123 | 2026-12-03 | blog-loop | blog-loop ycom：ローテ不能が4日目（index に5サイクル・約570KB）＋ hp-serp 2日連続で起動せず＝道具でなく実行環境の側と推測（K-1121 の続報）（blog-loop・2026- | 🙋 | data/hp-improve/kaizen/2026-12.md:32 | c2609ce1e957 |
| K-1124 | 2026-12-03 | partner | 作業日が過去のまま残った「期日つき・相手待ち」の ToDo は今日の作業日一覧に出ない（#790 テックス案内）（partner・2026-12-03） |  | data/hp-improve/kaizen/2026-12.md:39 | deedd63bae7a |
| K-1125 | 2026-12-04 | blog-loop | blog-loop ycom：ローテは道具が無くても「行で切る＋cmp」でできた（5日ぶり・5サイクルを退避）＝K-1116 ほかのローテ分は急ぎでなくなった／残る肥大は上の欄（blog-loop・2026-12- | 🙋 | data/hp-improve/kaizen/2026-12.md:42 | 4bc608a8de50 |
| K-1126 | 2026-12-04 | partner | 有人起動の /partner で python ワンライナー・jq -f・波かっこ展開が許可されず、退避を head/tail/cat と一時ファイル十数本で組んでいる（partner・2026-12-04） | 🙋 | data/hp-improve/kaizen/2026-12.md:50 | 4edc84783374 |
| K-1127 | 2026-12-05 | blog-loop | 新しい B を出す前に、記事番号（p=NNNN）で index と archive の両方を検索する（C172 で診断済みの ?p=7964 を「未診断」と誤記）（blog-loop・2026-12-05） |  | data/hp-improve/kaizen/2026-12.md:55 | 756f9e9c53cb |
| K-1128 | 2026-12-05 | partner | 有人起動の /partner では whoami と自作 python の実行が許可されず、退避を head・tail・cat で組み直している（3サイクル連続）（partner・2026-12-05） | 🙋 | data/hp-improve/kaizen/2026-12.md:62 | 6dee62960484 |
