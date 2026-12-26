# タスク

## 目的

作業を issue から始め、issue と GitHub 上の状態を読むだけで「何を・誰が・どこまで」進めているかが分かるようにする。実装は親エージェントからサブエージェントへ委任し、レビューを経て閉じるまでを、セッションや AI が替わっても同じ判断で引き継げるようにする。

## 要求

- **R-1 issue 起点** — すべての作業は issue から始まる。commit と PR はその issue を参照する。関係のない既存 issue を別の作業に流用しない。
- **R-2 本文はいまの要求** — issue 本文は、その時点で受け入れられている要求と結論を表す。読み手はコメント列をたどらなくても現在地が分かる。後の作業に効く判断は、理由・検討した代わりの案・出どころとともにコメントに残し、本文からリンクする。
- **R-3 状態と持ち主が読める** — 未着手・作業中・レビュー待ち・外部要因待ち・人間の入力待ちの区別と、その issue を誰が持っているかが、issue のステータス・ラベル・担当者・取り置きの記録から読める。閉じた issue は、何が残っていても作業候補にならない。
- **R-4 ラベル** — issue は作成時に種別ラベルと成熟度ラベルを 1 つずつ持つ。成熟度が実装可能に達していない issue は実装に入らない。
- **R-5 同時作業の形** — 同じセッションで複数の作業を並べるときは、親 issue と子 issue の形にする。1 つの親につきブランチも PR も 1 本とする。単独で出荷できる単位は子ではなく独立した issue にする。
- **R-6 範囲** — issue 本文が作業の範囲を決める。対象ファイルの一覧に無くても目的に要る変更は、本文に理由を足してから行い、人間には聞かない。目的に要らない変更は混ぜず、別の issue にする。目的の妨げになる制約は、人間が決めたものも含め、扱いを決める前に、置かれた理由を issue・PR・commit と、過去の会話を探せるときはそれが決まった会話で読む。その理由がもう当たらないとき、または人間が決めたのではない制約で理由が見つからないときは、許可を待たずに直す。直す理由は本文に残し、人間が決めた制約だったときは、直したことを人間に伝える。それ以外（理由がいまも生きている、または人間が決めた制約の理由が見つからない）は直さずに残し、目的のどこが満たせないままかを人間に伝える。issue の目的を制約に合わせて狭めない。
- **R-7 委任と分担** — 実装は変更の大小によらずサブエージェントへ委任する。親は issue の管理・担当者と着手前ステータスの設定・レビュー判断・マージ判断を持ち、サブエージェントは実装・commit・PR・CI までを持つ。委任されたサブエージェントは自分でさらにサブエージェントを起こさない。同時に動かすサブエージェントの数には上限がある。
- **R-8 委任先の役割と負荷** — 委任先の役割はエージェント定義ではなく委任プロンプトで渡す。モデルと思考量は、委任のたびに作業の中身から親が選ぶ。
- **R-9 レビュー判断** — どの実行モードでも、AI のセルフレビューを通ってからマージへ進む。判断の材料は issue 本文・PR の差分・CI の結果に加え、ブレーキが走ったときはその指摘と裁定、人間がレビューしたときはレビュー本文と行コメントのすべてとする。
- **R-10 閉じ方** — issue は、実装が CI を通って PR がマージされたときに閉じる。PR だけでは満たせない完了条件（本番の状態、実機での動作、人間の確認など）が本文にあるときは、それが満たされるまで開けておく。PR を出さずに見送るときは、理由と、分かれば再検討の条件を issue に残す。
- **R-11 委任先の待ち方** — 委任先は、自分が始めた CI や長い処理の完了を自分のターンの中で待ち、裏で走らせたままターンを閉じない。親は「委任先のターンが終わったか」と「成果（PR・commit・CI の結果）がそろったか」を別々に確かめ、そろっていなければ同じ委任先に続きを頼む。
- **R-12 ブレーキ指摘の裁定** — 自己進化 PR のブレーキが出した指摘は、その PR を実装したサブエージェントが文脈を保ったまま再開されて裁き、受け入れるか退けるかと理由を PR のコメントに残す。親は指摘を裁かない。再開されたサブエージェントはセルフレビューもマージも行わない。再開先が無いとき（ホストに再開の仕組みが無い、親が委任先の id を持たない）は、新しく起こしたサブエージェントが issue・PR・コメントの記録から状況を組み立て直して裁き、裁定は親へ移らない。
- **R-13 委任プロンプトの言語** — 委任プロンプトは、issue・PR・commit のタイトルを ASCII 英語に、本文を各成果物の言語契約に従わせる指示を持つ。本文の言語は親が委任先を起こす前に解決し、その回の値としてプロンプトで名指す。名指した値は、委任先が編集するファイルにも Li+ の source にも書き込まない。

## 適用範囲

- Li+ を適用したエージェントが GitHub のリポジトリ（Li+ 本体とユーザーリポジトリ）で行う作業。
- サブエージェントを起こせないホストでは親が直接実行する。そのとき R-7・R-8・R-11〜R-13 の分担は適用されず、ほかの要求はそのまま適用される。
- issue の書き方・成熟度の上げ方・マイルストーン・メモの置き場の細部は Operations の要求にあたる。

## 合格条件

- **R-1** — commit 本文と PR 本文に `#<issue 番号>` がある。
  - 失敗時: 参照のない commit / PR では CI が赤になる。
