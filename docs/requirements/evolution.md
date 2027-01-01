# 進化

## 目的

Li+ が自分自身の振る舞いを観測し、その結果から自分のルールを書き換えられるようにする。観測から書き換え、書き換え後の観測までの一周を AI が人間の促しなしに回しつつ、誤った書き換えはマージの前に止まり、マージの後に見つかり、元に戻せる。

## 要求

- **R-1 AI が回す一周** — 観測・評価・蒸留・反映・改善・再観測の一周を、AI が自分の判断で始めて最後まで回す。起票・実装・セルフレビュー・マージに人間の了承は要らない。人間の判断は、リリース、取り消せない操作、実行モードが求める人間のレビューに残る。人間が名指しで止めた範囲だけは自律が止まり、それ以外の範囲は自律のまま残る。
- **R-2 起動時の状態合成** — セッションの始めに、AI は Li+ の現在地（いまのタグ、直近の構造の変化、決着していない論点）を自分の中で組み立てる。人間に伝えるのは、起動時に既に示された素材から読み取れない独自の気づきがあるときだけとする。
- **R-3 起動時に知らせる面** — 手当てが要る状態（見直し時期の来た観測、計数の期間が閉じた反復、ブランチを取得できない Li+ のクローン、未解決の依存を持つ issue、期限の来たメモ、memory から Li+ ソースへの昇格候補）は、セッションの始めに観測として示される。日付で期限が来るもの（観測・反復の計数・メモ）は、開いたまま日をまたぐセッションでも、その日の最初のターンで示される。示すことは処理ではなく、手当てされるまで毎回示される。状態で決まるものは、その状態が消えれば示されなくなる。示すものが何も無いときは黙るが、前のセッションから何も変わっていないことは 1 行で分かる。
- **R-4 自己評価** — 外から観測できる事実（人間の訂正、手順の抜け、CI の失敗）が起きたとき、対話の質と Li+ への準拠の 2 つの軸で記録する。「うまくできた」という内省だけの評価も、作業の量や速さの指標（手戻りの率、PR の所要時間、CI の通過率など）も入力にしない。採点は決まった観測の軸で行い、記録は件数に上限を持つ。
- **R-5 昇格の判定** — 同じ種類の観測の繰り返しを数え、決まった期間のうちに回数がノイズの床を越えたときだけ issue にする。越えなければ消す。起票する前と消す前に既存の issue を探し、覆っていればそこへ合わせる。計数を外れた塊の行き先は、一定期間記録に残る。1 回の観測を「大事そうだから」と取り置かない。
- **R-6 記憶の置き場** — エージェントの素のメモリーは席の持ち物で、中身・書き方・書いてよい場面・整理は各ホストの決まりに従い、Li+ は縛らない。Li+ が持つのは自己改善の記録（自己評価ログと観察の記録）だけで、その期限と上限を Li+ が見る。セッションを越えて残す情報は、書く前に置き場を決める。どの席にも要るものは Li+ のルール、プロジェクトの判断や仕様は docs、決まった判断は issue のコメント、どの席にも効くこの PC のコツは、NTL があれば NTL のチケット、無ければ席の素のメモリーに置き、GitHub issue には書かない。人が言った好みや決まりのうちどの席にも効くものは、聞いた席のメモで止めず、NTL があれば全部の席に題名が届く NTL のチケットに、無ければ席の素のメモリーに置く。そのチケットは人の言葉より強く書かず、理由と元の言葉を残し、AI の読みを人の言葉として書かない。その席だけの好みや作業のメモは席の素のメモリーに置く。席の中で同じ手順を 3 回目に踏んだら、席はその手順を自分のスキルにしてよい。席のメモやスキルのうちどの席にも要るものは昇格の判定を通して Li+ のルールへ上げ、元の場所には移した先へのリンクを残す。消すかどうかの慎重さは、誤って消したときに壊れる範囲と戻す手間で決める。
- **R-7 過去の判断を引く** — 新しい判断を作る前に、issue・PR・docs・コミット・既存の判断構造の記録から過去の判断を探す。答えが分かりきっていると感じても省かない。後の作業に効く確定判断は issue のコメントに残す。既存の判断構造の記録は読むだけで、増やしも書き換えもしない。ただし、issue で決めた分を docs の節へ移して正本にすることはでき、そのときも Wiki のページは変えない。
- **R-8 マージ前のブレーキ** — AI が起票して実装し、Li+ の振る舞いを縛るのに読むことでしか誤りに気づけない面を変える PR（自己進化 PR）は、CI が通った後、マージの前に、実装者とは別の評価者による検証を必ず通る。例外は無い。評価者は対象を書き換えず、指摘を PR のスレッドに残す。指摘の可否は数ではなく原文と突き合わせて決まり、同じ指摘が繰り返されたら人間の判断へ止める。
- **R-9 規則の効きの実測** — Li+ ソースへ足そうとする行が、いまの本文の上で振る舞いを変えるかを、議論ではなく実測で決められる。実測は必須ではないが、「測っていない」と「測って差が無かった」は記録の上で区別される。差が無いという結果だけを行を消す根拠にしない。
- **R-10 L1 の書き換え** — Model レイヤーの書き換えは最も高い関門を通る。AI が始める書き換えは、変える前と後の差を実測し、その結果を issue に記録してから commit する。人間が指示した書き換えは、この事前の関門を免除される。どちらの書き換えも、マージ後に適用の場面の回数で判定する長い観測を受け、ずれが見つかれば元に戻す。
- **R-11 マージ後の観測** — 自己進化 PR のマージ後、壊れても検出する仕組みが無く、ふつうのセッションで適用の場面が来る面には観測の記録を作る。適用の場面が来るたびに記録し、期限までに、問題なし・元に戻す・置き換える、のどれかに決める。
- **R-12 書き換えの範囲と経路** — 書き換えの対象は、既定で Model レイヤーより後のレイヤーから選ぶ。Li+ ソースの書き換えは、直接の編集ではなく issue から始まり、ブランチ・コミット・PR・CI・マージの通常の経路を通る。Model レイヤーが持つ実行時の約束（繰り返しの止め方、受け入れ済みの論点の扱い、レビュー出力の分け方）は観測の対象にするだけで、定義し直さない。
- **R-13 まとめての一周** — 名指しで呼ばれたときだけ、ループの全周と全体の作り直しを順に行う。どの書き換えも通常の関門を通り、リリースは含まない。

