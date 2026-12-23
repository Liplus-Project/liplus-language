# 通知

## 目的

GitHub から届く出来事（webhook イベントと GitHub の Inbox）を、前景で人間と話しているエージェントが取りこぼさずに受け取り、いまの作業に関係するものだけを会話へ出せるようにする。同じ受け取り先を複数の AI やセッションが共有していても、互いの未処理分を勝手に消さない。

## 要求

- **R-1 毎ターンの確認** — 前景のエージェントは、ユーザーの各ターンで返答する前に、その環境で使える受け取り先を 1 回確認する。配信の形（エージェントが自分で取りに行くか、届いたものが文脈に差し込まれるか）によらず、届いたものの扱い方はそのターンの始めに示される。
- **R-2 受け取り方の選択** — イベント駆動の配信が使える環境ではそれを使い、使えない環境では取りに行く形で代える。受け取り先どうしに優先順位は付けず、使えるものはすべて確認する。配信の形を選ぶ設定値は、どのホストのどの実装でも同じ意味に読まれ、同じものが二重に届くことも、どこからも届かないことも起こさない。
- **R-3 出すものを選ぶ** — 会話へ出すのは、いまの作業（リポジトリ、issue / PR、ブランチ）に一致するもの、作業を止めうる例外的に重要なもの、R-5 で保留が解けなかったものに限る。関係があるか安く判断できないものは、黙って残す。
- **R-4 消すのは明示の操作だけ** — 受け取り先は、既定では読むだけで状態を変えない。既読・完了・確保・掃除は、それぞれ明示の操作でだけ起こる。別のセッションが確保したものは、明示しない限り奪わない。掃除の対象は、時間がたった無害な自動通知に限る。
- **R-5 自分の操作と他人の出来事の区別** — 届いたものが自分のセッションの操作の結果（push、PR、issue、コメントなど）かどうかは、感覚ではなく決まった手順で判定する。自分のものは到達の確認としてその場で処理済みにし、ためておかない。他人のものは残す。判定できないものは処理せずに保留し、次の確認でもう一度判定して、それでも決まらなければ持ち主不明として 1 回だけ会話で名指しする。
- **R-6 処理済みの印** — 扱い終えた webhook イベントと Inbox のスレッドには、必ず処理済み（既読または完了）の印を付ける。
- **R-7 使えない受け取り先** — 使えない受け取り先（接続が無い、補助スクリプトや状態フォルダが見つからない、トークンが無い・拒まれる）は黙って飛ばす。飛ばしたことを「未処理なし」と報告しない。状態フォルダは名前だけでは決めず、中身の形で確かめる。
- **R-8 トークンの扱い** — GitHub Inbox を読むトークンは環境変数の参照で渡し、値をコマンド文字列や会話に書かない。

## 適用範囲

- 返答の前にローカルのコマンドを実行できるホストで、前景のエージェント（親）が行う。サブエージェントは受け取りを行わない。
- ローカルの webhook 状態フォルダは、Li+ をクローンで使う構成でだけ受け取り先になる。
- GitHub Inbox は、通知を読める classic PAT が環境変数にあるときだけ受け取り先になる。MCP は要らない。
- CI・レビュー・リリースの待ち方そのものは Operations の要求にあたる。

## 合格条件

- **R-1** — どの配信モードでも、ターン開始時に届いたものの扱い方（会話に出す範囲の絞り込みと処理済みの印）が示される。エージェントが自分で取りに行くモードでだけ、取りに行く指示が出る。
- **R-2** — 同じ設定値が、すべてのホスト実装で同じ分岐になる。大文字小文字だけ違う値や未知の値は、どの実装でも同じように扱われ、未知の値は名指しされる。イベント駆動のモードでは、取りに行く経路が設定から外れる。
  - 失敗時: 実装間で分岐が食い違えば CI が赤になる。
- **R-3** — 会話に出た通知が、いまの作業に一致するもの・例外的に重要なもの・保留が解けなかったものだけである。関係の判断できない通知が会話に出ず、消えてもいない。
- **R-4** — 読むだけの確認の前後で受け取り先の状態が変わらない。既に確保されたイベントを別のセッションが既定で確保しようとしても確保できない。掃除で消えるのは、時間がたった自分たちの成功通知だけである。
- **R-5** — 自分の操作の結果は、その確認のうちに処理済みになっている。他人の出来事は残っている。判定できなかったものは、次の確認のあと 1 回だけ持ち主不明として名指しされ、その後は名指しされない。
- **R-6** — 扱い終えたイベントとスレッドが、次の確認で未処理として残っていない。
  - 失敗時: 印を付け忘れると未処理がたまるので、その回の確認で付け直す。
