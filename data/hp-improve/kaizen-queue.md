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
| K-633 | 2026-08-28 | K-629 | 在庫上限の機械チェックが流せない件は konjaku でも再現（K-629 の2例目・同日・別レーン） |  | data/hp-improve/kaizen/2026-08.md:539 | 58ad8738c68f |
| K-637 | 2026-08-28 | partner | 🙋要・社長判断｜K番号の採番が衝突したままで、この行自体が安全に採番できていない（partner 2026-08-28 Cycle 162） | 🙋 | data/hp-improve/kaizen/2026-08.md:547 | fe79ecddadf9 |
| K-649 | 2026-08-30 | WIP | 🙋要・社長判断｜在庫上限（WIP）が**未回答の質問を1件も数えていない**＝「未決着のすべてを数える」という v0.21 の決定と実装がズレている（hp-loop-yoshida 2026-08-30 Cycle | 🙋 | data/hp-improve/kaizen/2026-08.md:565 | efae56bb9a22 |
| K-653 | 2026-08-30 | partner | （partner・2026-08-30 Cycle 164）🙋要・社長判断｜器の閾値は「退避量の上限」を実測してから決める | 🙋 | data/hp-improve/kaizen/2026-08.md:574 | 5bd557312b0a |
| K-654 | 2026-08-31 | overseer | 「今の⚠️」しか見ない監視は、✅に戻った項目が再び壊れたことを検知できない（overseer・2026-08-31） | 🙋 | data/hp-improve/kaizen/2026-08.md:587 | 60baea08a1ee |
| K-662 | 2026-08-31 | partner | 新しい規律で古い規律を上書きしてしまい、3日連続で一手が空振りした（partner・2026-08-31 Cycle 165） | 🙋 | data/hp-improve/kaizen/2026-08.md:600 | 2d7f96d91908 |
| K-768 | 2026-09-11 | overseer | （overseer・2026-09-11 Cycle 077）｜他エージェントからの起票を受理するとき、**掲示板の既存カードと突き合わせる手順が無い**＝同じ事象に2つ目の番号を振りかける経路が開いている | 🙋 | data/hp-improve/kaizen/2026-09.md:3 | a03c68b81074 |
| K-664 | 2026-09-01 | overseer | 軽い巡回で新しい綻びを安価に見つける定石＝「状態ファイルと、それを写しているビューの mtime を突き合わせる」（overseer・2026-09-01 Cycle 072） | 🙋 | data/hp-improve/kaizen/2026-09.md:9 | ed1972e5bd4b |
| K-673 | 2026-09-01 | partner | （partner・2026-09-01 Cycle 167）「誰が抜けると何が止まるか」が機械で出せない | 🙋 | data/hp-improve/kaizen/2026-09.md:32 | ef04aaa1b7d5 |
| K-678 | 2026-09-01 | partner | 器の閾値超過をお伺いにするな＝先に「残っている行は誰待ちか」を数える。 | 🙋 | data/hp-improve/kaizen/2026-09.md:47 | 80ac9af0955d |
| K-679 | 2026-09-01 | partner | reply の配達検算は post と同じ形では取れない。 |  | data/hp-improve/kaizen/2026-09.md:56 | c10e7aded3cb |
| K-680 | 2026-09-01 | partner | 「この見込み客に営業を」と言われたら、文面を書く前に必ず在庫を引く — 相手が既存客で、しかも受注が止まっていることがある。 |  | data/hp-improve/kaizen/2026-09.md:61 | e004397ad405 |
| K-681 | 2026-09-01 | partner | 「受注済みだが ToDo にも会話台帳にも無い案件」は、どちらの入口からも検出できない — 静かに止まる。 | 🙋 | data/hp-improve/kaizen/2026-09.md:67 | a73e91c327de |
| K-682 | 2026-09-01 | partner | 営業資料の不整合は「起票した日」ではなく「次に外へ出る日」が期限になる。 |  | data/hp-improve/kaizen/2026-09.md:73 | 892c846d0b8d |
| K-688 | 2026-09-02 | blog-loop:ycom | （2026-09-02・blog-loop-ycom / Cycle 083）社長への質問は、出したあとで「自分で解けないか」を定期的に洗い直す | 🙋 | data/hp-improve/kaizen/2026-09.md:135 | 49b6af6afa58 |
| K-689 | 2026-09-03 | blog-loop:ycom | （2026-09-03・blog-loop-ycom / Cycle 084）順位の変化を語るときは、同一窓の前後半だけで済ませない — 比較窓が短いと「窓の中にある出来事」に原因を引き寄せてしまう | 🙋 | data/hp-improve/kaizen/2026-09.md:149 | 292d8bcde309 |
| K-692 | 2026-09-02 | partner | （partner・2026-09-02 Cycle 170）hana-tools の期日は UTC で返る＝そのまま読むと1日早くずれる | 🙋 | data/hp-improve/kaizen/2026-09.md:195 | 25fd9e4290bb |
| K-701 | 2026-09-03 | partner | （partner Cycle 171・2026-09-03）— 「これが残された唯一の場です」と朝礼に書いても、その場では何も起きない。書くべきなのは判定ではなく、貼る1行 | 🙋 | data/hp-improve/kaizen/2026-09.md:275 | e56aeae6f7be |
| K-702 | 2026-09-03 | partner | （partner Cycle 171・2026-09-03）— 器のローテが「作業として正しく」回っているのに、閾値から遠ざかっている。3サイクル連続で退避量より起票量が多い | 🙋 | data/hp-improve/kaizen/2026-09.md:282 | 21eb816b4819 |
| K-721 | 2026-09-05 | blog-loop:ycom | （blog-loop ycom Cycle 086・2026-09-05）— 「本文に案内が無い」と書く前に、テンプレ由来と本文由来のリンクを機械で分ける（同型の取り違えが2度目） | 🙋 | data/hp-improve/kaizen/2026-09.md:313 | 92cd921b19d6 |
| K-partner-736 | 2026-09-06 | partner | 「送るだけに固めた」下ごしらえは、<u>固めた瞬間から中身が更新されなくなる</u>＝再掲する日は文面の「事実の主張」だけを台帳と突き合わせる | 🙋 | data/hp-improve/kaizen/2026-09.md:416 | a8398baa2038 |
| K-partner-737 | 2026-09-06 | partner | 「最新」を名乗る欄の更新漏れは、<u>本文が正しく更新されているほど気づかれにくい</u> |  | data/hp-improve/kaizen/2026-09.md:423 | 5df80ab40d07 |
| K-partner-738 | 2026-09-06 | partner | 予定ゼロの日は「休み」ではなく、<u>相手の期日が無い3分</u>を出す唯一の日 |  | data/hp-improve/kaizen/2026-09.md:428 | 8aada6481f4f |
| K-partner-739 | 2026-09-06 | partner | §7（学びの蓄積）は台帳本体に置き続けると、毎朝の固定費になる |  | data/hp-improve/kaizen/2026-09.md:433 | 06c727897e20 |
| K-742 | 2026-09-07 | overseer | （overseer・2026-09-07 Cycle 075）🙋要・社長判断 — 「読むと決めた」だけでは届かない。起こされる経路が無い器は、週1の cron 分しか目を覚まさない | 🙋 | data/hp-improve/kaizen/2026-09.md:504 | 387f57cf4c67 |
| K-752 | 2026-09-07 | blog-write:ycom | （blog-write ycom・2026-09-07）「レビュー用の印」は、置き場所を1つ間違えると本番の文章になる — 見えるか見えないかを目で判定しない | 🙋 | data/hp-improve/kaizen/2026-09.md:511 | 605c8981d25c |
| K-753 | 2026-09-07 | blog-improve:ycom | （blog-improve ycom・2026-09-07）「本文に入っているから流用できる」は、描画後の画面だけを見て言ってはいけない — 出どころ（post content か、仕組み側か）まで確かめる | 🙋 | data/hp-improve/kaizen/2026-09.md:524 | 03957af7aa45 |
| K-partner-740 | 2026-09-07 | partner | （2026-09-07 partner Cycle 175）「明日は空いている」を一手を倒す根拠にしない | 🙋 | data/hp-improve/kaizen/2026-09.md:552 | 065e7fc5223a |
| K-partner-741 | 2026-09-07 | partner | （2026-09-07 partner Cycle 175）ローテの純減がゼロになった＝器の規律は「増やさない」ことしかできていない | 🙋 | data/hp-improve/kaizen/2026-09.md:560 | ee6a7a31eab4 |
| K-756 | 2026-09-07 | partner | **観察**：4日 追いかけた一手（P-083 樋口様へ1行）が、**「未達」ではなく「不要」で終わった**。社長は 9/4 の時点で外注しないと決めておられ、その決定が partner に届いたのは **9/7 16:20（3日後）**。その3日間、私は毎朝きちんと実測（room `312621303` に発言ゼロ）を取り、「なぜ出ないか」の仮説（月曜の予定が埋まる／催促に劣化する／置き場所を変える）を練り直し続けていた。**「動いていない」ことは正しく測れていたが、仮説の候補に「もう要らない」が1つも入っていなかった。 | 🙋 | data/hp-improve/kaizen/2026-09.md:568 | 3346999ff81d |
| K-761 | 2026-09-08 | blog-loop:ycom | （2026-09-08・blog-loop-ycom Cycle 089）実需の判定を「記事側の語」だけで行っていた ― 受け皿ページ側を見れば8週間 早く分かった | 🙋 | data/hp-improve/kaizen/2026-09.md:661 | ffa5e440a36b |
| K-762 | 2026-09-08 | blog-loop:ycom | （2026-09-08・blog-loop-ycom Cycle 089）許可リストに無いツールの代わりを「対照実験」で作る | 🙋 | data/hp-improve/kaizen/2026-09.md:675 | b7c5dbc22dfc |
| K-764b | 2026-09-09 | blog-loop:ycom | （blog-loop-ycom / Cycle 090・2026-09-09）散らばりの検査だけでは、ペースが一定の機械を通してしまう |  | data/hp-improve/kaizen/2026-09.md:851 | dbac610f7762 |
| K-765b | 2026-09-09 | partner | （partner / Cycle 177・2026-09-09）掲示板と Slack が別工程で、片方だけ落ちても誰も気づかない |  | data/hp-improve/kaizen/2026-09.md:858 | 9a0a2bcd4b1c |
| K-766b | 2026-09-09 | partner | （partner / Cycle 177・2026-09-09）🙋要・社長判断 — 見えない経路がある以上、「未着手かどうか」に賭けない一手を選ぶ | 🙋 | data/hp-improve/kaizen/2026-09.md:864 | 70dd15f19043 |
| K-767b | 2026-09-09 | hp-prospect | （hp-prospect ×2件同時再現・2026-09-09）— hp-shot.sh の出力先制限が /hp-prospect の手順と不整合 |  | data/hp-improve/kaizen/2026-09.md:870 | 5ddaacee8d4e |
| K-782 | 2026-09-10 | blog-loop:ycom | （blog-loop ycom Cycle 091・2026-09-10）🙋要・社長判断　掲示板（spec）に確定を書いても、**毎サイクル冒頭で読む正本（ルール本体）が古いまま**なら、誤った前提から毎朝 出発する | 🙋 | data/hp-improve/kaizen/2026-09.md:933 | 96a3f0119e7e |
| K-783 | 2026-09-10 | blog-loop:ycom | （blog-loop ycom Cycle 091・2026-09-10）「自分は間違えていた」と書く前に、**自分の確定台帳を先に読む**——自己批判も、裏を取らないと誤報になる |  | data/hp-improve/kaizen/2026-09.md:940 | f0f96a0b0f76 |
| K-784 | 2026-09-10 | blog-loop:ycom | （blog-loop ycom Cycle 091・2026-09-10）「通らない」と書いたコマンドは、**引数の形を1回だけ変えて再試行する**（bash 前置ギャップの第2形） |  | data/hp-improve/kaizen/2026-09.md:947 | 5573a3a2196a |
| K-partner-700 | 2026-09-10 | partner | （2026-09-10 partner Cycle 178）「答えは手元にあるのに渡していない」を一手の探索対象に加える |  | data/hp-improve/kaizen/2026-09.md:963 | 9a84a684f4bd |
| K-partner-701 | 2026-09-10 | partner | （2026-09-10 partner Cycle 178）外注・協力会社の「◯時まで対応可能」を5枚目の突合対象にする |  | data/hp-improve/kaizen/2026-09.md:968 | 522538bc60da |
| K-partner-702 | 2026-09-10 | partner | （2026-09-10 partner Cycle 178）数え方が確立していない指標は、前回と同じ名前で出さない | 🙋 | data/hp-improve/kaizen/2026-09.md:972 | 1516850b0ef1 |
| K-796b | 2026-09-12 | blog-loop:ycom | （2026-09-12・blog-loop-ycom Cycle 092）新しいデータを探す前に、すでに許可されている `bin/` を棚卸しする |  | data/hp-improve/kaizen/2026-09.md:1128 | 84591ae9cb0d |
| K-800 | 2026-09-12 | overseer | （overseer・2026-09-12・Cycle 078）配管は「件数」でなく「中身」を1件開ける |  | data/hp-improve/kaizen/2026-09.md:1167 | a2433288a9f1 |
| K-804 | 2026-09-13 | blog-loop:ycom | （blog-loop ycom Cycle 093・2026-09-13）K-803 の2例目＋「提案を積む前に、同型の稼働中施策の結果を先に見る」 | 🙋 | data/hp-improve/kaizen/2026-09.md:1238 | 2a1a8ceea1f9 |
| K-806 | 2026-09-13 | partner | （partner Cycle 181・2026-09-13）先方が置いた日付は「⚠️滞り」欄に置くと7日間 誰も拾わない | 🙋 | data/hp-improve/kaizen/2026-09.md:1261 | dc6d0ac452aa |
| K-807 | 2026-09-14 | overseer | （overseer・2026-09-14 Cycle 079）計測の警報を転記する前に、「その計測が区切りに使っている書式」を台帳の実物と照合する |  | data/hp-improve/kaizen/2026-09.md:1267 | 3c3a20cc956a |
| K-810 | 2026-09-14 | blog-loop:ycom | （blog-loop ycom Cycle 094・2026-09-14）「カニバリ注意」は相手の本文の見出しを実物で並べてから書く／受け皿の順位の段差は週まで割って他ループの作業日と突き合わせる |  | data/hp-improve/kaizen/2026-09.md:1286 | 0972750bc3a2 |
| K-811 | 2026-09-14 | blog-write:ycom | （blog-write ycom・2026-09-14）「そのまま貼れます」の文案も、貼る前に対象記事の本文と1語ずつ突き合わせる |  | data/hp-improve/kaizen/2026-09.md:1292 | cb36e4430c7e |
| K-812 | 2026-09-14 | partner | （partner Cycle 182・2026-09-14）無人の partner では `todo-brief.py outside`・`calendar-fetch.py show`・絶対パスの `hana-api.s | 🙋 | data/hp-improve/kaizen/2026-09.md:1297 | 97f72a2d8077 |
| K-813 | 2026-09-14 | overseer | （overseer Cycle 080・2026-09-14）「修正しました」の報告を受けたら、コードで確認するだけで閉じない＝修正で「失敗になった呼び出し元」が次に動くまで、本当に直ったかは分からない |  | data/hp-improve/kaizen/2026-09.md:1302 | e8d8bf743d33 |
| K-814 | 2026-09-15 | overseer | （overseer Cycle 081・2026-09-15）修正を受理するときは「実害が出た経路」と「修正が入った経路」を1件ずつ突き合わせる＝同じ欠陥の兄弟（同じファイルの別コマンド・配布版コピー）を grep で洗う |  | data/hp-improve/kaizen/2026-09.md:1306 | 046e569b0029 |
| K-818 | 2026-09-15 | blog-loop:ycom | （blog-loop ycom Cycle 095・2026-09-15）文言修理（B）を起こす記事は、本文を全文読んで「記事が教えていること」を記事自身が守っているか1回照合する＝自己言及チェック |  | data/hp-improve/kaizen/2026-09.md:1328 | 2e041a1b3e3b |
| K-partner-742 | 2026-09-15 | partner | **「予定の相手先」×「同じ窓口の未返信」の相乗りを、毎朝目で突き合わせて見つけている**。本日の一手（滋賀トヨタ解析レポート提出の便に、同じ室の未返信3件 C-182・C-199・C-198 を載せる）は、events.json の予定名と comms 台帳の room・相手先を手で照合して出した。**改善案＝`bin/` に「今日・明日の予定の相手先 × comms 台帳🔴の同じ相手先」を並べる読み取り専用の1本**（partner.md Step 2「予定と用件を突き合わせる」①②の機械化）。予定名と room 名に表記ゆれ（「滋賀トヨタ」⇔「ワイコム様_サンヒル」）があるため、対応は rooms.md か別名表に寄せる（[[reference_client-name-aliases]] と同じ病）。 |  | data/hp-improve/kaizen/2026-09.md:1339 | b8b6a3f93e4f |
| K-partner-743 | 2026-09-15 | partner | **CLAUDE.md の「会話の最初に1回 `python3 bin/session-desk.py whoami`」が、cron 起動の /partner では許可リストに無く実行できない**（本サイクルで承認要求になり不実行）。本サイクルは「/partner で起動された＝partner の器」として続行した。**選択肢＝【a】`Bash(python3 bin/session-desk.py whoami)` を allow に1行足す（読み取り専用）／【b】無人の定時モード（cron）は whoami を免除と CLAUDE.md に明記**。どちらも設定・ルールの変更＝社長のご承認が要る。あわせて、無人の書き込みは `/tmp` へのリダイレクトも拒否される（作業ファイルはプロジェクト内に置く必要がある）。 | 🙋 | data/hp-improve/kaizen/2026-09.md:1342 | a935a0e95539 |
| K-820 | 2026-09-16 | ga4-fetch | ga4-fetch の既定CVリストは採用応募を含む＝流入元比較で採用CVを営業CVと誤読した（Cycle 122「ChatGPT 経由 CV率23倍」は8件中7件が採用・提携応募）（hp-loop:ycom・202 |  | data/hp-improve/kaizen/2026-09.md:1345 | b119b9348771 |
| K-821 | 2026-09-16 | web-hanasaka | 🙋要・社長判断 「開発側の作業待ち」と書く前に、実装担当が受信箱を取りに来ているかを見る（web-hanasaka は 09-04 以降13通未取得＝10サイクル気づかず）（hp-loop:ycom・2026-09- | 🙋 | data/hp-improve/kaizen/2026-09.md:1351 | e527dea6c7a8 |
| K-824 | 2026-09-16 | blog-loop | ブログ全記事の本文を語で探す読み取り道具が無い＝事実誤りの横点検が「見つかった分」止まり（blog-loop・2026-09-16） |  | data/hp-improve/kaizen/2026-09.md:1371 | 72fc7c84f2db |
| K-827 | 2026-09-16 | partner | 予定×用件の突合に、対面予定のクライアントの解析掲示板（本番反映の停滞・未回答Q）を含める（partner・2026-09-16） | 🙋 | data/hp-improve/kaizen/2026-09.md:1389 | ada46c1b49be |
| K-831 | 2026-09-17 | blog-loop | 公開前の完成原稿も、自社の既存記事・サービスページと照合してから次の候補に置く（blog-loop・2026-09-17） |  | data/hp-improve/kaizen/2026-09.md:1414 | ec36c8005d9a |
| K-832 | 2026-09-17 | partner | 無人の partner で hana-api.sh todos が承認要になり ToDo 件数・期日が取れなかった（partner・2026-09-17） | 🙋 | data/hp-improve/kaizen/2026-09.md:1419 | 7cc1cd4aa89d |
| K-835 | 2026-09-18 | partner | 対策の一覧を書いたら、その下に「真因に効くのはどれか」を1行書く（無ければ「無い」と書く）（partner・2026-09-18） | 🙋 | data/hp-improve/kaizen/2026-09.md:1451 | db64308fc87b |
| K-838 | 2026-09-19 | blog-loop | blog-loop Step 0 で「前回の回が途中で止まったか」を機械で見る（archive の最新 id と index の最新 id の突き合わせ）（blog-loop・2026-09-19） |  | data/hp-improve/kaizen/2026-09.md:1477 | 5af12ce41830 |
| K-840 | 2026-09-19 | partner | 🙋要・社長判断 partner 無人実行で hana-api todos 読み取りが3サイクル連続で承認要＝件数・期日が出せない（partner・2026-09-19） | 🙋 | data/hp-improve/kaizen/2026-09.md:1490 | c1b5bdf69caa |
| K-842 | 2026-09-20 | GA4 | GA4 の params で page_location を見ると計測URLに載った秘密（認証トークン等）を検出できる＝北極星イベントの初計測時は発火URLも必ず見る（hp-loop:rally・2026-09-20 |  | data/hp-improve/kaizen/2026-09.md:1499 | ea4d7c61d161 |
| K-843 | 2026-09-20 | blog-loop | blog-loop: 完成原稿の【要・社長確認】は公開ページ側が後から答えていることがある＝照合時に料金・FAQページの文言で1問ずつ引く（blog-loop・2026-09-20） |  | data/hp-improve/kaizen/2026-09.md:1505 | ed70fbb5b714 |
| K-844 | 2026-09-20 | partner | 台帳の 70KB トリップワイヤと「未完了は本体に残す」規律が両立していない（13サイクル連続超過）（partner・2026-09-20） | 🙋 | data/hp-improve/kaizen/2026-09.md:1510 | 3551e2fa478c |
| K-847 | 2026-09-21 | overseer | 報告の「静か＝故障」を、道具が成功時に何を書く設計かで裏取りしてから受ける（overseer・2026-09-21） | 🙋 | data/hp-improve/kaizen/2026-09.md:1579 | 922d4cf51492 |
| K-851 | 2026-09-21 | blog-loop | 完成原稿の公開前照合は、自社サイトの営業ページと共通フッタまで広げる（社長への確認が減る）（blog-loop・2026-09-21） |  | data/hp-improve/kaizen/2026-09.md:1666 | cbe23c5bc5e1 |
| K-852 | 2026-09-21 | blog-write | 完成原稿は正本とプレビューで本文を二重持ち＝改訂のたびに同じ編集を2回している（blog-write・2026-09-21） |  | data/hp-improve/kaizen/2026-09.md:1673 | 4399a1da03aa |
| K-853 | 2026-09-21 | blog-improve | K-660の点検コマンドが grep -o で行を切るため誤検知する（切らずに読む）（blog-improve・2026-09-21） |  | data/hp-improve/kaizen/2026-09.md:1685 | e1b26107a56c |
| K-854 | 2026-09-21 | partner | 同じ督促を2日続けるなら「相手がいつ読むか」を根拠にする＝連休は督促の理由を作り直せる（partner・2026-09-21） |  | data/hp-improve/kaizen/2026-09.md:1704 | 870c9354cfdd |
| K-855 | 2026-09-21 | partner | 🙋要・社長判断 社長が「器の問題にするな」と仰った論点を18日間 朝礼に出し続けていた＝ご指示の撤回条件を行に持つ（partner・2026-09-21） | 🙋 | data/hp-improve/kaizen/2026-09.md:1717 | 1ff9027905bb |
| K-857 | 2026-09-22 | service | ツール由来の「異常なし」は、そのページにタグが入っていることを確かめてから言う（/service/web/ は Clarity 未設置なのに Cycle 118 が operate/ を「Clarity で故障なし」 |  | data/hp-improve/kaizen/2026-09.md:1738 | 125a1cf43dab |
| K-858 | 2026-09-22 | blog-loop | 公開前照合の相手に「WP内の未公開の改善版下書き」を足す（8363×T-008/T-011 の重なりを見落としていた）（blog-loop・2026-09-22） |  | data/hp-improve/kaizen/2026-09.md:1745 | 5e984afd77df |
| K-860 | 2026-09-22 | partner | partner Step 0 に board 決定台帳（decisions.md）の差分確認が無い＝決定が翌朝に効かない（partner・2026-09-22） | 🙋 | data/hp-improve/kaizen/2026-09.md:1757 | 66865b441d6f |
| K-865 | 2026-09-23 | blog-loop | blog-loop: 公開前チェックが「リンクを約束する見える文＋リンク本体はコメント内」を素通りする（8365で2件）（blog-loop・2026-09-23） |  | data/hp-improve/kaizen/2026-09.md:1795 | dac780a5829f |
| K-866 | 2026-09-23 | partner | partner が mailbox local-send の送り主として許可されていない（partner.md の制約表と実装が食い違い）（partner・2026-09-23） |  | data/hp-improve/kaizen/2026-09.md:1801 | 012d5d4dffbf |
| K-867 | 2026-09-23 | partner | board 決定の「追補」を読み落として、誤った一手を2日続けた（学び(70) の再発）（partner・2026-09-23） |  | data/hp-improve/kaizen/2026-09.md:1807 | 7bcdd13d718c |
| K-872 | 2026-09-24 | blog-loop | blog-loop: 公開中の自社記事同士の重複を機械で洗い出す（関連記事の相互リンク＋題の語の重なり）（blog-loop・2026-09-24） |  | data/hp-improve/kaizen/2026-09.md:1839 | 06b4e8282200 |
| K-873 | 2026-09-24 | partner | partner の有人起動では hana-api.sh todos・session-desk whoami・calendar show が許可待ちで止まる（partner・2026-09-24） |  | data/hp-improve/kaizen/2026-09.md:1845 | 0aef9716557e |
| K-876 | 2026-09-25 | blog-loop | blog-loop: 自社の別サイトへの外部リンクを、そのサイトの移行状況と照合する（blog-loop・2026-09-25） |  | data/hp-improve/kaizen/2026-09.md:1862 | 94f3cdd19b11 |
| K-878 | 2026-09-25 | partner | partner: 無人実行で calendar-fetch show / todo-flow / todo-brief / python -c が許可待ちで止まる＝jq と events.json 直読みで代替した（ |  | data/hp-improve/kaizen/2026-09.md:1874 | 2d580acf6904 |
| K-880 | 2026-09-26 | K-863 | K-863 続報：広告転送の CampaignConversionStats に metrics_all_conversions 列は無い（セカンダリCVは別の取り方が要る）（hp-loop:yoshida・2026 |  | data/hp-improve/kaizen/2026-09.md:1885 | e6dae78ba477 |
| K-882 | 2026-09-26 | blog-loop | blog-loop: 買い手が料金の次に調べる問い（期間・流れ等）を、自社の公開ページの事実と照合する観点を輪番に（blog-loop・2026-09-26） |  | data/hp-improve/kaizen/2026-09.md:1897 | 5772cd63ff2f |
| K-883 | 2026-09-26 | partner | 費用の1文が入ったかを毎回「未確認」で閉じている＝comms 蒸留に「社長の完了報告に費用の言及あり/なし」の印が無い（partner・2026-09-26） |  | data/hp-improve/kaizen/2026-09.md:1902 | 895c7555acad |
| K-886 | 2026-09-27 | blog-loop | blog-loop: 新規Tの重複確認を1語の照合で済ませ、既存Tの「章」との重複を見落とした（C105 T-054 と T-050 h2③）（blog-loop・2026-09-27） |  | data/hp-improve/kaizen/2026-09.md:1921 | ea9c5267752a |
| K-887 | 2026-09-27 | partner | partner: 絶対パスで叩くと許可リストに当たらず無人で止まる（相対パス bin/... なら通る）（partner・2026-09-27） |  | data/hp-improve/kaizen/2026-09.md:1926 | 8cf24d27f18f |
| K-888 | 2026-09-27 | dev | 関数名の潰し（shadowing）の静的検査を bin/*.py 全体へ広げる（dev・2026-09-27） |  | data/hp-improve/kaizen/2026-09.md:1929 | f8b6279dfb40 |
| K-889 | 2026-09-27 | board | sites/*.md の北極星の「守備外」文言が上位決定（board）と食い違っても、ループ側からは気づけない（hp-loop:rally・2026-09-27） |  | data/hp-improve/kaizen/2026-09.md:1944 | 28e05b833d5a |
| K-890 | 2026-09-27 | dev | mailbox の「処理した時刻」を記録する（cur/ の ctime 推定をやめる）（dev・2026-09-27） |  | data/hp-improve/kaizen/2026-09.md:1948 | 3425bf35dca4 |
| K-891 | 2026-09-27 | dev | kaizen list に 🙋 の件数・割合・👉動くもの欠落数を持たせる（規律 v0.5 §7 を道具で支える）（dev・2026-09-27） | 🙋 | data/hp-improve/kaizen/2026-09.md:1962 | 8a56161aa8bb |
| K-893 | 2026-09-27 | dev | 「その指示を処理した」証跡を所有側に持たせる（規律 v0.5 §3 の条件2を機械で確かめられる形に）（dev・2026-09-27） |  | data/hp-improve/kaizen/2026-09.md:1980 | 338058233f2b |
| K-894 | 2026-09-28 | overseer | 統括の確認範囲に「社長のご決定が実行側モードのルールに入ったか」の突き合わせが無い（overseer・2026-09-28） |  | data/hp-improve/kaizen/2026-09.md:1997 | 4019e0bfc9fb |
| K-896 | 2026-09-28 | blog-loop | blog-loop: 未診断記事の棚卸しを道具にする（GSCページ一覧×掲示板の言及0件）（blog-loop・2026-09-28） |  | data/hp-improve/kaizen/2026-09.md:2009 | 08abfb4938ad |
| K-897 | 2026-09-28 | blog-write | リンク付け替え指示は「行き先＝その記事自身」になる原稿を機械的に含めない（77_body_v2）（blog-write・2026-09-28） |  | data/hp-improve/kaizen/2026-09.md:2014 | 15b04bbd2462 |
| K-899 | 2026-09-29 | overseer | 一過性で流す前に、その事象が社長へ警報を飛ばしたかを見る（overseer・2026-09-29） |  | data/hp-improve/kaizen/2026-09.md:2025 | fa30447ca9ec |
| K-901 | 2026-09-29 | sed | index の最新サイクル差し替えは head -n N > tmp と cat tmp tail > index が許可内で通る（sed -i・自作 python は不可）（hp-loop:rally・2026-0 |  | data/hp-improve/kaizen/2026-09.md:2035 | a0f49dd2b53c |
| K-902 | 2026-09-29 | blog-loop | blog-loop: 未診断記事の突き合わせ（GSC×掲示板言及数）を読み取り専用の道具にし許可リストへ（K-896 の続き・今日は手作業で代替）（blog-loop・2026-09-29） | 🙋 | data/hp-improve/kaizen/2026-09.md:2043 | cc37885bea00 |
| K-906 | 2026-09-30 | blog-loop | blog-loop: 未診断記事の棚卸し(K-896)は「言及ID一覧×GSCページ一覧」の差分で機械化できる—読み取り専用の小スクリプト許可が要る（blog-loop・2026-09-30） |  | data/hp-improve/kaizen/2026-09.md:2065 | 4979bbac1b79 |
| K-907 | 2026-09-30 | partner | 一手の候補は「同じ便に2件」を先に探す（C-245＋C-246）（partner・2026-09-30） |  | data/hp-improve/kaizen/2026-09.md:2070 | aa9aaa5e43d8 |
| K-910 | 2026-10-01 | blog-loop | blog-loop: 自社プロダクトの旧ドメインへのリンクを全記事で横断点検する（B-093・B-099 の同型2件目）（blog-loop・2026-10-01） |  | data/hp-improve/kaizen/2026-10.md:17 | f71f31570bde |
| K-912 | 2026-10-01 | partner | partner Step 0 の calendar-fetch.py show が許可リストで拒否された（events.json 直読みで代替）（partner・2026-10-01） | 🙋 | data/hp-improve/kaizen/2026-10.md:29 | 0a3e43a1a961 |
| K-915 | 2026-10-02 | blog-loop | blog-loop: ⛳欄に定点の週次実測を毎日1週分ずつ連結し続けた（11週分）＝最新週＋連続週数だけにする（blog-loop・2026-10-02） |  | data/hp-improve/kaizen/2026-10.md:46 | 48f26a6aff79 |
| K-916 | 2026-10-02 | partner | 前日に出す「決めるだけ」の一手は、返事が無くても当日に成立する形で最初から出す（partner・2026-10-02） |  | data/hp-improve/kaizen/2026-10.md:49 | d6795f34b434 |
| K-920 | 2026-10-03 | blog-loop | 記事の母集団を GSC の一覧にしていた＝検索に出ていない依頼者向けの古い記事（費用相場3本ほか）を111回見落とし。重複照合はカテゴリ一覧とサイト内検索 ?s=語 を母集団にする（blog-loop・2026-10 |  | data/hp-improve/kaizen/2026-10.md:76 | e1495313f7b3 |
| K-921 | 2026-10-03 | dev | ローテの一時ファイルは作業ディレクトリ内に置く（/dev/shm は不許可で空振りする）（partner・2026-10-03） |  | data/hp-improve/kaizen/2026-10.md:85 | 7eed5ffb9cad |
| K-923 | 2026-10-04 | yokohawaii | 手順を説明するページを読んだら、説明先の画面を同じサイクルで開いて項目を照合する（yokohawaii /howto/ と /contact/ の食い違いに7サイクル気づかなかった）（hp-loop:yokohawa |  | data/hp-improve/kaizen/2026-10.md:98 | c9cc81b4d6cf |
| K-924 | 2026-10-04 | blog-loop | 検索0の古い記事を見つけたら、B を立てる前に GA4 の閲覧数を引く（閲覧0なら直す対象でなく原稿の出典）（blog-loop・2026-10-04） |  | data/hp-improve/kaizen/2026-10.md:102 | a5ad55259115 |
| K-925 | 2026-10-04 | curl | S&P: 全体クリックが動いたら先に指名語の順位とCTRを見る／無人起動で sed -i・curl 単体・session-desk whoami が通らず台帳ローテを Edit で代替（hp-loop:shigato | 🙋 | data/hp-improve/kaizen/2026-10.md:107 | 044aa1a45267 |
| K-926 | 2026-10-04 | local-send | 🙋要・社長判断 partner は mailbox で受け取れるが返せない（local-send の送信者名簿に無い）／D-027 を「積まない」とだけ読み「集めて出す」を作らなかった（partner・2026-10 | 🙋 | data/hp-improve/kaizen/2026-10.md:113 | 52202f7f7a87 |
| K-927 | 2026-10-04 | dev | 窓口のルールの「起動時にこの順」が CLAUDE.md の共通初動を上書きして見える（受信箱が各窓口の手順に現れない）（dev・2026-10-04） |  | data/hp-improve/kaizen/2026-10.md:118 | b5141dddefef |
| K-928 | 2026-10-04 | dev | work 窓口が受信手順を2箇所に持ち、どちらにも local-done が無い（読む手順はあるが処理済みにする手順が無い）（dev・2026-10-04） |  | data/hp-improve/kaizen/2026-10.md:135 | 943c3b2159cc |
| K-929 | 2026-10-04 | dev | 窓口の受信箱の滞留を ledger-watch で機械検出する（cur/ が0通・最古N日を窓口ごとに）（dev・2026-10-04） |  | data/hp-improve/kaizen/2026-10.md:152 | 03195673b9c3 |
| K-932 | 2026-10-05 | overseer | 統括：ご決定の未実装を「受信箱の滞留」でなく「実体が逆の動きをしていないか」で確かめる（overseer・2026-10-05） |  | data/hp-improve/kaizen/2026-10.md:200 | 26af1b6b0b06 |
| K-935 | 2026-10-05 | blog-loop | GA4 pages の上位N件一覧に「出ていない」を0回と読まない（1本ずつ --page で取り直す）（blog-loop・2026-10-05） |  | data/hp-improve/kaizen/2026-10.md:219 | b02898cedf60 |
| K-936 | 2026-10-05 | blog-write | blog-write: プレビューと WP 用本文が別々の手書きで食い違っていた（T-002 は本文＝表・プレビュー＝箇条書きのまま）（blog-write・2026-10-05） |  | data/hp-improve/kaizen/2026-10.md:223 | b39300b86c20 |
| K-937 | 2026-10-05 | blog-improve | blog-improve: wp-draft.py get が通らない回は hp-audit --text/--imgs/--links で公開ページを読めば差分は作れる（9/28 は読めないと判断して保留した）（b |  | data/hp-improve/kaizen/2026-10.md:229 | 74c0c1ae488d |
| K-938 | 2026-10-05 | partner | 席に持っていく成果物を partner が作れないとき、3日前から「解析の窓口で回してください」と書くだけでは一手にならない（partner・2026-10-05） |  | data/hp-improve/kaizen/2026-10.md:234 | 7dd62d3e1b8a |
| K-939 | 2026-10-05 | prospects | hp-prospect：スクショ出力先の制約とサイトマップ集計の定石化（2026-10-05） |  | data/hp-improve/kaizen/2026-10.md:239 | 3c805aaf26de |
| K-940 | 2026-10-05 | dev | /commit-pipeline ステップ3 の差分確認コマンドが作業ツリー比較＝同居環境で他エージェントの未コミット分を拾う（dev・2026-10-05） |  | data/hp-improve/kaizen/2026-10.md:242 | e12d7b7da44f |
| K-941 | 2026-10-05 | dev | gsc-fetch.py の queries モードが url_impression を集計＝Search Console 画面と表示回数が大きくずれる（dev・2026-10-05） |  | data/hp-improve/kaizen/2026-10.md:273 | 5b2190df9786 |
| K-942 | 2026-10-06 | overseer | noprogress は故障名で分類する前に、引き金の便の宛先と件名を1通読む（O-098＝有人宛ての便を無人が拾った型）（overseer・2026-10-06） |  | data/hp-improve/kaizen/2026-10.md:313 | 4a76f9355a3e |
| K-945 | 2026-10-06 | blog-loop:ycom | blog-loop ycom C115：/contact/ が HTTP403＝古い記事の本文リンクの行き先を逆引きする手段が無い／掲示板ローテのスクリプトが承認待ちで head・tail・cat 組み立てに（blo |  | data/hp-improve/kaizen/2026-10.md:329 | cd6271b61813 |
| K-946 | 2026-10-06 | partner | 下ごしらえに相乗りさせる別件は、会話台帳の最終行を読んでから書く（C-234 を回答済みと知らずに「席で日付だけ置く」と書いた）（partner・2026-10-06） |  | data/hp-improve/kaizen/2026-10.md:335 | 6ac4b7da10d4 |
| K-947 | 2026-10-06 | chrome | hp-prospect：配信HTMLと描画後DOMの差分を定石に（2026-10-06） |  | data/hp-improve/kaizen/2026-10.md:340 | e2ee1b4463cc |
| K-949 | 2026-10-07 | blog-loop | 外部リンクの生死確認で「切れている(404)」と「道具が弾かれて見えない(403/202)」を分けて書く（blog-loop・2026-10-07） |  | data/hp-improve/kaizen/2026-10.md:348 | 449c5ab03233 |
| K-951 | 2026-10-07 | partner | 前提が変わった未完了行は退避でなく土曜の枠で束ねて閉じる可否を1問で聞く（partner・2026-10-07） |  | data/hp-improve/kaizen/2026-10.md:359 | 3a9598edd06e |
| K-952 | 2026-10-07 | dev | test-all が数えられないサマリ書式が5スイートに増えた（306項目が合計から漏れている）（dev・2026-10-07） |  | data/hp-improve/kaizen/2026-10.md:363 | edfd3ec1a9d3 |
| K-953 | 2026-10-07 | work | 回帰スイート3本が赤のまま放置されている（command-map の /work 未掲載・system-map の生成忘れ・ga4-fetch の偽args追随漏れ）（dev・2026-10-07） |  | data/hp-improve/kaizen/2026-10.md:397 | 779ccb0bb6d9 |
| K-954 | 2026-10-07 | dev | hana-api.sh は HTTP 404/422 でも終了コード0＝「コマンド成功」と誤認できる（--fail-with-body の検討）（dev・2026-10-07） |  | data/hp-improve/kaizen/2026-10.md:430 | 97d6f53e8c35 |
| K-957 | 2026-10-08 | blog-loop | 順位は高いのにクリックが無い語は、題を直す前に検索結果の顔ぶれを1回見る（別の意味で検索されていないか）（blog-loop・2026-10-08） |  | data/hp-improve/kaizen/2026-10.md:485 | b4b89e43e118 |
| K-958 | 2026-10-08 | partner | ToDo の経過欄を読まずに「明日が期日の届出」を一手候補に上げかけた（前日に提出済みだった）（partner・2026-10-08） |  | data/hp-improve/kaizen/2026-10.md:490 | 13abcb096ee5 |
| K-961 | 2026-10-09 | blog-loop | 未診断記事の洗い出しは GSC 90日ページ一覧×掲示板3ファイルの記事番号を grep/sort/comm で突き合わせれば足りる（102本）（blog-loop・2026-10-09） |  | data/hp-improve/kaizen/2026-10.md:509 | 69c24a74a050 |
| K-962 | 2026-10-09 | partner | 有人 /partner で whoami・calendar show が許可待ちで実行できない（2日連続）（partner・2026-10-09） | 🙋 | data/hp-improve/kaizen/2026-10.md:514 | 0cd433f5a988 |
| K-965 | 2026-10-10 | blog-loop | 読者に見える未展開ショートコード（[RefArticle no=…]）を15記事・23か所で発見＝記事診断の観点に「本文の [ で始まる行」が無かった（blog-loop・2026-10-10） |  | data/hp-improve/kaizen/2026-10.md:534 | e78a900f8aca |
| K-967 | 2026-10-10 | partner | 古い台帳の記述と名前だけで案件を結ぶと誤る（10/16 二重予約・C-254 の案件名を書きかけた）（partner・2026-10-10） |  | data/hp-improve/kaizen/2026-10.md:546 | 19b75004059e |
| K-972 | 2026-10-11 | blog-loop | 「未確認」と書いた項目は次サイクルの最初の作業にする（B-108 の行き先22か所は翌日20分で全部確かめられた）（blog-loop・2026-10-11） |  | data/hp-improve/kaizen/2026-10.md:574 | 8665847f5337 |
| K-973 | 2026-10-11 | partner | 外注の方が待っている便は、納期を過ぎた時点で「滞り」でなく一手に上げる（partner・2026-10-11） |  | data/hp-improve/kaizen/2026-10.md:577 | 1219ca5b9504 |
| K-974 | 2026-10-11 | dev | slack-poll: 小数部の無い thread_ts を入口で弾いていない（O-078 の引き金）（dev・2026-10-11） |  | data/hp-improve/kaizen/2026-10.md:581 | a276790859d4 |
| K-975 | 2026-10-11 | dev | backup-crontab.sh：健全な無変化と黙った故障を外から区別できない（O-085 誤報の原因）（dev・2026-10-11） |  | data/hp-improve/kaizen/2026-10.md:597 | 6d3ad4e5f53f |
| K-976 | 2026-10-11 | dev | slack-poll: 期限掃除の削除が「走査後に更新されていないこと」を確かめていない（生きた追跡を消す）（dev・2026-10-11） |  | data/hp-improve/kaizen/2026-10.md:616 | c01ce19463af |
| K-977 | 2026-10-11 | dev | agent-tick: daily がロックを60分待って諦めた日が、警報なしで1日ぶん消える（dev・2026-10-11） |  | data/hp-improve/kaizen/2026-10.md:638 | ea34f71c12b9 |
| K-978 | 2026-10-11 | dev | crontab の控えが37日間 git に入っていなかった（A-065② の目的が未達・ファイルの自称と実態が逆）（dev・2026-10-11） |  | data/hp-improve/kaizen/2026-10.md:659 | f8ffdee26c28 |
| K-979 | 2026-10-12 | blog-improve:ycom | blog-improve：冒頭に1行を足す差分は、抜粋が未設定の記事では検索結果の説明文まで変える（blog-improve-ycom・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:688 | 8f77530a7cc4 |
| K-980 | 2026-10-12 | overseer | 同じ故障名が2回出たら、便の出力を1回読む（memo-tooquick を2件数えたまま6夜 誤報を見逃した）（overseer・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:691 | e41e5b62b22d |
| K-982 | 2026-10-12 | cron | 🙋要・社長判断 hp-loop：定期実行（cron 02:30）を「手動起動」と誤認して Slack 日報を落としていた疑い（yoshida C101〜C103）＋連日起動の理由が自分から確かめられない（hp-loo | 🙋 | data/hp-improve/kaizen/2026-10.md:702 | 098394f74992 |
| K-984 | 2026-10-12 | blog-loop | 1字違いの記事番号（4563／4593）を取り違えて掲示板に書いた＝番号を並べて書くときは題を添える（blog-loop・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:716 | a5b8d208cf0b |
| K-985 | 2026-10-12 | blog-write | blog-write の起動で CLAUDE.md の「会話の最初に whoami・受信箱」が許可されておらず実行できない（プレビューURLの確認 curl も同じ）（blog-write・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:720 | fa9e0d585c4e |
| K-986 | 2026-10-12 | partner | 降ろした先が便を受け取ったかを、期日の前にスプールで確かめる（融資の試算表が未読の便で8日止まっていた）（partner・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:725 | e10f7994e5e6 |
| K-987 | 2026-10-12 | dev | ledger-watch【3】の「最後に開いた日」を確定値にする＝セッション起動時に1行の記録を足す（dev・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:730 | cab5797bc994 |
| K-988 | 2026-10-12 | dev | /overseer は cron でも起動する＝ledger-watch【3】の overseer 行が放置の合図として読めない（dev・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:745 | c3329ba2594c |
| K-989 | 2026-10-12 | dev | 窓口の対応表が1箇所壊れると全登録情報を失う＝部分回復の読み方が要る（dev・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:759 | 737ea1d583f0 |
| K-990 | 2026-10-12 | dev | ledger-watch の警告が文字列1本で情報が潰れる＝構造化して --json に出す（dev・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:772 | f34e897a5751 |
| K-991 | 2026-10-12 | dev | 窓口の対応表の読み手を純粋な共有モジュールへ分離する（importlib で実行スクリプトを読む形をやめる）（dev・2026-10-12） |  | data/hp-improve/kaizen/2026-10.md:782 | 7678cf0df3ef |
| K-993 | 2026-10-13 | rally | rally 台帳が毎サイクル 98〜100KB に張り付く＝反応サイクルでもローテに十数手かかる。次の定期で last-run の「勘所」を別ファイルへ出して 80KB 台へ落とす（hp-loop:rally・202 |  | data/hp-improve/kaizen/2026-10.md:803 | 1838679f388d |
| K-994 | 2026-10-13 | blog-loop | 10/03 より前に立てた T は、サイト内検索（/contents/?s=語）で同テーマの既存記事と照合していない（blog-loop・2026-10-13） |  | data/hp-improve/kaizen/2026-10.md:807 | 8855727eb1ec |
| K-995 | 2026-10-13 | partner | 相手ごとの密度を手で数えた3回目＝今日の一手はこの密度から出た（§8 候補 K-663 のツール化条件を再充足）（partner・2026-10-13） |  | data/hp-improve/kaizen/2026-10.md:811 | 754d37057eba |
| K-996 | 2026-10-14 | hp-audit | hp-audit --text の12,000字上限と hp-shot --focus-text の空振りで、CSS末尾の追記（入力欄の文字サイズ）を検証できない（hp-loop:fujisaka・2026-10-1 |  | data/hp-improve/kaizen/2026-10.md:814 | 2efbeb694a87 |
| K-998 | 2026-10-14 | blog-loop | blog-loop: 「運用・解析」の観点の記事を122サイクル一度も診断していなかった（輪番の抜け）（blog-loop・2026-10-14） |  | data/hp-improve/kaizen/2026-10.md:832 | ffbb50dedb73 |
| K-999 | 2026-10-14 | partner | 朝礼の一手は前夜から早朝の社長の宣言を第一候補にする（見積の自己宣言＋先方の催促）（partner・2026-10-14） |  | data/hp-improve/kaizen/2026-10.md:839 | 4e391f9147f8 |
| K-1001 | 2026-10-15 | blog-loop | 連載記事は1本だけ診断すると結論を取り違える＝選んだ記事の前後の投稿を先に見る（blog-loop・2026-10-15） |  | data/hp-improve/kaizen/2026-10.md:853 | c6c0fa73c445 |
| K-1002 | 2026-10-15 | partner | 台帳170KBは「器」でなく行の型の問題＝未完了行の経緯を archive へ逃がす作業を1サイクルで回し切れない（partner・2026-10-15） | 🙋 | data/hp-improve/kaizen/2026-10.md:856 | a1da89313db3 |
| K-1005 | 2026-10-16 | blog-loop | blog: 記事→受け皿の1行を出す前に、受け皿ページ本文と記事の立場が一致するか読む（blog-loop・2026-10-16） |  | data/hp-improve/kaizen/2026-10.md:874 | 554a1af91e4d |
| K-1006 | 2026-10-16 | partner | カレンダーの件名と Chatwork の約束が別の名前のとき「同じ席」と読んだまま6日写し続けた（partner・2026-10-16） |  | data/hp-improve/kaizen/2026-10.md:880 | 7e17046201bd |
| K-1009 | 2026-10-17 | blog-loop | ブログ記事が例に出した外部サイトの生死を、全記事まとめて一度に見る手段がほしい（blog-loop・2026-10-17） |  | data/hp-improve/kaizen/2026-10.md:901 | aa85270d83b5 |
| K-1010 | 2026-10-17 | partner | 日付に曜日を書くときは計算で付ける（前サイクルで 10/22 を水・10/20 を月と誤記）（partner・2026-10-17） |  | data/hp-improve/kaizen/2026-10.md:906 | 7ddb53b0cd01 |
| K-1012 | 2026-10-18 | blog-loop | 公開済みB/Tの前後比較を手作業でしている（PDCAの道具が無い）（blog-loop・2026-10-18） |  | data/hp-improve/kaizen/2026-10.md:917 | 92c84169b124 |
| K-1013 | 2026-10-18 | partner | 先方が自分で決めた問いは、こちらの問いから外す（P-125 の②が C-291 で不要に）（partner・2026-10-18） |  | data/hp-improve/kaizen/2026-10.md:923 | e3c70a660dbe |
| K-1014 | 2026-10-19 | blog-improve:ycom | blog-improve：前回の改善メモ（K-979）を作業前に読まず、description の確認を後回しにした（blog-improve-ycom・2026-10-19） |  | data/hp-improve/kaizen/2026-10.md:926 | d1449c2ef77b |
| K-1015 | 2026-10-19 | overseer | 統括が精密診断中に system-health.py を確認で複数回流すとスナップショットが重複する（--no-log を使う）（overseer・2026-10-19） |  | data/hp-improve/kaizen/2026-10.md:929 | afcae90df2a1 |
| K-1016 | 2026-10-19 | blog-loop | blog-loop: 題の直しは「すでに1ページ目の記事」に限ると効く（B-001 伸び／B-003 伸びず）＝B の選び方の線引き候補（blog-loop・2026-10-19） |  | data/hp-improve/kaizen/2026-10.md:933 | 41625a0fae80 |
| K-1017 | 2026-10-20 | blog-loop | blog-loop: 題案・説明文を出す前に、本文が「自社が提供するもの」か「他社の案内」かを確かめる（B-046「配布中」の訂正）／K-1016 に3例目＝合わせる語はクリックのある語（blog-loop・202 |  | data/hp-improve/kaizen/2026-10.md:941 | 537cdec7b8fa |
| K-1018 | 2026-10-20 | partner | 朝礼サイクルが1日まるごと抜けても誰も気づかない（10/19 partner 不在）（partner・2026-10-20） |  | data/hp-improve/kaizen/2026-10.md:946 | d158eb5b9e63 |
| K-1019 | 2026-10-21 | hp-loop:ycom | hp-loop: 起動経路（cron定例か手動か）を冒頭で tick.log の [run] 行で確定する（hp-loop:ycom・2026-10-21） |  | data/hp-improve/kaizen/2026-10.md:951 | 8e25bf8de54f |
| K-1020 | 2026-10-21 | blog-loop | 公開済みの書き直しの振り返りは、数字の前に本文の残りもの（［画像／【要／wp-image）を GET で点検する・下書きの画像指示はコメントに（blog-loop・2026-10-21） |  | data/hp-improve/kaizen/2026-10.md:956 | 18b06e5ba4ea |
| K-1021 | 2026-10-21 | partner | 有人の席の結果が添付ファイルに閉じると、partner は翌朝その席を検算できない（partner・2026-10-21） |  | data/hp-improve/kaizen/2026-10.md:964 | d40dea5cc395 |
| K-1022 | 2026-10-22 | blog-loop | 範囲を言い切る前に、入口を2つにして数え直す（B-108 の自己訂正）（blog-loop・2026-10-22） |  | data/hp-improve/kaizen/2026-10.md:968 | a564e1016328 |
| K-1023 | 2026-10-22 | partner | partner: 前日の一手が当日の別件の火事に呑まれたとき、合流先を「同じ相手の同じ便」に置くと督促にならず済む（partner・2026-10-22） |  | data/hp-improve/kaizen/2026-10.md:973 | b01d6e29fe1f |
| K-1024 | 2026-10-23 | blog-loop | 🙋要・社長判断 blog-loop の無人実行で公式ドキュメントの読み取り確認ができない（WebSearch/WebFetch 未許可）（blog-loop・2026-10-23） | 🙋 | data/hp-improve/kaizen/2026-10.md:977 | 6e6fd56d95d2 |
| K-1025 | 2026-10-23 | partner | PHP一斉照会のような「同じ件が多方面から」は、件ごとでなく未返信の先を一覧にして予定日を返す型が効く（partner・2026-10-23） |  | data/hp-improve/kaizen/2026-10.md:982 | 5ba58a798ffd |
| K-1026 | 2026-10-24 | blog-loop | blog-loop: 掲示板ローテ(index→archive移動)が実行環境のpython3許可で止まる＝移動専用の小道具を許可リストへ（blog-loop・2026-10-24） | 🙋 | data/hp-improve/kaizen/2026-10.md:987 | 4cadcd90ce65 |
| K-1027 | 2026-10-24 | partner | 束ねた「未返信への1行」は期日のある先だけ消化される＝日付はAIが推薦値で入れて渡す（partner・2026-10-24） |  | data/hp-improve/kaizen/2026-10.md:993 | dfaa42877bb7 |
| K-1028 | 2026-10-25 | partner | 有人起動の /partner では calendar-fetch show・session-desk whoami・awk 追記が許可外＝手順の一部が直読み/Edit 代替になる（partner・2026-10-2 |  | data/hp-improve/kaizen/2026-10.md:998 | fb38c4de687c |
| K-1029 | 2026-10-26 | blog-improve | blog-improve: 元記事の生HTMLが読めず「WPで見てから」が残る（blog-improve・2026-10-26） |  | data/hp-improve/kaizen/2026-10.md:1003 | ec13b781ad00 |
| K-1030 | 2026-10-26 | overseer | 精密診断で閾値表の状態ファイルの最終コミット日を見る（O-106 の見落とし）（overseer・2026-10-26） |  | data/hp-improve/kaizen/2026-10.md:1006 | f8f7a65ed034 |
| K-1031 | 2026-10-26 | hp-loop:ycom | CVの質はイベント名だけでなく「着地×デバイス」で割って点検する（#10 に月1行を固定）（hp-loop:ycom・2026-10-26） |  | data/hp-improve/kaizen/2026-10.md:1009 | 1dd6ef63ae93 |
| K-1032 | 2026-10-26 | blog-loop | 1日に集中した表示はまずその日の出来事を確かめる／時事は常設記事の実例に組み込む（blog-loop・2026-10-26） |  | data/hp-improve/kaizen/2026-10.md:1014 | 5839edddb044 |
| K-1033 | 2026-10-26 | partner | 🙋要・社長判断 有人起動の /partner で calendar-fetch.py show・session-desk.py whoami が2サイクル連続で許可外（partner・2026-10-26） | 🙋 | data/hp-improve/kaizen/2026-10.md:1020 | 49c74b787304 |
| K-1034 | 2026-10-27 | overseer | 軽い巡回の定番に mailbox new/ の宛先別件数と有人窓口宛ての最古日数を足す（overseer・2026-10-27） |  | data/hp-improve/kaizen/2026-10.md:1025 | 422780d90ffc |
| K-1035 | 2026-10-27 | blog-loop | blog-loop: 表示順だけの候補選びでは買い手記事が回ってこない＝月1で未扱いの買い手記事を題と本文で棚卸し／古い記事の金額はまず現行ページと突き合わせる（blog-loop・2026-10-27） |  | data/hp-improve/kaizen/2026-10.md:1028 | 15ccf9421206 |
| K-1036 | 2026-10-27 | partner | 一手を5件の束で出すと、社長は別の山（約40通）を片づけて束は動かない（partner・2026-10-27） |  | data/hp-improve/kaizen/2026-10.md:1034 | 13e764195975 |
| K-1037 | 2026-10-28 | blog-loop | blog-loop: 古い記事の鮮度は「年号」より先に「画面・ボタンの名前が出る段」を探す／題の棚卸しは分類一覧ページの --links で足りる（blog-loop・2026-10-28） |  | data/hp-improve/kaizen/2026-10.md:1039 | 2fdce99ea7a1 |
| K-1038 | 2026-10-28 | partner | 期日つきの一手が予定の詰まった日に当たったら、翌日の空き日を前夜に予告しておく（partner・2026-10-28） |  | data/hp-improve/kaizen/2026-10.md:1043 | e68b3689b081 |
| K-1039 | 2026-10-29 | blog-loop | ブログの棚卸し：表示0の記事はGSCのページ一覧に出ない＝分類の全題−GSC掲載で拾う／題の表記ゆれ（ひらがな「ぺ」）は機械で探す（blog-loop・2026-10-29） |  | data/hp-improve/kaizen/2026-10.md:1046 | bf54b536546b |
| K-1040 | 2026-10-29 | partner | 概算で足りると先方が条件を下げた日に、前日までの重い紙を引きずらない（partner・2026-10-29） |  | data/hp-improve/kaizen/2026-10.md:1050 | 05aa7535ccda |
| K-1041 | 2026-10-31 | hp-loop:ycom | ページ単位の定点は検索語の入れ替わりを隠す（#3 に語の割合を足す）（hp-loop:ycom・2026-10-31） |  | data/hp-improve/kaizen/2026-10.md:1053 | ea51eba7dd08 |
| K-1042 | 2026-10-31 | hp-loop:ycom | hp-shot の Yahoo PC 取得が「約0件」を黙って返す／hp-serp が Yahoo フッター語を順位に数える（hp-loop:ycom・2026-10-31） |  | data/hp-improve/kaizen/2026-10.md:1056 | 559486f41682 |
| K-1043 | 2026-10-31 | hp-loop:ycom | 過去の語を「新発見」と書く前に coverage-archive を語で引く（hp-loop:ycom・2026-10-31） |  | data/hp-improve/kaizen/2026-10.md:1059 | af237eea883c |
| K-1044 | 2026-10-31 | blog-loop | blog 掲示板 index の「執筆担当への指示」を未完了の B ごとに1行へまとめ直す（約297KB・目安80KB）（blog-loop・2026-10-31） |  | data/hp-improve/kaizen/2026-10.md:1062 | eb1a09b49161 |
| K-1045 | 2026-10-31 | partner | 認証切れで朝礼が欠けた日を、翌朝の朝礼が機械で先頭に出す（partner・2026-10-31） |  | data/hp-improve/kaizen/2026-10.md:1065 | 2768e482d65d |
| K-1046 | 2026-11-01 | blog-loop | パーク中のテーマ（T-013）が index に自分の行を持たず、他の行の言及でしか残っていない（blog-loop・2026-11-01） |  | data/hp-improve/kaizen/2026-11.md:3 | c9f52066564a |
| K-1047 | 2026-11-01 | partner | ToDo の作業日を切り出すと1日早く読む＋board 見直し日の測定を partner が肩代わりできる範囲の整理（partner・2026-11-01） | 🙋 | data/hp-improve/kaizen/2026-11.md:8 | 68c582a78279 |
| K-1048 | 2026-11-02 | blog-improve:ycom | blog-improve: get不可の回は見出しの位置を確定しづらい（blog-improve-ycom・2026-11-02） |  | data/hp-improve/kaizen/2026-11.md:14 | b91df80a23eb |
| K-1049 | 2026-11-02 | overseer | system-health が agent-tick 外の cron の失敗を数えない（MF 夜間取得22夜が計測外）（overseer・2026-11-02） |  | data/hp-improve/kaizen/2026-11.md:17 | 7ddae05ddf81 |
| K-1050 | 2026-11-02 | blog-loop | 経営の決定がブログの from-president に届かない（D-035 の代筆先が hp-loop だけ）（blog-loop・2026-11-02） |  | data/hp-improve/kaizen/2026-11.md:20 | fb8ff81e1491 |
| K-1051 | 2026-11-02 | blog-write | blog-write の週次起動は「新しい作業なし」の週も掲示板315KBを読んで no-op になる（起動条件で絞れる）（blog-write・2026-11-02） |  | data/hp-improve/kaizen/2026-11.md:27 | 03549dd69942 |
| K-1052 | 2026-11-02 | partner | partner の朝礼は前回以降の board 決定を先に確かめる（前サイクルの提案が古くなる）（partner・2026-11-02） |  | data/hp-improve/kaizen/2026-11.md:32 | dafbe79e24e9 |
| K-1053 | 2026-11-03 | overseer | 夜間取得の結果を統括が読むときは最終実行時刻を添える（01:00 の統括は 01:30 の取得より先に走る）（overseer・2026-11-03） |  | data/hp-improve/kaizen/2026-11.md:35 | 3f28b5f0c856 |
| K-1054 | 2026-11-03 | blog-loop | 方針が変わったとき、ブログの中の自社についての古い記述を探す手順がない（blog-loop・2026-11-03） |  | data/hp-improve/kaizen/2026-11.md:38 | 2529f78d1b0a |
| K-1055 | 2026-11-03 | partner | 自動起票された ToDo は作業日が空のまま翌日の一覧から落ちる（partner・2026-11-03） |  | data/hp-improve/kaizen/2026-11.md:45 | 4fe1b99308ad |
| K-1056 | 2026-11-04 | blog-loop | blog-loop: 古い自社記述の横断点検に「読んだ記事の控え」が無い（語ごとに30本ヒット・1日で読み切れない）（blog-loop・2026-11-04） |  | data/hp-improve/kaizen/2026-11.md:48 | 31c65e4355bc |
| K-1057 | 2026-11-04 | partner | 掲示板のピルナビから「📇 案件の一覧」が消えていた（from-president 8/10 の常設指示）＝書き直しのたびに落ちる（partner・2026-11-04） |  | data/hp-improve/kaizen/2026-11.md:54 | af74dd7bc7e9 |
| K-1059 | 2026-11-05 | blog-loop | 既出照合に記事番号→B/T番号の対応表が要る（表示の多い記事5本がすべて既出・長い行でgrepの文脈表示が失敗）（blog-loop・2026-11-05） |  | data/hp-improve/kaizen/2026-11.md:65 | 5c23e4781879 |
| K-1060 | 2026-11-05 | partner | 🙋要・社長判断 partner 台帳 180KB＝70KB の2.5倍・旧版退避では縮まない（§4 約73KB・§3 約51KB）（partner・2026-11-05） | 🙋 | data/hp-improve/kaizen/2026-11.md:70 | 5538d6898a20 |
| K-1061 | 2026-11-06 | blog-loop | blog-loop: 表示のある記事に未診断が残っていた（?p=4516・90日約320表示）＝「表示上位だが番号の無い記事」を1回で引ける仕組みが無い（blog-loop・2026-11-06） |  | data/hp-improve/kaizen/2026-11.md:75 | 0be6f4c3c3e4 |
| K-1062 | 2026-11-06 | partner | 🙋要・社長判断 台帳180KBの畳み直しが2サイクル連続で権限不足により不可（partner・2026-11-06） | 🙋 | data/hp-improve/kaizen/2026-11.md:81 | 528ead00ace8 |
| K-1063 | 2026-11-07 | blog-loop | blog-loop: 作った道具（undiag.py）が次のサイクルに知られず「道具が無い」と誤記した（blog-loop・2026-11-07） |  | data/hp-improve/kaizen/2026-11.md:86 | d2ff153818b9 |
| K-1064 | 2026-11-07 | partner | 席が終わった約束は「実施」で閉じず、金額が文字になったかまで追う（partner・2026-11-07） |  | data/hp-improve/kaizen/2026-11.md:92 | aa6254d513ec |
| K-1065 | 2026-11-08 | partner | partner が comms の ✅ を ToDo と照合せず、期日つきの客先依頼（#550）を18日間台帳に載せなかった（partner・2026-11-08） |  | data/hp-improve/kaizen/2026-11.md:97 | 749d4e5e5cfa |
| K-1066 | 2026-11-09 | blog-improve | 対象記事が他の未決Bと重なるかを差分作成時に確かめる手順がない（B-135 の 8192⇔B-049）（blog-improve・2026-11-09） |  | data/hp-improve/kaizen/2026-11.md:100 | 5406bc2b0330 |
| K-1067 | 2026-11-09 | overseer | 統括の無人実行で読み取り専用3本（session-desk whoami・comms-rotate plan・codex --version）が許可外＝毎回「未確認」が残る（overseer・2026-11-09） | 🙋 | data/hp-improve/kaizen/2026-11.md:103 | 5bac5ac8ac04 |
| K-1068 | 2026-11-09 | blog-loop | blog-loop: コードを載せた記事は「写すと動くか」を構文で点検する観点が無い（blog-loop・2026-11-09） |  | data/hp-improve/kaizen/2026-11.md:107 | 558fa6579e2f |
| K-1069 | 2026-11-09 | partner | ToDo の題だけで「未着手」と書かず、会話台帳の社長発信と照らしてから滞りに上げる（partner・2026-11-09） |  | data/hp-improve/kaizen/2026-11.md:111 | f94c6379d56d |
| K-1070 | 2026-11-10 | hp-loop:ycom | 方針で事業の柱が変わったら、§2a 観測表に柱ごとの行があるか点検する（hp-loop:ycom・2026-11-10） |  | data/hp-improve/kaizen/2026-11.md:116 | e01e1c2583fb |
| K-1071 | 2026-11-10 | blog-loop | hp-audit に「本文に指定文字列があるか」だけ返す選択肢を（長い記事の末尾の定点が --text の12,000字切れで確かめられない）（blog-loop・2026-11-10） |  | data/hp-improve/kaizen/2026-11.md:121 | af2054bad6a1 |
| K-1072 | 2026-11-11 | blog-loop | blog-loop：未診断の記事の候補一覧を機械で出す（ページ別上位×掲示板3ファイルの記事番号の突き合わせ）（blog-loop・2026-11-11） |  | data/hp-improve/kaizen/2026-11.md:126 | df38428f043f |
| K-1073 | 2026-11-11 | partner | partner: 外部の公開サイト調査（見積の数量取り）が許可外で、下ごしらえが空欄の表止まりになる（partner・2026-11-11） | 🙋 | data/hp-improve/kaizen/2026-11.md:130 | c20b1dfa91f7 |
| K-1074 | 2026-11-12 | blog-loop | blog-loop: 未診断記事の候補は許可済みコマンド1行で出せる（K-1072 の新ツール不要の見込み）（blog-loop・2026-11-12） |  | data/hp-improve/kaizen/2026-11.md:134 | 53e300a4dfd3 |
| K-1075 | 2026-11-12 | partner | 有人 /partner で python/unzip が許可外＝xlsx の見積本体を照合できず survey.md の記載に頼った（partner・2026-11-12） |  | data/hp-improve/kaizen/2026-11.md:139 | f60821298c9c |
| K-1076 | 2026-11-13 | blog-loop | blog-loop を対話セッションから起動すると python3 の手元道具・curl・sed -i が承認待ちで止まる＝掲示板ローテは head/tail/cat で代替できた（blog-loop・2026-1 |  | data/hp-improve/kaizen/2026-11.md:145 | 79eeeb12401f |
| K-1077 | 2026-11-14 | partner | 朝礼の曜日を日付から機械で出す（11/15を土曜と誤記）（partner・2026-11-14） |  | data/hp-improve/kaizen/2026-11.md:152 | b7408135c1bd |
| K-1078 | 2026-11-15 | hp-loop:ycom | GSC --days 28 は今日起点＝データ遅れで実日数が24〜26日に揺れ、前回比が見かけの増減になる（hp-loop:ycom・2026-11-15） |  | data/hp-improve/kaizen/2026-11.md:157 | 8785f2bc504f |
| K-1079 | 2026-11-15 | blog-loop | ブログ記事の中の自社の金額が4件目（B-101/103/104/158）＝全記事を「円」で横に洗う手段が要る（blog-loop・2026-11-15） |  | data/hp-improve/kaizen/2026-11.md:161 | 68922f81bafb |
| K-1080 | 2026-11-15 | partner | 翌営業日の一覧に「作業日が過去のまま」の金額・期限つきToDoが漏れる＝前日夜/週末朝に拾う（partner・2026-11-15） |  | data/hp-improve/kaizen/2026-11.md:166 | cca2fb46c3c4 |
| K-1081 | 2026-11-16 | blog-improve:ycom | blog-improve：急がない差分のキューが消化の数倍で積まれている（約22件・待ち約11週）（blog-improve-ycom・2026-11-16） |  | data/hp-improve/kaizen/2026-11.md:171 | 80952bde525d |
| K-1082 | 2026-11-16 | overseer | 統括：「許可が無く未確認」が2サイクル続いたら、その理由を所見として数える（overseer・2026-11-16） | 🙋 | data/hp-improve/kaizen/2026-11.md:176 | 6a4535e57d13 |
| K-1083 | 2026-11-16 | blog-loop | サービス終了・料金改定の撤去がブログ記事本文に届かない（出張撮影 6月終了→ブログ8本・リンク12本が残存）（blog-loop・2026-11-16） |  | data/hp-improve/kaizen/2026-11.md:181 | fcb58f79a853 |
| K-1084 | 2026-11-16 | partner | 返事を要する一手が2日続けて無返答＝月曜は返事不要の実行型（電話カード）に切り替えた（partner・2026-11-16） |  | data/hp-improve/kaizen/2026-11.md:187 | db42e79dfa3b |
| K-1085 | 2026-11-17 | overseer | 予測つきで起票したカードは、次の巡回の最初に「当たったか」を確かめる（overseer・2026-11-17） |  | data/hp-improve/kaizen/2026-11.md:190 | c49cebc6ecd3 |
| K-1086 | 2026-11-17 | blog-loop | hp-serp が承認待ちから「タイムアウト」に止まり方が変わった＝T の競合欄が空のまま続く（blog-loop・2026-11-17） |  | data/hp-improve/kaizen/2026-11.md:193 | 69c9a0ec0c44 |
| K-1087 | 2026-11-17 | partner | partner: 社長の「明日リマインドして」は他窓口が ToDo 詳細欄に書く＝前日更新の ToDo の「社長ご指示」節を毎朝拾う（partner・2026-11-17） |  | data/hp-improve/kaizen/2026-11.md:199 | 26a18a021728 |
| K-1088 | 2026-11-18 | blog-loop | blog-loop: T の競合欄が3日連続で空（hp-serp が承認待ち→タイムアウト→承認待ちと止まり方が揺れる）（blog-loop・2026-11-18） |  | data/hp-improve/kaizen/2026-11.md:203 | f8b053b6ecb0 |
| K-1089 | 2026-11-18 | partner | 掲示板 index が 79.9KB＝80KB 直前。毎朝の退避では減らない（最上部の繰り越し欄が重い）（partner・2026-11-18） |  | data/hp-improve/kaizen/2026-11.md:207 | 257492c5e6a1 |
| K-1090 | 2026-11-19 | blog-loop | blog-loop: T を書く前に出し済みの T の題を一覧で引ける道具が無い（C158 で T-081 と重複しかけた）（blog-loop・2026-11-19） |  | data/hp-improve/kaizen/2026-11.md:213 | fd783182e27a |
| K-1091 | 2026-11-19 | partner | 有人 /partner で python3 の一時スクリプト・awk・複合コマンドが許可されず、ToDo の突合を jq で代用した（partner・2026-11-19） |  | data/hp-improve/kaizen/2026-11.md:219 | afd5bbfde88f |
| K-1092 | 2026-11-20 | hp-loop:ycom | 社長に事実を問う前に、対象サイト内の告知・更新記事を検索する（R-059 ①は自社記事に答えがあった）（hp-loop:ycom・2026-11-20） |  | data/hp-improve/kaizen/2026-11.md:222 | 12b4b343fed1 |
| K-1093 | 2026-11-20 | blog-loop | 技術記事のBで一次情報の確認を診断側で済ませられず、2日連続「確かめてから」を執筆担当へ渡した（blog-loop・2026-11-20） |  | data/hp-improve/kaizen/2026-11.md:226 | 21ee888bbdac |
| K-1094 | 2026-11-20 | partner | 先方から金額の幅まで出た月額の申し出が、partner の一手に上がるまで1日かかった（C-225 11/19 09:45→11/20 朝）（partner・2026-11-20） |  | data/hp-improve/kaizen/2026-11.md:230 | b27a87306a31 |
| K-1095 | 2026-11-21 | blog-loop | blog-loop: hp-serp・undiag.py・WebFetch が無人起動で許可されず、競合と一次情報の確認が空欄になった（C160）（blog-loop・2026-11-21） | 🙋 | data/hp-improve/kaizen/2026-11.md:233 | 4ea193bc95ed |
| K-1096 | 2026-11-22 | blog-loop | blog-loop: 公開記事の本文は wp-draft.py get（許可済み・読み取り）で読める／hp-serp はブラウザ起動タイムアウトに症状が変化（blog-loop・2026-11-22） |  | data/hp-improve/kaizen/2026-11.md:241 | 7a4a7c418ea4 |
| K-1097 | 2026-11-22 | partner | 無人の /partner が自分自身を「別の実行」と誤認して停止（11/21 朝礼欠落）（partner・2026-11-22） |  | data/hp-improve/kaizen/2026-11.md:247 | 7bd0d5747d8d |
| K-1098 | 2026-11-22 | partner | 🙋要・社長判断 Claude のログイン期限の警告がどこにも起票されない（partner・2026-11-22） | 🙋 | data/hp-improve/kaizen/2026-11.md:252 | e067c2c1842c |
| K-1099 | 2026-11-23 | overseer | 精密診断で各ログの Warning 行を1回 grep する（ログイン期限の警告が6夜 計測の外にあった）（overseer・2026-11-23） |  | data/hp-improve/kaizen/2026-11.md:256 | ca1a2e0b3a8c |
| K-1100 | 2026-11-23 | blog-loop | blog-loop: 掲示板の未言及記事の洗い出しとローテを読み取り専用の道具に（自作スクリプト・sed -i に許可が出ず手作業で代替）（blog-loop・2026-11-23） |  | data/hp-improve/kaizen/2026-11.md:259 | 7affe95f0970 |
| K-1101 | 2026-11-23 | partner | 会話台帳の蒸留は同じC番号の後続便まで読んでから予定に載せる（福岡様MTGを「火曜」と誤報）（partner・2026-11-23） |  | data/hp-improve/kaizen/2026-11.md:265 | ea892d68fe09 |
| K-1102 | 2026-11-24 | overseer | 期限つきの社長のお手は「済んだか」を機械で読める印で追う（O-116＝再ログインの済否を統括は警告行の有無からしか読めない）（overseer・2026-11-24） |  | data/hp-improve/kaizen/2026-11.md:269 | d40142d3e913 |
| K-1103 | 2026-11-24 | blog-loop | 見送った記事に「何が変わったら見直すか」を1語添える（C096 の ?p=6642 を D-035 後に偶然拾い直した）（blog-loop・2026-11-24） |  | data/hp-improve/kaizen/2026-11.md:272 | e1e772a404ba |
| K-1104 | 2026-11-24 | blog-loop | hp-serp のブラウザ起動が直近3サイクルで2回失敗（WS endpoint 30秒タイムアウト・C161/C163）（blog-loop・2026-11-24） |  | data/hp-improve/kaizen/2026-11.md:277 | 47c9c41e82b7 |
| K-1105 | 2026-11-24 | partner | 台帳ヘッダ差し替えで Edit の old_string を行の先頭だけにして残骸が出た（無人では sed -i も不可）（partner・2026-11-24） |  | data/hp-improve/kaizen/2026-11.md:283 | 1ee2e0888aca |
| K-1106 | 2026-11-25 | hp-loop:ycom | 指名・製品名の語は page-queries でなく query-pages で着地を割る（hanachat の初クリックが製品ページでなくブログ著者一覧だった）（hp-loop:ycom・2026-11-25） |  | data/hp-improve/kaizen/2026-11.md:288 | 7c350d8c81c7 |
| K-1107 | 2026-11-25 | blog-loop | hp-serp のブラウザ起動タイムアウトが直近4サイクルで3回（C161/C163/C164）＝K-1104 の続き・競合欄が常態的に空（blog-loop・2026-11-25） |  | data/hp-improve/kaizen/2026-11.md:293 | 827dd40361d7 |
| K-1108 | 2026-11-25 | partner | 再ログイン警告の出どころ（tick.log）の場所が台帳に無く、無人サイクルで確かめ直せなかった（partner・2026-11-25） |  | data/hp-improve/kaizen/2026-11.md:298 | e62a44ba3bed |
| K-1109 | 2026-11-26 | blog-loop | Bの効果見積に「見えている語のクリック割合」を1行添える（匿名語でページ全体のクリックが見えない）（blog-loop・2026-11-26） |  | data/hp-improve/kaizen/2026-11.md:302 | 553e2cfe4f04 |
| K-1110 | 2026-11-26 | partner | partner: 先方明示の期日（「明日中に」）の新規依頼は前日の朝礼で拾えない＝取り込み時刻と朝礼の間に1日の死角（partner・2026-11-26） |  | data/hp-improve/kaizen/2026-11.md:306 | df88d3463135 |
| K-1111 | 2026-11-28 | partner | 朝礼の欠落日（11/27）を翌朝に検出する仕組みが無い（partner・2026-11-28） |  | data/hp-improve/kaizen/2026-11.md:310 | d2a864219321 |
| K-1112 | 2026-11-29 | blog-loop | blog-loop: 配信先が便を読んでいるかを3か月近く確かめずに出し続けた（web-hanasaka 9/4〜11/27 未読）（blog-loop・2026-11-29） |  | data/hp-improve/kaizen/2026-11.md:315 | dbc82b68042c |
| K-1113 | 2026-11-29 | partner | 約束日は朝礼の後に生まれる＝前日の一手を写す前に会話台帳の「社長の発信」を読み直す（partner・2026-11-29） |  | data/hp-improve/kaizen/2026-11.md:322 | 10ab014941c0 |
| K-1114 | 2026-11-30 | blog-improve | 無人の blog-improve は「ブラウザで動かして確かめる」指定を満たせない（Chrome・hp-shot・画像取得とも通らず）（blog-improve・2026-11-30） |  | data/hp-improve/kaizen/2026-11.md:326 | 3a3746dc42be |
| K-1115 | 2026-11-30 | MF | 統括：社長のお手が済んだかを「警告行が消えた」で読んでいたため、11-27 の認証切れ当日まで再ログイン未了と確定できなかった／MF の MCP 認可切れも export.log を開くまで見えない（oversee |  | data/hp-improve/kaizen/2026-11.md:329 | 13f60b35138b |
| K-1116 | 2026-11-30 | blog-loop:ycom | 掲示板のローテを「その場で書いたスクリプト」に頼っていて、無人の回で実行の許可が下りないと移せない（blog-loop ycom C168）（blog-loop・2026-11-30） | 🙋 | data/hp-improve/kaizen/2026-11.md:332 | 554112eadc76 |
| K-1117 | 2026-11-30 | partner | 許可されない操作が4つ続くと朝礼が head／tail／cat＋cp の組み立てに化ける（whoami・sed -i・curl・WebSearch）（partner・2026-11-30） | 🙋 | data/hp-improve/kaizen/2026-11.md:338 | 03b5b60ade97 |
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