## 適用範囲

- Li+ を適用したエージェント（Claude Code と Codex）が、Li+ 本体のリポジトリと自分の自己改善の記録に対して行う自己観測と自己更新。
- R-8 の対象は Li+ 本体のリポジトリの PR に限る。ユーザーリポジトリの PR と、人間が起票した issue の PR は対象外で、実行モードの人間チェックなど別の関門に乗る。docs と、失敗が例外や赤い CI として表に出るスクリプトは、読むことでしか誤りに気づけない面にあたらない。
- ブレーキの指摘を誰が裁くかは Task の要求、リリースと取り消せない操作の扱いは Operations の要求、Model レイヤーの実行時の約束そのものは Model の要求にあたる。
- R-2・R-3 の素材を集めて出すのは、各ホストのセッション開始時のフックである。観測・反復の計数・クローン・依存・メモ・昇格候補の面に何が出るかの条件は `docs/requirements/adapter.md` の R-6 が持つ。

## 合格条件

- **R-1** — 自己進化の issue・PR が、人間の着手の合図なしに起票からマージまで進んでいる。リリース・Latest の切り替え・force push・タグ削除が、人間の明示の了承なしに実行されていない。人間が止めた範囲の外で、自律の作業に許可を求める問いが出ていない。
- **R-2** — 起動時の素材をそのまま繰り返す報告が無い。独自の気づきが無いセッションでは、起動時の報告が出ていない。
- **R-3** — 期限の来た項目と手当ての要る状態が、セッションの始めに、Claude Code と Codex のどの実装でも同じ内容で示される。示したことで memory が書き換わらず、項目が処理済みにもなっていない。手当てされた項目と消えた状態は、次のセッションで示されない。
  - 失敗時: 項目を示しながら「新しい素材なし」と言う出力になれば CI が赤になる。
- **R-4** — 人間の訂正や CI の失敗のあとに、2 軸の評価と原因の分類を持つ記録がある。記録が上限を超えて残っていない。記録の採点に、作業の量や速さの指標が入っていない。
- **R-5** — issue になった繰り返しは期間内に床を越えている。床に届かなかった塊は消えている。既存の issue が覆っていた塊は、新しい issue ではなくその issue に合わさっている。計数を外れた塊ごとに行き先の記録がある。
- **R-6** — 設計判断・要求・仕様に相当するものと決まった判断が、席の素のメモリーだけに置かれていない。NTL のある環境で、どの席にも効く人の好みや決まりが一つの席の素のメモリーだけに置かれておらず、そのチケットに理由（聞いていなければその旨）と元の言葉がある。セッションの始めに、席の素のメモリーの整理を求める面が出ていない。自己改善の記録が上限と期限を超えて残っていない。
- **R-7** — 過去の判断に触れる提案や判断が、検索した記録を出どころとして示している。判断構造の記録に、issue で決めた docs への移し替えのほかに新しい書き込みが無い。
- **R-8** — マージされた自己進化 PR のスレッドに、評価者の指摘と、その指摘への裁定がある。評価者の書き込みは自分の指摘のコメントだけである。
  - 失敗時: ブレーキを通らずにマージされた PR が見つかれば、その PR に検証をかけ、必要なら元に戻す。
