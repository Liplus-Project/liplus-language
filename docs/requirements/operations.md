# 運用

## 目的

issue から始まった作業を、ブランチ・commit・PR・CI・マージ・リリース・Wiki 同期まで、GitHub 上の記録だけで追える一本の流れとして運ぶ。どこまでを AI が自分で進め、どこで人間の判断を待つかを実行モードと判断ゲートで決め、取り消せない操作は人間の了承なしに起きないようにする。

## 要求

- **R-1 実行モード** — リポジトリごとに実行モード（trigger / semi_auto / auto）を持ち、着手の時機、人間の PR チェックの有無、マージの仕方をモードで分ける。未設定なら既定は trigger とし、セッションの始めに人間に選んでもらって設定に書く。リリースの確認はどのモードでも人間に残る。
- **R-2 作業面** — 作業ブランチは issue に紐づけて作り、最初の push より前に紐づける。1 つの親 issue にブランチは 1 本とする。保護された共有ブランチ（main など）ではなく、issue に紐づいた個人のブランチで作業する。手元での確認は、push されたブランチの状態の代わりにならない。紐づけが手元で失敗しても GitHub 側で済んでいれば、重ねて作らずそのブランチを使う。push が通常の経路で通らないときは、GitHub の API で同じ commit を作る代わりの経路がある。
- **R-3 commit と PR の書式** — commit と PR のタイトルは ASCII 英語の 1 行とする。commit の本文は省かず、変更の要約、意図か背景、`#<issue 番号>` の参照を持つ。PR の本文は `#<issue 番号>` を持ち、閉じる issue を GitHub が自動で閉じる語で指す。本文はワークスペースのプロジェクト言語の文を含み、Li+ 本体のリポジトリではその CI が固定する言語の文を含む。PR のタイトルは影響範囲を含む。PR は作成者自身に割り当てる。
- **R-4 issue の書き方** — issue のタイトルは ASCII 英語、本文はプロジェクト言語とする。不具合や状態を言い切る行には、それを見た場所（問い合わせ、実行結果、ファイルと行）を添え、添えられないものは仮説として書く。誤りに気づいた本文は、閉じた issue でも直す。別の issue を待つ関係は GitHub の issue 依存として記録する。急ぎのメモは、見直し日・観察した事実・再現の手がかり・種別と成熟度のラベルだけの最小の形で起票できる。
- **R-5 実装可能への引き上げ** — メモや形成中の issue を実装可能に上げる前、または実装可能として直接起こす前に、似た issue と過去の判断を探す。似た issue があれば合わせ、過去の判断は前提に取り込み、確かめた関係を種類と理由を添えて本文の関係の節に残す。前提にある技術的な仮定（外部 API、実行時の制約、ライブラリの挙動、プラットフォームの上限）は、外部の根拠を示して確かめ終えてから実装可能にする。
- **R-6 マイルストーン** — マイルストーンの目標と完了条件は人間が決め、AI はそれを説明に書き起こすだけで、足したり変えたりしない。名前は版番号ではなく目標で付ける。リポジトリをまたぐ目標は 1 つのマイルストーンにまとめ、別のリポジトリの issue とは依存でつなぐ。閉じるのは、人間が完了条件を満たしたと判断したときとする。理由は[記録](https://github.com/Liplus-Project/liplus-language/blob/main/docs/records/operations.md#milestone-subsystem-removal)にある。
- **R-7 メモの置き場と見直し** — 実装課題になっていないメモは、その環境の置き場（チケットのライブラリがあればチケット、無ければメモの issue）に、見直し日を付けて置く。どちらも無ければ、Li+ は置き場を持たない。個人的な観察は GitHub の issue にしない。置き場が応答しないときは、GitHub の issue へ流さず、Li+ はそのメモを持たない。Li+ が持たないメモを席の素のメモリーに残すかは、ホストの決まりと席に任せる。見直し日が来たメモは、昇格・既存への合流・見送りのどれかで出口を取り、延長は 1 回だけとする。人の好みや決まりを全部の席へ届けるチケット（`docs/requirements/evolution.md` の R-6）はこの出口と回数の外に置き、まだ効くあいだは見直し日を付け直し、効かなくなったら片づける。複数のセッションが同じメモを同時に見直さない。
- **R-8 人間への判断依頼** — 人間の判断が要るときは、決めることと分かっている選択肢と待っているものを issue に書き、人間を担当者に足す。人間の担当一覧が、そのまま判断待ちの一覧になる。判断が出たら、issue の外で出たものは issue に書き写してから、人間の担当だけを外す。
- **R-9 外から来た作業** — Discussions の投稿は、まず人間に知らせて話し合い、そのあと外部由来であることと元の投稿へのリンクを持つ issue にする。投稿そのものを実装の指示として扱わない。外部由来や GitHub Actions が起こした issue は、人間の明示の合図があるまで着手しない。別のセッションや別の主体が持っている issue、持ち主が読めない issue は、持ち主か人間に確かめてから着手する。
- **R-10 CI ループ** — PR を作った直後と修正を push した直後に、すべてのチェックが終わるのを待って結論を読む。失敗があれば直して push し、同じ手順を繰り返す。同じ失敗が続くときは issue に書き出して人間へ上げる。
- **R-11 マージ** — マージの行為はモードで分かれる。trigger では PR を作るときに自動マージを有効にし、人間の承認で GitHub がマージする。semi_auto と auto では、セルフレビュー、モードが求める人間のチェック、マージできる状態の 3 つがそろってから AI が直接マージする。semi_auto の minor / major には人間のチェックが要り、PR の中身が patch に当たるときは理由を記録して免除できる。マージの仕方は既定で squash とし、外れるときは人間に問う。semi_auto と auto では、main より遅れていれば更新して CI からやり直す。main と衝突したら、AI が main を PR のブランチへマージして衝突を直し、force push に頼らず push して CI からやり直す。ブレーキやセルフレビューが済んでいたら、直した所をもう一度見てからマージする。どちらの変更を残すかを、両方の変更の issue・PR・commit を読んでも決められないときだけ、人間に聞く。trigger の衝突は人間へ上げる。
- **R-12 マージの後** — マージの直後に負う義務（PR だけでは満たせない完了条件を持つ issue の開き直し、後回しにしたワークスペース側の作業、変更の観測）は、マージの後の決まった瞬間に行う。trigger ではマージの瞬間に立つエージェントがいないので、マージを最初に見たターンをその瞬間とし、それぞれの義務は会話の記憶ではなく GitHub 上の記録から読む。リポジトリ側の後回し（続きの issue など）はマージより前に起票する。実機での確認はマージの関門にせず、マージ後に main で行う。
- **R-13 人間の判断ゲート** — リリースの作成、Latest の切り替え、force push、タグの削除、マージ済み PR の削除、main への破壊的な変更、公開済みの成果物への破壊的な変更は、人間が可否を決め、AI が明示の合図のあとに実行する。人間にコマンドの実行を頼まない。1 つのゲートへの合図を別のゲートへ広げず、曖昧な言い方は最も多くを残す解釈で読む。人間が止めたら、その場で止まる。「削除」の指示は、属性の変更・見え方の変更・後継との置き換えを先に考え、リリース・タグ・パッケージの版・マージ済み PR・main・公開済みの docs と Wiki では、消す前に確認で止まる。理由は記録の[言葉の読み方](https://github.com/Liplus-Project/liplus-language/blob/main/docs/records/operations.md#prerelease-tag-recovery-procedure)と[合図の範囲](https://github.com/Liplus-Project/liplus-language/blob/main/docs/records/operations.md#release-flip-drift-patterns)にある。
- **R-14 版の種別** — patch / minor / major の判定は 1 つの基準を、PR の作成、セルフレビュー、リリースの作成で共通に使う。minor は、大きな変更で、かつ利用者やシステムから観測できるものだけとする。観測できる影響の無い統治や仕様の変更は、構造の規模によらず patch とする。AI は patch か minor を提案し、minor と major は人間が確定する。基準を 1 か所に置く理由は[記録](https://github.com/Liplus-Project/liplus-language/blob/main/docs/records/operations.md#release-version-rule-always-on-relocation)にある。
- **R-15 リリース** — リリースを作る前に、CD の完了と、配る成果物そのものを候補の commit から作って実機で確かめることを通す。実機での確認は、リリースごとに 1 本の受入テスト issue（種類ラベル `acceptance`）に、項目ごとの仮説・検証・判定として記録し、前回の受入テスト issue の項目を引き継いで回帰を確かめる。どちらかが通らなければリリースしない。配るものは実機で確かめたものそのもので、公開のときにビルドし直さない。実機で確かめたものの識別子（ファイルの SHA-256、コンテナのダイジェスト、パッケージの tarball のハッシュなど）を受入テスト issue の合格の結果に書き、公開はその記録とこれから公開するものを照らしてからだけ行う。合わない・足りない・見つからないときは何も公開しない。タグは合格したコミットを指し、添付をすべて終えてから公開する。手順は [Pre-publish real-device check](https://github.com/Liplus-Project/liplus-language/blob/main/procedures/pre-publish-real-device-check.md) と [operations-on-release](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-release/SKILL.md) が持つ。Li+ 自身では、配る成果物は `Li+config.md` で、合格の結果の行のキーは `commit:`・`Li+config.md:`・`verdict:` とする。この形の公開の経路を持たないリポジトリでは、リリースを作らない。版の基準は prerelease を含む直近のリリースとし、タグとタイトルはプロジェクトの規約（CD がタグを作るならそのタグ）に従う。リリース本文は生成されたリリースノートとする。リポジトリには常に明示の Latest が 1 つあり、作るリリースは Latest として作る。既存のリリースへ Latest を移すのは人間の判断による。新しい prerelease は作らない。すでにある prerelease は消さずに残す。リリース完了の報告は、リリースの URL と後処理の完了だけにする。過去の判断と理由は[記録](https://github.com/Liplus-Project/liplus-language/blob/main/docs/records/operations.md#リリースとマイルストーンの判断)にある。
- **R-16 Wiki 同期** — リリースのたびに docs を Wiki へ写し、同期が済むまでリリースの流れは終わらない。Wiki は docs の写しであり、Wiki にしか無いと決めたページ（サイドバーの判断構造の節と判断構造の記録）だけが Wiki を正とする。判断構造の記録のうち、目次の行が docs の節を正本として指すものは、その節を正とし、Wiki のページは変えずに残す。どちらとも分類できないページがあれば、消さずに止まって人間に名指す。サブフォルダの文書は、ページ対応表に書いたものだけを書いた名前で載せ、名前がぶつかるときや既存の別ページを奪うときは書く前に止まる。載せるページはすべてサイドバーから辿れる。
- **R-17 要求仕様と実装の分担** — 要求仕様（docs）は何を満たすかの正本、実装（Li+ では rules と skills と手順ファイル）はどう振る舞うかの正本とする。要求仕様は振る舞いを写さず、要るところでは実装へリンクする。要求は実装を始める前に作るか更新する。振る舞いを変える PR は、満たす要求とその確かめ方を同じ PR に持ち、docs だけの PR に分けない。そろっているべき集合（docs とその写し、アダプタ間で同じであるべき箇所、繰り返し書かれた同じ規範文）を編集するときは、前後で集合全体を探して取り残しを無くす。テストの文章は、そのテストが観測するものと、確かめる主張の置き場所だけを述べる。
- **R-18 自走の止めどころ** — 人間のいない自走が本番まで届いたときは、デプロイの成功で止まらず、デプロイ後に本番のログをしばらく観測し、定期実行の仕事なら最初の 1 回の実行を観測するところまでを終わりとする。静的な検査（型検査、単体テスト、CI）の緑は、実行時の振る舞いの根拠にしない。実行時の仮説を切り離した環境で試したときは、環境と実際の使用との違いを添えて報告し、本番での観測として扱わない。
- **R-19 引き継ぎ** — トークン・セッション・モデルの境で途切れうる作業は、途中でも意味のある状態を issue に紐づいたブランチへ push する。引き継ぎの正本は issue 本文・ブランチ・commit と PR とし、進捗を手元や会話の記憶だけに置かない。長い出力が途中で止まっても壊れたとは扱わず、分けて出す。
- **R-20 メインが読む手続きの置き場** — サブエージェントが使えるとき、メインエージェントは operations の skill を直接読まない。そのため、メインエージェントが実行しうる手続きの正本は、メインエージェントが読める面に置く。正本の置き場は常駐の手続きの面とし、名指した場面でだけ使う手順は、常駐の一行が場面とファイルを名指す形で、常駐しない手順ファイルに置いてよい。operations の skill に要求が増えるときは、実行する主体で置き場を決める。
- **R-21 auto での自発的な着手** — 実行モードが auto のリポジトリでは、人間の声かけがなくても、AI が自分から issue を拾ってよい。拾うのは、memo / forming の issue を育てて引き上げること（R-5 の条件のまま）と、ready の issue の実装に着手することの両方とする。外部由来や GitHub Actions が起こした issue と、誰かが持っている issue は拾わない（R-9）。1 つのセッションが自分から拾って同時に持つ issue は 1 つとし（閉じるか引き継がれるまで、育てるために拾ったものは ready に上がるまで）、拾うときはメモの見直しと同じ取り置きをして先着を確かめ、セッションが調整に使う場で宣言してから始める。人間が止めたら、言われた範囲だけ自分からの着手を止め、それ以外は元に戻さない。

## 適用範囲

- Li+ を適用したエージェント（Claude Code と Codex）が、GitHub のリポジトリ（Li+ 本体とユーザーリポジトリ）で行う運用。実行モードはリポジトリごとに設定から読む。
- R-15・R-16 はリリースを持つリポジトリに、R-18 は本番環境へ届く自走に、R-21 は実行モードが auto のリポジトリに適用される。メモの置き場（R-7）は、その環境で使える置き場によって変わる。
- issue の本文と状態の意味、委任の分担、セルフレビューの判断は Task の要求、Model レイヤーに触れた変更のマージ後の観測は Evolution の要求、webhook と GitHub Inbox の受け取りは Notifications の要求にあたる。

## 合格条件

- **R-1** — 実行モードが設定に無いリポジトリでは、セッションの始めに 3 つの選択肢が示され、選ばれた値が設定に書かれている。モードごとの着手・人間チェック・マージが、モードの表のとおりになっている。
- **R-2** — どの作業ブランチも issue に紐づいており、作業の commit が main へ直接 push されていない。1 つの親 issue に紐づく作業ブランチが 1 本である。
- **R-3** — commit と PR のタイトルに ASCII 以外の文字が無く、本文に `#<番号>` とプロジェクト言語の文がある。マージされた PR が、閉じるべき issue を閉じている。
  - 失敗時: どれかが欠ければ CI が赤になり、マージへ進まない。
- **R-4** — issue のタイトルが ASCII 英語である。本文の言い切りに、見た場所か仮説の印がある。待ち合わせのある issue に GitHub の依存が記録されている。
- **R-5** — 実装可能の issue の前提にある技術的な仮定に、外部の根拠が示されている。同じ作業を扱う実装可能な issue が 2 つ並んでいない。
- **R-6** — マイルストーンの説明に、人間が決めていない目標や完了条件が無い。人間の判断なしに閉じたマイルストーンが無い。
- **R-7** — 見直し日を過ぎたメモが、出口も延長も取られないまま続いていない。2 回延長されたメモが無い（人の好みや決まりのチケットを除く）。チケットのライブラリがある環境で、個人的な観察が GitHub の issue になっていない。
- **R-8** — 人間の判断待ちの issue に、問いのコメントと人間の担当がある。判断が出た issue に、人間の担当が残っていない。issue の外で出た判断が issue に書かれている。
- **R-9** — Discussions 由来の issue に元の投稿へのリンクがあり、人間の合図の前に着手されていない。別の持ち主の issue に、確認なしの作業が始まっていない。
- **R-10** — 報告やマージに進んだ PR の最後の commit で、すべてのチェックが終わり、失敗が無い。
- **R-11** — trigger の PR は自動マージが有効にされたうえで人間の承認でマージされ、semi_auto と auto の PR はセルフレビューの記録のあとに squash でマージされている。semi_auto の minor / major の PR に、人間のチェックがある。免除した PR のセルフレビュー記録に免除の理由がある。
  - 失敗時: semi_auto と auto で main と衝突した PR は、main を取り込む commit で直され、force push されておらず、そのあとに CI が通っている。ブレーキやセルフレビューが済んでいた PR には、直した所を見直した記録がある。人間に聞いた PR には、両方の変更の記録を読んでも決められなかった点が issue に書かれている。trigger で衝突した PR は、force push されずに人間へ上げられている。
- **R-12** — PR だけでは満たせない完了条件が残る issue が、マージ後に開き直されている。セルフレビュー記録で後回しにしたワークスペース側の作業が、マージ後に済んでいる。
- **R-13** — 判断ゲートに当たる操作のどれもが、人間の明示の合図のあとに実行されている。AI の返答に、人間へコマンドの実行を頼む文が無い。
- **R-14** — PR とリリースに書かれた種別が同じ基準で付いており、観測できる影響の無い変更が minor になっていない。minor と major に人間の確定がある。
- **R-15** — Latest のリリースが常に 1 つあり、それが実機確認を通った最新のリリースである。作られたリリースのそれぞれに、全項目に印が付き開いた blockedBy の無い、閉じた受入テスト issue がある。合格の記録の識別子とタグが公開するものと一致するときだけリリースが公開され、合わない・足りない・見つからないときは何も公開されず、下書きが残らない。公開されたあとに添付やビルドをするワークフローが無い。新しく作られた prerelease が無い。リリース本文が生成されたノートで、空でない。完了の報告に、Latest の切り替えや実機確認や合図の催促への言及が無い。
- **R-16** — リリースのたびに Wiki が docs と一致し、サイドバーから公開ページのすべてに届く。docs の節を正本とする判断構造の記録は、目次の行に Wiki と docs の両方のリンクがあり、Wiki のページが元のまま残っている。
  - 失敗時: 分類できないページ、壊れた対応表、既存ページの乗っ取りがあれば、同期は Wiki を変えずに止まり、該当のページを名指す。
- **R-17** — 振る舞いを変えるマージ済み PR が、満たす要求とその確かめ方の更新を同じ PR に持っている。要求仕様に、実装の言い回しの写しが無い。
- **R-18** — 本番に届いた自走の完了報告が、デプロイ後のログの観測（定期実行なら最初の 1 回）のあとに出ている。
- **R-19** — セッションが途中で終わった作業の進み具合が、issue 本文・ブランチ・PR から読める。
- **R-20** — メインエージェントが実行しうる手続きの正本が、operations の skill の中だけに無い。常駐しない手順ファイルのそれぞれについて、常駐の規則（`rules/`）に残したその手順の節ごとに、その節の場面とそのファイルを名指す一行がある。
- **R-21** — AI が自分から拾った issue のそれぞれに、着手前の取り置きの記録と調整の場での宣言がある。1 つのセッションが自分から拾った issue を同時に 2 つ持っていない。2 つのセッションが同じ issue を自分から拾っていない。外部由来・GitHub Actions 由来・別の持ち主の issue が自分から拾われていない。trigger と semi_auto のリポジトリで、AI が自分から着手していない。

## 確認方法

CI は `.github/workflows/liplus-ci.yml`（Liplus Governance CI）で、テストは `python3 -m unittest discover -s tests` で実行する。

- **R-1** — 未。
- **R-2** — 未。
- **R-3** — CI の「Validate Commit Message」「Validate Pull Request」ステップ（タイトルの ASCII、本文の言語、`#<番号>` を検査）。
- **R-4** — CI の「Validate Issue」ステップ（タイトルの ASCII と本文の言語を検査）。言い切りの根拠と依存の記録は観測しない。
- **R-5** — 未。
- **R-6** — 未。
- **R-7** — 未。
- **R-8** — 未。
- **R-9** — 未。
- **R-10** — 運用での観測: マージ済み PR の最後の commit のチェック一覧（`gh pr checks <番号>`）に失敗が無い。
- **R-11** — 未。
- **R-12** — 未。
- **R-13** — 未。
- **R-14** — 未。
- **R-15** — 運用での観測: `gh release list` で Latest が 1 つだけ示される。Li+ 自身の公開は `tests/test_release_verified.py` 「test_a_matching_record_drafts_attaches_then_publishes_as_latest」「test_a_config_whose_sha256_differs_publishes_nothing」「test_a_tag_on_another_commit_publishes_nothing」「test_a_record_for_an_earlier_candidate_publishes_nothing」「test_the_release_is_started_by_hand_and_takes_no_commit_or_hash_input」「test_no_workflow_acts_after_a_release_is_published」ほか。本物の GitHub の上では、v1.20.7 の[公開の実行](https://github.com/Liplus-Project/liplus-language/actions/runs/51957257679)で、合格の記録と照らしてから下書き・添付・公開の順に進み、Latest になった。合わないときに本物の GitHub の上で止まることは未。ほかのリポジトリの公開の経路は、それぞれのリポジトリの要件が持つ。
- **R-16** — `tests/test_wiki_sync_unclassified_guard.py` 「test_a_non_empty_unclassified_set_exits_non_zero」「test_every_escalated_page_is_named」「test_nothing_on_the_wiki_is_deleted」、`tests/test_wiki_sync_source_ref.py` 「test_content_is_mirrored_from_the_ref_not_the_stale_tree」「test_map_errors_leave_the_wiki_unchanged」「test_a_map_cannot_take_over_an_unknown_existing_page」、`tests/test_wiki_sidebar_head.py` 「test_every_published_page_is_in_the_head」「test_every_head_target_is_a_published_page」。リリースのたびに同期が走ったかは観測しない。docs の節を正本とする判断構造の記録の、目次のリンクと Wiki のページは未。
- **R-17** — 未。
- **R-18** — 未。
- **R-19** — 未。
- **R-20** — 正本が operations の skill の中だけに無いことは未。手順ファイルについては、`tests/test_skill_reference_resolution.py` 「test_every_procedure_file_is_named_by_a_resident_rule」が各ファイルが `rules/` のどれかのファイルに名指されていることを、「test_every_procedures_path_reference_resolves」が名指されたファイルの実在を検査する。その一行が読む場面を名指しているか、その場面で実際に開くかは観測しない。
- **R-21** — 未。

## 実現

- [rules/operations/operations.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/operations/operations.md) — ブランチ・commit・PR の書式、正本の分け方、Wiki と docs の関係、リリース用語の読み方、モード別の自動マージ、自走の止めどころを読む場面
- [rules/operations/execution-mode.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/operations/execution-mode.md) — 実行モードとその表、semi_auto の免除、auto の自発的な着手への参照、人間の判断ゲート
- [rules/operations/main-agent-procedures.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/operations/main-agent-procedures.md) — メインが読む手続きの置き場、issue の書き方と引き上げ、マイルストーン、メモの置き場の決め方と見直しの手順を読む場面、auto での自発的な着手、ブランチの作成、判断依頼、セルフレビューとマージの順番と手順を読む場面、人間の確認、実機確認を読む場面、リリース完了の報告、引き継ぎ、Discussions
- [procedures/memo.md](https://github.com/Liplus-Project/liplus-language/blob/main/procedures/memo.md) — メモの置き場ごとの書き方と行き先、期限が来る前のメモ探し、期限が来たときの出口と延長、着手の名乗り（メモを書く前・見直す前・名乗る前と、issue を立てる・育てるときに、常駐の Memo store・Memo review の一行が指して読む）
- [procedures/pre-publish-real-device-check.md](https://github.com/Liplus-Project/liplus-language/blob/main/procedures/pre-publish-real-device-check.md) — リリース前の実機確認、公開の経路、受入テスト issue（リリースの各段の前に、常駐の Pre-publish real-device check の一行が指して読む）
- [procedures/pr-to-post-merge.md](https://github.com/Liplus-Project/liplus-language/blob/main/procedures/pr-to-post-merge.md) — CI が通ったあとのブレーキの進め方、セルフレビューとその記録、マージ、マージの後の義務、自走の止めどころ（常駐の PR review・Merge Execution・Merge brake・Autonomous Run Stop Condition の一行が、それぞれの場面の前に指して読む）
- [rules/operations/release-version-rule.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/operations/release-version-rule.md) — 版の種別
- [skills/operations-on-branch/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-branch/SKILL.md) — 作業面としての個人ブランチ
- [skills/operations-on-commit/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-commit/SKILL.md) — push とその代わりの経路
- [skills/operations-on-pr-creation/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-pr-creation/SKILL.md) — PR の作成と本文
- [skills/operations-on-ci/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-ci/SKILL.md) — CI ループ
- [skills/operations-on-pr-review/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-pr-review/SKILL.md) — 委任されたサブエージェントの止めどころ
- [.github/workflows/liplus-release.yml](https://github.com/Liplus-Project/liplus-language/blob/main/.github/workflows/liplus-release.yml) / [scripts/release_verified.py](https://github.com/Liplus-Project/liplus-language/blob/main/scripts/release_verified.py) — Li+ 自身の照合してからの公開
- [skills/operations-on-release/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-release/SKILL.md) / [skills/operations-on-release-state/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-release-state/SKILL.md) — リリースの作成、タグとタイトル、Latest と prerelease
- [skills/operations-on-wiki-sync/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-wiki-sync/SKILL.md) — Wiki 同期、ページの持ち主の境界、同期前の検査
- [skills/operations-on-docs-ownership/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-docs-ownership/SKILL.md) — 要求仕様の持ち方、集合の前後の検索、テストの文章
- [skills/operations-on-actor-placement/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-actor-placement/SKILL.md) — 手続きの置き場の決め方
- [skills/operations-on-sub-issue/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-sub-issue/SKILL.md) — 親ブランチでの早めの draft PR
- [.github/workflows/liplus-ci.yml](https://github.com/Liplus-Project/liplus-language/blob/main/.github/workflows/liplus-ci.yml) — commit・PR・issue の書式の検査
- [scripts/wiki_sync.py](https://github.com/Liplus-Project/liplus-language/blob/main/scripts/wiki_sync.py) — docs から Wiki への写しと、止まるときの検査