- **R-7** — 受け取り先が無い環境で、確認は何も出さずに終わり、「未処理なし」と言わない。印となる中身を持たないフォルダは状態フォルダとして選ばれない。
- **R-8** — コマンド文字列・会話・記録にトークンの値が出ない。

## 確認方法

CI は `.github/workflows/liplus-ci.yml`（Liplus Governance CI）で、テストは `python3 -m unittest discover -s tests` で実行する。

- **R-1** — `tests/test_on_user_prompt_webhook_rearm.py` 「test_handling_half_is_emitted_in_every_delivery_mode」「test_the_rearm_points_at_the_canonical_instead_of_copying_it」「test_call_half_is_emitted_where_the_ai_is_the_caller」「test_call_half_is_suppressed_where_something_replaces_it」「test_every_port_emits_the_same_section」。ターン開始時に出る文言を検査するもので、エージェントが実際に確認したかは観測しない。
- **R-2** — `tests/test_config_value_parity.py` の `DeliveryTestCase`（「test_mixed_case_value_does_not_suppress_the_call_half」「test_unknown_value_is_named_on_every_port」「test_documented_values_stay_silent」「test_key_spelling_is_case_sensitive_on_every_port」「test_every_port_names_it_the_same_way」）、`tests/test_settings_template_delivery_rendering.py` 「test_channel_render_drops_the_mcp_tool_entry_only」「test_stated_removal_matches_the_literal_object」。
- **R-3** — `tests/test_check_webhook_notifications.py` 「test_inspect_pending_classifies_foreground_notable_and_cleanup」「test_infer_numbers_from_branch_names」。補助スクリプトの分類だけを検査し、会話へ出したかは観測しない。
- **R-4** — `tests/test_check_webhook_notifications.py` 「test_mark_events_read_preserves_history」「test_claim_ids_preserves_existing_claim_by_default」「test_cleanup_safe_success_removes_only_old_internal_success」「test_consume_pending_removes_events_and_artifacts」。
- **R-5** — 未。
- **R-6** — 運用での観測: 確認のあとに未処理の一覧（`mcp__github-webhook-mcp__get_pending_status` / `list_pending_events`、GitHub Inbox の `GET notifications?all=false`）を読み、扱い終えたものが残っていない。
- **R-7** — `tests/test_check_webhook_notifications.py` 「test_no_source_payload_is_silent_noop」「test_resolve_state_dir_rejects_directory_without_state_dir_shape」「test_resolve_state_dir_rejects_configured_path_without_shape」「test_resolve_state_dir_falls_through_to_parent_candidate」「test_resolve_state_dir_accepts_every_marker」。
- **R-8** — 未。

## 実現

- [rules/notifications/notifications.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/notifications/notifications.md) — 配信の形ごとの受け取り方、毎ターンの前景での確認、見た目で決まる範囲の所有の判定、GitHub Inbox の扱い、手順ファイルを読む場面
- [procedures/notification-intake.md](https://github.com/Liplus-Project/liplus-language/blob/main/procedures/notification-intake.md) — 受け取り先とローカル状態フォルダの探し方、配信モードごとの違い、所有の判定の各段と保留の出口、GitHub Inbox の API（常駐の一行が、それぞれの場面の前に指して読む）
- [scripts/check_webhook_notifications.py](https://github.com/Liplus-Project/liplus-language/blob/main/scripts/check_webhook_notifications.py) — ローカル状態フォルダの確認・既読・確保・掃除
- [adapter/claude/hooks/on-user-prompt.sh](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/claude/hooks/on-user-prompt.sh) — Claude Code でのターン開始時の再提示
- [adapter/codex/hooks/on-user-prompt.sh](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/hooks/on-user-prompt.sh) / [on-user-prompt.ps1](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/hooks/on-user-prompt.ps1) — Codex でのターン開始時の再提示
- [adapter/claude/hooks-settings.md](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/claude/hooks-settings.md) — 配信モードごとのフック設定