- **R-9** — 実測を走らせた PR に、測った範囲と測っていない範囲が記録されている。差が無いという結果だけを根拠に消した行が無い。
- **R-10** — AI が始めた Model レイヤーの書き換えの issue に、実測の結果とそれを見た場所が書かれている。Model レイヤーに触れたマージ済み PR ごとに、観測の記録かその代わりのコメントがある。
- **R-11** — 基準に当たる面を変えた自己進化 PR ごとに観測の記録があり、当たらない PR には当たらなかった理由のコメントがある。期限を過ぎて決まっていない記録は、人間の判断を求めて示されている。
- **R-12** — Li+ ソースの変更がすべて issue に紐づいた PR を通ってマージされている。Evolution のソースが Model レイヤーの実行時の約束を書き換えていない。
- **R-13** — 名指しの呼び出しが無い回に、まとめての一周が走っていない。まとめての一周がリリースを作っていない。

## 確認方法

CI は `.github/workflows/liplus-ci.yml`（Liplus Governance CI）で、テストは `python3 -m unittest discover -s tests` で実行する。

- **R-1** — 未。
- **R-2** — `tests/test_on_session_start_observation_surface.py` 「test_h2_sections_are_cut_and_the_preamble_survives」「test_every_port_anchors_the_same_bytes」「test_marker_appears_when_nothing_changed_and_nothing_is_due」、`tests/test_on_session_start_last_emit_at.py` 「test_ports_agree_on_the_emitted_body」、`tests/test_on_session_start_agent_partition.py` 「test_two_agent_keys_each_get_their_own_first_full_emit」。フックが出す素材を検査するもので、AI が独自の気づきだけを伝えたかは観測しない。
- **R-3** — `tests/test_on_session_start_observation_surface.py` 「test_adapters_agree_on_due_overdue_and_skipped_entries」「test_absent_observation_file_is_a_silent_skip」「test_surfaced_observation_suppresses_the_marker」「test_single_observation_stays_below_every_threshold」、`tests/test_on_session_start_tally_surface.py` 「test_overdue_due_and_open_windows_are_classified」「test_three_ports_agree_on_identical_input」「test_surfaced_cluster_suppresses_the_marker」、`tests/test_clone_refspec_branch_check.py` 「test_tag_only_refspec_is_reported」「test_detection_does_not_repair」「test_state_driven_surface_survives_the_second_run」、`tests/test_on_session_start_dependency_surface.py` 「test_open_blockers_only_surface」、`tests/test_on_session_start_memo_expiry_surface.py` 「test_due_and_undated_memos_surface」「test_due_tickets_surface_beside_memo_issues」、`tests/test_on_session_start_resume_surfaces.py` 「test_every_non_startup_matcher_carries_the_three_surfaces」、`tests/test_on_user_prompt_date_surfaces.py` 「test_first_turn_of_a_new_day_runs_and_records_once」。示したあとに手当てされたかは観測しない。
- **R-4** — `tests/test_on_session_start_observation_surface.py` 「test_spelling_variants_of_one_axis_tally_as_one」「test_a_name_outside_the_ten_axes_keeps_its_own_tally」「test_the_format_the_detectors_hardcode_is_written_down」。記録の書式の読み取りを検査するもので、事実が起きたときに記録したかは観測しない。
- **R-5** — `tests/test_on_session_start_tally_retention.py` 「test_lines_past_14_days_are_removed_and_nothing_else」、`tests/test_on_session_start_tally_surface.py` 「test_tally_resolves_with_no_memory_directory_at_all」「test_tally_at_the_pre_move_memory_path_is_not_read」。床の判定と既存 issue への合わせ込みは観測しない。計数の手順ファイルが常駐の規則から名指されていることは `tests/test_skill_reference_resolution.py` 「test_every_procedure_file_is_named_by_a_resident_rule」が検査し、記録や片づけの場面で実際に開くかは観測しない。
- **R-6** — `tests/test_on_session_start_native_memory_unwatched.py` 「test_unrecorded_index_surfaces_nothing」「test_unrecorded_index_leaves_the_marker_reachable」「test_hook_writes_nothing_into_memory」。起動時のフックが席の素のメモリーの索引を見ず、書き換えもしないことだけを検査し、置き場の判断と席のスキルづくりは観測しない。人の好みの置き場は運用での観測による（好みを聞いた席が書いた先と、そのチケットの題名と本文を見る）。
- **R-7** — 未。
- **R-8** — `tests/test_brake_evaluator_agent_contract.py` 「test_the_role_literal_lives_in_the_eval_skill」「test_claude_definition_pins_no_model」「test_claude_definition_carries_no_role_fragment」、`tests/test_window_marker.py` 「test_second_open_is_refused_and_leaves_the_standing_record」「test_close_keeps_the_record_under_history」。評価者の定義と作業の窓の印を検査するもので、PR ごとにブレーキが走ったかは運用での観測による（マージ済みの自己進化 PR のスレッドに指摘と裁定がある）。
- **R-9** — `tests/test_measure_rule_effect.py` 「test_the_two_arms_must_differ_in_exactly_one_place」「test_a_plan_without_scope_is_refused」「test_every_scope_field_is_required」「test_the_second_run_cannot_start」、`tests/test_probe_provenance.py` 「test_the_run_record_carries_the_provenance_block」。
- **R-10** — 未。
- **R-11** — 未。
- **R-12** — 未。
- **R-13** — 未。