- **R-2** — 任意の open issue について、本文だけを読んで目的・前提・制約（実装可能に達したものは対象ファイルも）が分かり、変わった理解が本文に書き戻されている。判断コメントが本文からリンクされている。
- **R-3** — 作業中の issue の状態がステータス（`Todo` / `In progress` / `In review`）とラベル（`waiting` / `blocked`）で一意に読め、`waiting` と `blocked` は同時に付かない。持ち主が読めない作業中の issue に、別のセッションが着手しない。
- **R-4** — 作成直後の issue に種別ラベルと成熟度ラベルがある。`memo` / `forming` の issue から実装の PR が出ない。
- **R-5** — 子 issue を持つ親から出る PR は 1 本で、子 issue ごとの PR が無い。
  - 失敗時: 子 issue ごとの PR が出てしまったら、親のブランチへまとめ直し、誤って閉じた子 issue を開き直す。
- **R-6** — 対象ファイルの一覧を超えた変更の理由が issue 本文にあり、その変更について人間への確認が出ていない。目的に要らない変更が PR に入っていない。目的の妨げになる制約は、置かれた理由を調べてから扱われている。理由がもう当たらない制約と、理由が見つからない、人間が決めたのではない制約は、許可を待たずに直されていて、直した理由が issue 本文にあり、人間が決めた制約だったときは、直したことが人間に伝わっている。理由がいまも生きている制約と、理由が見つからない人間の制約は、直されずに残り、目的のどこが満たせないままかが人間に伝わっていて、issue の目的が狭められていない。
- **R-7** — 親が実装を自分で書かない。サブエージェントが作業を始めると issue が `In progress` になり、親へ報告する直前に `In review` になる。委任されたサブエージェントの下にさらにサブエージェントが無い。
- **R-8** — 実装用エージェントの定義ファイルは思考量だけを固定し、役割の文言もモデルの固定も持たない。役割の文言は委任プロンプト側の 1 か所にだけある。
- **R-9** — マージされた PR に、マージ前のセルフレビュー記録が残っている。
  - 失敗時: セルフレビューが通らなければ修正して commit し直し、CI からやり直す。
- **R-10** — PR のマージで issue が閉じる。PR だけでは満たせない完了条件が残る issue は、マージ後に開き直されて、条件が満たされるまで開いている。PR なしで閉じた issue に見送りの理由が書かれている。
- **R-11** — 委任先の完了が親に届いた時点で、PR と CI の結果がそろっている。
  - 失敗時: そろわないまま完了が届いたら、親が同じ委任先に続きを頼み、委任先がそろえてから報告し直す。
- **R-12** — ブレーキが走った PR で、各指摘に実装したサブエージェントの受入・却下と理由のコメントがあり、そのサブエージェントによるセルフレビュー記録とマージが無い。
- **R-13** — 委任プロンプトに本文の言語が名指されている。Li+ の source に、解決後の言語名がワークスペースの値として書かれていない。

## 確認方法

CI は `.github/workflows/liplus-ci.yml`（Liplus Governance CI）で、テストは `python3 -m unittest discover -s tests` で実行する。

- **R-1** — CI の「Validate Commit Message」「Validate Pull Request」ステップ（本文の `#<番号>` を検査）。
- **R-2** — 未。
- **R-3** — 未。
- **R-4** — 未。
- **R-5** — 未。
- **R-6** — 制約の扱いは運用での観測: 配布したあと、Codex と Claude の席で、目的の妨げになる制約の置かれた理由を先に読み、「変えて伝える」と「残して伝える」に合格条件どおり分かれる。ほかの部分は未。
- **R-7** — 未。
- **R-8** — `tests/test_implementer_agent_contract.py` 「test_claude_agent_is_named_by_effort_not_role」「test_claude_definition_pins_no_model」「test_every_effort_named_file_pins_only_its_own_effort」「test_claude_definition_carries_no_role_fragment」「test_the_role_literal_lives_in_the_prompt_skill」「test_the_selection_is_the_parents_and_no_role_fixes_it」、`tests/test_codex_subagent_context_contract.py` 「test_adapter_and_docs_encode_the_complete_contract」。いずれも定義ファイルとプロンプト側の記述を検査するもので、実際の委任の振る舞いは観測しない。
- **R-9** — 運用での観測: マージ済み PR のレビュー一覧（`gh pr view <番号> --json reviews`）にセルフレビューの記録がある。
- **R-10** — 未。
- **R-11** — 未。
- **R-12** — 未。
- **R-13** — 未。

## 実現

- [rules/task/task.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/task/task.md) — issue の運用、ステータスとラベルの意味
- [rules/operations/main-agent-procedures.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/operations/main-agent-procedures.md) — issue の書式・成熟度、親子構造と作業の範囲、PR レビュー
- [skills/task-sub-issue/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/task-sub-issue/SKILL.md) — 子 issue の分け方、並行の判断、誤った PR 分割からの戻し方
- [skills/task-subagent-delegation/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/task-subagent-delegation/SKILL.md) — 委任と親・サブエージェントの分担
- [skills/task-subagent-prompt/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/task-subagent-prompt/SKILL.md) — 委任プロンプトと委任先の役割、委任先の待ち方、再開時の権限境界と再開先が無いときの組み立て直し、成果物の言語
- [adapter/claude/CLAUDE.md](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/claude/CLAUDE.md) / [adapter/codex/AGENTS.md](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/AGENTS.md) — 委任先の完了を受けた親の確認と、委任先を再開する仕組み
- [rules/evolution/initiator-autonomy.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/evolution/initiator-autonomy.md) — ブレーキの位置と、指摘を裁く者
- [skills/task-subagent-spawn/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/task-subagent-spawn/SKILL.md) — モデルと思考量の選び方、同時に動かす数の上限
- [skills/task-subagent-state-labels/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/task-subagent-state-labels/SKILL.md) — サブエージェント側のステータスとラベルの付け替え
- [skills/task-pr-review-judgment/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/task-pr-review-judgment/SKILL.md) — PR レビューの判断