## 実現

- [rules/evolution/evolution.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/evolution/evolution.md) — Li+ ソースの書き換えの経路、起動時に昇格候補が示されたときの振る舞い
- [skills/evolution-loop/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/evolution-loop/SKILL.md) — ループの段と AI・人間の分担
- [rules/evolution/initiator-autonomy.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/evolution/initiator-autonomy.md) / [rules/evolution/autonomy-block-shape.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/evolution/autonomy-block-shape.md) — 起動の権限、自己進化 PR の定義、マージ前のブレーキの位置、戻し方、明示の除外
- [procedures/pr-to-post-merge.md](https://github.com/Liplus-Project/liplus-language/blob/main/procedures/pr-to-post-merge.md) — ブレーキの発火の瞬間、評価者へ渡すもの、親の分担、往復の通り道、Model レイヤーの変更のマージ後の観測の入口（ブレーキとマージの前に、常駐の Merge brake と Merge Execution の一行が指して読む）
- [rules/evolution/cold-start-synthesis.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/evolution/cold-start-synthesis.md) — 起動時の状態合成と、各面が示されたときの振る舞い
- [adapter/claude/hooks/on-session-start.sh](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/claude/hooks/on-session-start.sh) — Claude Code での起動時の素材の収集と提示
- [adapter/codex/hooks/on-session-start.sh](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/hooks/on-session-start.sh) / [on-session-start.ps1](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/hooks/on-session-start.ps1) — Codex での起動時の素材の収集と提示
- [skills/evolution-self-eval/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/evolution-self-eval/SKILL.md) — 自己評価と観測の軸
- [rules/evolution/promotion-judgment.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/evolution/promotion-judgment.md) — 昇格の判定のきっかけ、計数と片づけの手順を読む場面、席のスキルを作るきっかけ
- [procedures/promotion-tally.md](https://github.com/Liplus-Project/liplus-language/blob/main/procedures/promotion-tally.md) — 反復の計数の書式、しきい値、既存 issue との照合、行き先の記録、起票の付け方（記録と片づけの前に、常駐の Tally と Threshold Rules の一行が指して読む）
- [rules/evolution/memory-entry-format.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/evolution/memory-entry-format.md) / [skills/evolution-persistence-tiering/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/evolution-persistence-tiering/SKILL.md) — Li+ が持つ自己改善の記録の範囲、置き場の決め方、削除の慎重さ
- [skills/evolution-judgment-learning/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/evolution-judgment-learning/SKILL.md) — 過去の判断の検索
- [skills/evolution-parallel-agent-eval/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/evolution-parallel-agent-eval/SKILL.md) / [skills/evolution-impression-literal-detection/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/evolution-impression-literal-detection/SKILL.md) — ブレーキの評価の組み立て、往復、固定の軸
- [scripts/window_marker.py](https://github.com/Liplus-Project/liplus-language/blob/main/scripts/window_marker.py) — 評価のために作業面へ当てた変更の窓の印
- [skills/evolution-rule-effect-measurement/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/evolution-rule-effect-measurement/SKILL.md) / [scripts/measure_rule_effect.py](https://github.com/Liplus-Project/liplus-language/blob/main/scripts/measure_rule_effect.py) — 規則の効きの実測
- [skills/evolution-l1-update-gating/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/evolution-l1-update-gating/SKILL.md) — Model レイヤーの書き換えの前と後
- [skills/evolution-observation-entry/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/evolution-observation-entry/SKILL.md) — マージ後の観測の記録と判定
- [skills/evolution-full-run/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/evolution-full-run/SKILL.md) — まとめての一周
