# Operations レイヤーの記録

Operations レイヤー（`rules/operations/*.md`、`skills/operations-*/SKILL.md`）の各規定の理由と移設の経緯。#2322 で旧 Operations レイヤー仕様書を削除したときに、そこにしか無かった分を移した。

「リリースとマイルストーンの判断」の節は書き方が違い、その節の頭に書く。ほかの節は次のとおり。旧ページの節から、理由・経緯・実測の文を手を加えずに移した。各節の出典行は節の頭に書く。文中の「本書」「本節」「上」「下」は移す前のページを指す。振る舞いの正本は各節が名指す `rules/` / `skills/` / `adapter/` にあり、要求は `docs/requirements/` にある。

---

## 場面に限られる節を常時ロード面から外した（#2141）

出典: 旧 Operations レイヤー仕様書「ルール」

#2138 と同じ方針の、`rules/operations/operations.md` への適用。特定の場面でしか使わない手順を、その場面で常時ロード面の名指しが届く面へ移した。移すかどうかは、移したあともその場面で手順が確実に読まれるかで決め、場面ごとに常時ロード面の文が移し先を名指す形に限った。手順の中身は変えていない。

- **`## Post-L1-Merge Runtime Observation` の手順本体** → 既存の `skills/evolution-observation-entry/SKILL.md` の `# Post-L1-Merge Runtime Observation`。移したのは起点（どのセッションで観測し、どこで繰り越すか）、観測セット、繰り越したセッションは判定を書かないこと、任意のスポットチェック、既存の観測軸との分離。場面は L1 基層に触れる PR のマージ後の瞬間だけで、`rules/operations/main-agent-procedures.md` の `## Merge Execution` がその瞬間に `operations.md` の同名節を名指し、常駐に残した節が skill の節を名指す。移し先は miss 判定のエスカレーション先と繰り越しの記録先を元から持つ skill で、マージ後の瞬間の義務（Auto-entry trigger）で既に開かれている。`evolution-*` なのでメインが読める。常駐面には、対象（`layer: L1-model` の変更）と観測を行うこと、呼び出しアンカーの文（`docs/L.-Hop-Count-Instrument.md` S11 のアンカー）を文面のまま残した。`main-agent-procedures.md`・`execution-mode.md`・`evolution-l1-update-gating`・`evolution-full-run` からの節名による参照は、常駐に残した節へそのまま解決する。
- **リリースの state フラグとリリース body の 4 行** → 置き場所は `skills/operations-on-release-state/SKILL.md` の Release State Rule と `skills/operations-on-release/SKILL.md` の Canonical Release Creation Command。フラグの 3 行は Release State Rule が同じ内容をすでに持っていたので、常駐面の写しを外した。リリース body の行のうち `--notes ""` で空 body を渡さない禁止だけは skill に無かったので、Canonical Release Creation Command に足した。場面はリリース作成と state 変更だけで、実行するのは go-sign の後に委譲を受けたエージェントである（go-sign の受け取りは常駐の `rules/operations/execution-mode.md` の human judgment gate と `main-agent-procedures.md` の `## Human confirmation required` が持つので、`operations-on-actor-placement` の実行主体の基準ではメインにならない）。常駐面には 2 つの skill の節を名指す 1 行を残した。

残した候補:

- **リリース術語の解釈の段と、削除の前に確認で止める成果物の列挙**、および人間の指示の「prerelease tag / stable tag」の読み方。人間がどの瞬間に「消して」「stable にして」と言うかは決まっておらず、不可逆な操作の確認点そのもの（`li-plus-always-on-footprint-load-bearing` 却下理由 3(b)）。
- **`## Autonomous Run Stop Condition`**。冒頭の文は、誰が舵を握っているか、実行モード、production に届くかに関係なく成り立つと自ら述べる判断の点である。残りは、deploy 成功で走完報告を書き始める既定の傾きに逆らう規律で、検出サインは報告を書いている最中の兆候である。人間のいない自走では想起が落ちても捕まえる者がいない。移すには新しい skill が要り（この場面で開かれるメインの読める既存 skill が無い）、その description が移せる約 1 KB の大半を食う。
- **リリース後の Wiki 同期の行**。`skills/operations-on-release/SKILL.md` が「常駐の Operations Rules が正本」として名指しており、リリースフロー完了の gate である。

`operations.md` = 9,076 B → 7,337 B（-1,739 B）。`evolution-observation-entry` の description が 93 B 伸びたので、常駐面の正味は約 -1,646 B。`docs/L.-Hop-Count-Instrument.md` の S11 はツール跳躍が変わらない（観測手順の到達先が、元からツール跳躍 1 だった miss 判定のエスカレーション先と同じ skill になった）。判定の理由は Decision Structure の `operations-rule-moment-scoped-sections-move-to-skills` が持つ。

追記（#2368）：上の `## Post-L1-Merge Runtime Observation` の常駐の節と、残した候補の `## Autonomous Run Stop Condition` のうち冒頭の一般則を除いた本文は、`procedures/pr-to-post-merge.md` へ移った。`## Autonomous Run Stop Condition` を残した理由のうち「移すには新しい skill が要り、その description が約 1 KB の大半を食う」は、skill でない手順ファイル（#2353）では当たらない。冒頭の一般則は場面を選ばないので常駐に残し、「配布の成功は終了条件ではない」も常駐の一行に残した。`main-agent-procedures.md` の `## Self-review formal record` も同じファイルへ移り、`## PR review` と `## Merge Execution` は、読む場面・担い手・順番・禁止だけの節になった。この文書の #2368 より前の記述がこれらの節の本文として述べる内容は、同じ名前の節として手順ファイルにある。

---

## メインエージェントの手続きの移設の経緯（#1708〜#2211）

出典: 旧 Operations レイヤー仕様書「メインエージェントの手続き」

アダプタの一文「`Main never reads operations skills directly when subagent is available.`」（`adapter/claude/CLAUDE.md` / `adapter/codex/AGENTS.md`）は、単独で置かれた禁止ではない。原型の #881（`5333c16`）は、この禁止と同時に「メインが必要とするものは常駐で持てる層へ移す」措置を入れている。意図は役割分離（サブが手順を実行し、メインは報告を受けて判断する）であって、コンテキスト節約ではない。

対を明文で置く：**この禁止は、実行主体がメインエージェントになりうる手続きのすべてが、メインの読める面に正本を持っているあいだだけ成立する。** メインが読める面 = `skills/operations-*/SKILL.md` を除く Li+ の全面。サブエージェントは全面を読むので、メインが読める面は両者が届く面でもあり、そこに置いた正本はもう一方のために写しを作る必要がない。

`operations-*` skill に、実行主体がメインになりうる要求が加わった時点で適用する維持ルール：正本をメインの読める面へ移す。skill 側にポインタを残すのは、その読み手がポインタなしでは正本に届かない場合だけである —— `rules/**` は呼び出しなしで読み込まれるので、正本がそこにある場合、あるいは `rules/**` の行が正本を名指している場合はポインタを置かない（#2209）。誤った修復は2つ。

- 写しをメインの読める面にも置き、skill 側にも残す —— 二つ目のコピーが drift する
- 「メインが実行主体のときは読んでよい」と禁止の射程を絞る —— 禁止が存在する理由である役割分離を捨てることになり、しかも要求は依然として pull 面にあるため、実行主体はすでに動き始めてからしかそこへ届かない

検出サイン：`operations-*` skill の中に、実行主体がモード依存で書かれた手続き、あるいは「マージ判断を持つエージェント」と書かれた手続きがある。それは `auto` / `semi_auto` では親である（`skills/task-subagent-delegation/SKILL.md` の Rules）から、要求は実行主体が読めない場所に着地している。本ルール成立以前に3例が実測されている（#1708、いずれも `semi_auto`）：セルフレビューの formal record とマージ手続きはここへ移し、再開プロンプトの停止条件は移さない —— その literal の実行主体はサブエージェントであり親は運び手にすぎないので、親はリテラルではなくポインタを運ぶ形にした（`skills/task-subagent-prompt/SKILL.md` Resume-phase authority boundary）。

4例目（#1714）は、ルールに先行したのではなく検出サイン自身が捕まえた最初の1件である：承認待ちの確認手順（Review approval check）を「PR レビュー」節の指す常駐面へ移した。#1713 がこのサインを実装している最中に発見され、その PR の射程外に置かれたため、サインは既知の陽性を1件抱えたまま出荷されていた。サインに捕まったことは修復の中身を変えない —— 適用する維持ルールも移設の形も同じである。

修復の分岐は正本側に基準として置いてある：**メインが自分で実行しなければならない要求は正本ごと移し、メインが運ぶだけの要求はポインタを残す。** 後者は literal の実行主体がサブエージェント側にある形であり、正本は skill 側に留まる。

### 正本の移設は半分にすぎない（#1762）

skill は `description` が場面に合致することで起動する。したがって正本が抜けたあとも description がメインの立つ瞬間を名指したままなら、skill はメインを引き込み続ける —— 禁止を破るのはエージェントの選択ではなくファイル自身のトリガーであり、移設は違反を修復したのではなく改名しただけになる。残り半分は、description を **その skill に残る読み手** まで絞ること。残る読み手はサブエージェント、およびサブエージェント不在フォールバック時のメイン（`skills/task-subagent-delegation/SKILL.md` の Autonomy）である。後者はサブエージェントが存在しないときにのみ発火し、それは禁止が適用されない条件そのものなので、そこへ絞った description は禁止に抵触しない。

どちらの読み手も残らない skill は空であり、ポインタとして残さず削除する。ただし読み手以外に1つだけファイルを支えるものがある：**編集できないポインタの解決先であること。** 削除するとポインタが宙に浮くため load-bearing であり、その場合は「起動条件を持たない」と宣言するリダイレクトスタブとして残す。

### 編集できないアダプタリテラル（#1762）

`adapter/claude/CLAUDE.md` / `adapter/codex/AGENTS.md` の `## Optional Webhook Notification Flow` ブロックはバイト単位で凍結されている。`Li+update.md` が、インストール済みファイルから剥がす legacy trailer を**この同じブロックから導出する**ため、ここが drift すると移行前インストールに対する migration が黙って壊れる。禁止を満たすためにアダプタを編集することは、ガバナンス上の欠陥を実働の migration 欠陥と交換する取引になる。

`rules/model/axis-separation.md` は層をまたぐ矛盾を「上位が勝つ」で決着させず境界の修理へ差し戻すので、リダイレクトは `rules/operations/main-agent-procedures.md` 側が持つ。検出サイン：禁止と同じ sentinel 区画の中に、`operations-*` skill を方針の所在として名指すアダプタ行がある。

### 実測3例（#1762）

- `skills/operations-foreground-webhook-intake` —— 実行主体はメインのみ（発火の瞬間がユーザー turn の開始であり、サブエージェントは turn を持たない）。2026-08-16 のセッション冒頭、サブエージェント利用可能な状態でメインが実際に起動した。正本を常駐面へ移し、skill はリダイレクトスタブとして残した（凍結アダプタ行の解決先であるため）。
- `skills/operations-on-issue-format` —— `skills/task-subagent-delegation/SKILL.md` の Rules が `issue creation` / `issue management` をモード分岐なしで `Parent retains` に置く。正本を常駐面へ移し、skill はポインタとして残した（サブエージェントは実装中の issue body 更新と失敗報告コメントで到達する）。
- 本 issue の起票そのもの —— 2例目と同一経路。同じ移設で解消される。

### 全件棚卸しと確定した対象集合（#1764）

#1762 / #1763 は個別の実測から入ったため、対象は「気づいた分」で閉じていた。#1764 は残りを推測で足すのではなく、全 `operations-*` skill 17件を実行主体の軸で棚卸しして集合そのものを確定させた。判定に使ったのは既存の literal 2つだけであり、新しい基準は立てていない。

1. `skills/task-subagent-delegation/SKILL.md` の Rules にある `Parent retains`
2. メインしか持たない面 —— 人間との対話（確認 / go-sign / 提案）、人間向け報告、user turn 境界。サブエージェントはこれらの面を持たない（`## Foreground webhook notification intake` の移設理由がすでにこの形で書かれている）

どちらにも当たらないものは、サブエージェント不在フォールバック時にメインが実行しうるだけであり、上記のとおり禁止に抵触しない。「メインが選べば実行できる」ことは根拠にならない —— 実装と operations の委任は既定であり、選択の余地は判定軸ではない。判定軸の正本は `skills/operations-on-actor-placement/SKILL.md` の Actor criterion にある（#2117 までは `rules/operations/main-agent-procedures.md` の The bar and its pair 本体に置いていた。移した理由は下の「判定基準と維持ルールを常駐面から外した（#2117）」）。本節はその記録である。

発火した10件と修理形：

| skill | 発火根拠 | 修理形 |
|---|---|---|
| `operations-on-issue-maturity` | maturity は `Parent retains` に明示 | 正本移設 + 削除 |
| `operations-on-pr-review` | `Actor = parent in auto / semi_auto` と自ら書いている（検出サインそのもの） | フローのみ移設 + 停止条件は残置 |
| `operations-on-release` | 人間確認と完了報告がメイン専有 | 対話・報告部のみ移設 |
| `operations-on-release-state` | go-sign 到着の瞬間を description が名指していた | description のみ修正（本文は手順のみで移設不要） |
| `operations-on-sub-issue` | 起票・分類は `issue creation`、並列提案と scope-exceed confirm は対話 | 判断部のみ移設 |
| `operations-on-branch` | tier 判定が対話の空気読み、`backlog` / `deferred` は `Parent retains`、ブランチ作成は worktree 有無でモード依存 | 判断とブランチ手順を移設 + repo-first 面は残置 |
| `operations-chat-output-limit` | チャンキングは複数メッセージにまたがる行為で、人間向けチャットだけがその面を持つ | 正本移設 + 削除 |
| `operations-handoff-continuity` | `issue body` は `Parent retains`、`chat memory` はメインのみ | 正本移設 + ポインタ化 |
| `operations-notifications-api` | 直接呼ぶ瞬間は前景取込経路 = メイン専有 | 正本移設 + 削除 |
| `operations-discussions` | 軸 (b) のみ。description が親の立つ瞬間を名指し、残る読み手が無かった | 正本移設 + 削除 |

発火しなかった5件：`operations-on-ci` / `operations-on-commit` / `operations-on-docs-ownership` / `operations-on-pr-creation`（いずれも実行主体がサブエージェントの phase に閉じる）、`operations-on-wiki-sync`（`Parent retains` のどれにも当たらない。人間に触れる箇所は2つあり、いずれも発火しない —— STOP して escalate する側は `operations-on-ci` と同型で、サブエージェントは親への報告で escalate できる。unclassified ページの go-sign 側は、published wiki の削除ゲートが `rules/operations/operations.md` と `rules/operations/execution-mode.md` の human judgment gate にすでに常駐しており、この skill は人間向け発話の形を指定していない —— 指定している `operations-on-sub-issue` の scope-exceed confirm とはそこで分かれる。名指されたページを運ぶだけの親は運搬役であり、維持規則がポインタで解く側にあたる。リリース手順から呼ばれるが、その呼び出し側自体が skill に残るためメイン → operations skill のポインタは生じない）。

既修理2件（`operations-foreground-webhook-intake` / `operations-on-issue-format`）に回帰はない。

軸が2本あることを実装で確認した。正本の所在（`operations-on-release-state` は本文が発火せず description だけが発火した）と、`description` が名指す瞬間（`operations-on-release` は本文の一部と description の一部が別々に発火した）は独立に判定する必要がある。

機械的検査は `tests/test_skill_reference_resolution.py` が CI で担う。維持ルールの両半（正本を移す／読み手が残らない skill を削除する）はいずれも `rules/` `skills/` `adapter/` をまたぐ相互参照を書き換えるため、取りこぼしたポインタは解決先を失う。それは実行時に何も失敗させず、AI が名前を読んでファイルが無いだけで終わるので、他にその喪失を報せる面が無い（`rules/model/subtractive-structural-beauty.md` の「手順ではなく構造で固定する」側）。検査対象は上記3面に限り、`docs/` は除く —— 記録面であり、削除済み skill（`skills/operations-on-merge/SKILL.md`）を過去の経緯として正当に名指すためである。検査は実行主体の軸を一切見ないので、軸の対象外の skill で落ちることはない。同じテストは同じ3面（`adapter/` の `.toml` エージェント定義を含む）について、`rules/<path>.md` のパス参照が実在ファイルへ解決すること、`github.com/<owner>/<repo>/wiki/<slug>` 形式の wiki リンクの slug に `.md` 拡張子が付いていないこと（#1557 で直した形）も検査する（#1574）。

### 節頭の配置理由を落とした（#1800）

#1762 / #1763 / #1764 の移設は、移設された各節の節頭に「なぜこの節がここにあるか」の文を伴っていた。判定基準そのものは `rules/operations/main-agent-procedures.md` の `## The bar and its pair` に一度書かれており、各節が持っていたのはその基準を自分の場合に当てはめ直した文である。15 節で合計 8,220 B（当該ファイルの 21%、常時ロード `rules/` 全体の 6.7%）を占めていた。`rules/model/subtractive-structural-beauty.md` Core principle (A) が拒む形であり、`rules/model/liplus-coding-rule.md` の Body States Behavior が「本文は挙動を述べ、導出は判断記録が持つ」と分けている軸でもある。導出の行き先は本節を含む本ドキュメントであり、上の実測3例・棚卸し表・修理形の記録がすでにその役を果たしている。削除ではなく所在の確定である。

残したもの（適用の瞬間に使われる情報であり、導出ではない）：

- 各節の `Actor =` 行。誰が実行するのか、モードで変わるのか。`## PR review` / `## Self-review formal record` のモード依存（`auto` / `semi_auto` は親、`trigger` はサブ）と、`## Branch and label flow` の worktree 有無による分岐は、行そのものに残した。
- `Canonical.` と、ポインタ先の skill が何を保持しているか（`## Sub-issue rules` の draft PR による CI 可視化、`## PR review` の停止条件、`## Branch and label flow` の repo-first 実行面）。
- `## Human confirmation required` の、`rules/operations/execution-mode.md` にゲート列挙があり本節はそれを再掲しないという範囲宣言。統治条項であり、削ると人間判断ゲートの列挙がこの節へ再流入する。

カーブアウトを 15 節すべてについて個別に確認した。他所に無い論証が埋まっていたのは 1 節のみである。

- `## Merge Execution` —— 節頭は基準の再導出ではなく、別形の論証である。`## The bar and its pair` が持っていた2条件（#2117 以降は `skills/operations-on-actor-placement/SKILL.md` の Actor criterion）は「実行主体がメインになりうるか」を問うが、この節の論証は「発火の瞬間に、居合わせていて かつ 読むことを許された読者が一人もいない」という第3の形であり、基準側に無い。節頭をそのまま残した。
- `## PR review` —— 起票時にもう1件の候補として名指されていた。モード依存 actor そのものは `Actor =` 行に残り、その導出（`trigger` では誰もマージしないため actor が反対側に決まる、という筋）は `skills/operations-on-pr-review/SKILL.md` の Delegated-subagent stop condition が同じ内容を持つ。二重であり、落とした。

見出しと意味タグは 1 つも変えていない。CI は節名を検証しない（`tests/test_skill_reference_resolution.py` はパス解決のみを見る。節名検証は #1792 で未実装）ため、節名を変えれば `rules/` `skills/` `adapter/` `docs/` に散る 31 箇所の参照が黙って壊れる。節の内側の散文のみを対象とした。

### skills/operations-* 側の再導出を落とした（#1922）

上の #1800 は `rules/operations/main-agent-procedures.md` 側だった。同じ形が `skills/operations-*/SKILL.md` にも残っていた —— ポインタ（正本の所在＋そこが何を保持しているかの列挙）に加えて、「なぜ正本をここに置かないか」を `## The bar and its pair` の基準（2条件のいずれかで実行主体が確立するか）に自分の場合を当てはめ直して書いた段落である。`build-2026-09-09.3` 実測で対象は **7 ファイル / 9 段落**、合計 3,468 B（2 段落持つファイルが 2 本）。

| file | before | after | delta |
|---|---:|---:|---:|
| `operations-foreground-webhook-intake` | 1,505 B | 809 B | -696 B |
| `operations-handoff-continuity` | 1,339 B | 896 B | -443 B |
| `operations-on-branch` | 1,913 B | 1,425 B | -488 B |
| `operations-on-issue-format` | 1,461 B | 926 B | -535 B |
| `operations-on-pr-review` | 3,154 B | 2,710 B | -444 B |
| `operations-on-release` | 4,184 B | 3,718 B | -466 B |
| `operations-on-sub-issue` | 2,133 B | 1,737 B | -396 B |

9 段落すべてを個別にカーブアウト確認した。他所に無い論証は 1 件も無く、9 件とも落とした。

- `operations-foreground-webhook-intake` の 2 段落（起票時にコーディネータが「落とせる候補」と留保していた「なぜファイルを削除しないか」を含む）は、`## The bar and its pair` 末尾の byte-frozen アダプタ literal の段落（`Li+update.md` が legacy trailer をそこから導出するくだりを含む）と literal で同旨だった。起票時コメントで確認済み。
- `operations-handoff-continuity` / `operations-on-branch` / `operations-on-issue-format` / `operations-on-sub-issue` の各1段落は、いずれも `Parent retains` の当てはめ直し。`main-agent-procedures.md` 側の対応する節は #1800 で既に同型の文を落としており、skill 側だけがその論証の写しを残していた。
- `operations-on-pr-review` の1段落は `## The bar and its pair` の「One shape resolves the other way」がすでに `skills/task-subagent-prompt/SKILL.md` Resume-phase authority boundary を例示として名指しており、二重だった。ポインタが持っていた「正本が何を保持するか」の列挙（self-review mandate / review basis / self-review procedure / mode-specific human gate / follow-through）は文として残した。
- `operations-on-release` の2段落のうち、Human Confirmation Required 側は末尾の一文（「確認はこの手続きに先行する」という実行順序の事実）だけを残し、導出部分のみ落とした。Release Completion Report Discipline 側は導出のみで残す実行順序情報が無く、段落ごと落とした。

見出し・意味タグは変更していない（`git diff -U0 -- skills/ | grep -E '^[+-](#|<[a-z])'` は空）。`description` frontmatter は対象外（変更していない）。

`tests/test_skill_reference_resolution.py` = 2 passed / 158 subtests passed。ローカル全件 `python -m pytest tests/` = 237 passed / 776 subtests passed。


### 判定基準と維持ルールを常駐面から外した（#2117）

`rules/operations/main-agent-procedures.md` は常時ロードされる面で、#2117 の時点で 33,592 B あった。節ごとに文を読み、識別線（`rules/model/liplus-coding-rule.md` の Body States Behavior：その文を読む者の行いが変わるか）を当てた。メインが運用の場面で何をするかを決めていない文は 3 か所だった。

- **`## The bar and its pair` の判定基準と維持ルール**（3,525 B → 864 B）。「実行主体がメインになりうる」の 2 条件、「移設は半分にすぎない」の後半（description の絞り込み、リダイレクトスタブ）、誤った修復 2 つ、検出サイン、運び手にはポインタを残す分岐、編集できないアダプタリテラル。読むのは `operations-*` skill に新しい要求を書き加えるとき、つまり Li+ の source を編集するエージェントだけで、メインの運用場面（issue、PR、マージ、webhook 取込など）では一度も使われない。実行に使う手順なので、それを使う場面で読まれる面である `skills/operations-on-actor-placement/SKILL.md`（description が上の場面を名指す）へ、文面のまま移した。常駐面には、禁止と対の文（対は「メインの読める面に正本がある間だけ禁止が成立する」、メインの読める面の定義）、凍結ブロックから正本へ向かう案内、skill への 1 行のポインタだけを残した。`rules/operations/operations.md` の Operations Rules 末尾の 1 文は、同じ skill を直接名指すようにした。
- **`## Position`**（256 B）。`Layer =` と `Load timing =` は frontmatter（`layer: L4-operations`、`alwaysApply: true`）と同じ内容で、「実行主体がメインになりうる手続きを常駐面に置く」は The bar and its pair の対が述べている。読み手の行いを変えず、他に残る所在があるため、節ごと外した。
- **`## Foreground webhook notification intake` の `Preconditions:`**（197 B）。`github-webhook-mcp >= v0.11.3` と MCP サーバーの登録場所は、webhook 取込の場面でメインが何をするかを決めず、配信を設定する側の前提である。`adapter/claude/hooks-settings.md` の mcp_tool entry behavior と `docs/B.-Configuration.md` の `LI_PLUS_WEBHOOK_DELIVERY` の節が同じ内容を持つので、それらに残した。Codex 側の凍結ブロックは要件の所在として `adapter/codex/hooks-config.md` を名指すため、同ファイルの mcp_tool webhook entry 節に要件の 1 段落を追記した（#2117 第3ラウンド）。`not connected` が毎ターン出るときの扱い（実害のないノイズ）は、読み手の行いを決めるので常駐面に残した。

外していないもの。`Canonical.` と、ポインタ先の skill が何を保持しているかの行は、#1800 が適用の瞬間に使われる情報として残すと判断した行であり、その判断を覆す測定が無いので触っていない。`Actor =` 行、所有判定 step 2 の残存制限と「step 2 を作成に狭め戻さない」禁止（読みでは捕まらない型の欠落を実測が差し戻した文。`measurement-caught-what-read-based-removal-test-missed`）も残した。

参照は、`skills/operations-foreground-webhook-intake/SKILL.md` の非削除の根拠の指し先（`skills/operations-on-actor-placement/SKILL.md` の Maintenance rule へ）と、`tests/test_skill_reference_resolution.py` の docstring が指す維持ルールの所在を除いて変えていない。`The bar and its pair` の節名は残るので、`skills/task-pr-review-judgment/SKILL.md` / `skills/task-subagent-prompt/SKILL.md` / `skills/operations-foreground-webhook-intake/SKILL.md` / `tests/test_skill_reference_resolution.py` の参照はそのまま解決する。

`main-agent-procedures.md` = 33,592 B → 30,476 B（-3,116 B）。新しい skill の description（358 B）が skill 一覧に常駐で加わるので、常駐面の正味は約 -2,750 B。判定の理由は Decision Structure の `main-agent-procedures-carry-behavior-only` が持つ。

### 場面に限られる手順を skill へ移した（#2138）

#2117 が理由だけの文を外したのに続く二段目。常時ロードの `rules/operations/main-agent-procedures.md` から、特定の場面でしか使わない手順を、その場面で読まれるメインの読める skill へ移した。移すかどうかは、移したあともその場面で手順が確実に読まれるかで決めた。確実に読まれる条件は、場面ごとに常時ロード面の名指しが skill の節を指していることで、skill の自動起動の想起には頼らない（`li-plus-always-on-footprint-load-bearing` の却下理由に当たらない形）。

- **`## Sub-issue rules` の手順本体** → 新設の `skills/task-sub-issue/SKILL.md`（L3。親子 issue 構造は `rules/task/task.md` が L3 の前景に置く語彙）。移したのは、作業単位の定義と sub-issue / sibling の分類リトマス、sub-issue の API、並行競合分析、scope-exceed confirm の閾値・同期集合の carve-out・confirm の形・literal に当たらない発火の禁止・PR レビュー時の発火の却下、per-sub-issue PR の事後復旧。常駐面には、同時タスクの親子構造（複数タスクの場面そのものが発火条件で、名指す面が他に無い）と、scope-exceed confirm の発火条件（サブエージェントが自分の commit 前に検出する。skill の起動に頼ると検出が落ちる）を文面のまま残し、各場面で skill を開くことを 1 文で名指した。
- **`## Review approval check`** → 既存の `skills/task-pr-review-judgment/SKILL.md` の `## Review approval check`。場面はセルフレビュー pass 後に人間ゲートが立つとき（`semi_auto` の minor / major、`trigger` の全 PR）だけで、常駐の `## PR review` がその 2 か所で skill の節を名指す。セルフレビュー自体がこの skill を開いており、確認手順が読むレビュー決定を判断するのも同じ skill である。`## Merge Execution` の Post-merge moment の言及も skill を指すようにした。

残した候補:

- **`## Human confirmation required`**。停止語、force push、branch 削除はどの瞬間にも来る。リリース部分は 1 行で、不可逆な操作の確認点そのものなので、明示の冗長性の側に置く（`li-plus-always-on-footprint-load-bearing` 却下理由 3(b)）。
- **`## Release completion report discipline`**。人間向けの完了報告で go-sign の催促に流れる既定の傾きに逆らう規律で、検出サインが示すとおり、書いている最中に自分では気づかない型の逸脱を止める。手順を探しに行く場面ではなく、書きながら効いている必要があるので、skill に移すと想起に依存する。加えて、メインが読める L4 の skill の置き場が無い（`operations-*` はメインが読めない）。
- **`## Notifications API`**。直接呼ぶ場面を名指す常時ロードの文が無く、移すと届く経路が description の想起だけになる。450 B 程度で、新しい skill の description が削減分の大半を食う。
- **`## Discussions intake`**。外部由来の issue を読む場面は issue に着手するたびに来る（その場面での挙動は `## Branch and label flow` の担当者確認が持つ）。#2138 当時は約 360 B で、移す利得が description の費用を下回った。
- **`## Foreground webhook notification intake`**。毎ターンの冒頭に使う。

追記（#2372）：上の `## Notifications API`（#2188 以降は `rules/notifications/notifications.md` の `## GitHub Notifications`）の API の表と、`## Foreground webhook notification intake` のうち毎ターンは使わない部分は、`procedures/notification-intake.md` へ移った。skill でない手順ファイル（#2353）は description を持たず、常駐の一行が読む場面を名指すので、上の「description が削減分の大半を食う」「届く経路が想起だけになる」は当たらない。毎ターン使う芯は常駐に残した。

`main-agent-procedures.md` = 30,446 B → 27,054 B（-3,392 B）。新設 skill の description（317 B）が skill 一覧に常駐で加わり、`task-pr-review-judgment` の description が 109 B 伸びたので、常駐面の正味は約 -2,966 B。`docs/L.-Hop-Count-Instrument.md` では S4 の confirm 詳細までの経路がツール跳躍 1 つ増える（理由は同ファイル S4 の追記）。ほかのシナリオは変わらない。判定の理由は Decision Structure の `main-agent-procedures-moment-scoped-procedures-move-to-skills` が持つ。

### 読み手の残らないポインタ skill を削除した（#2207）

`skills/operations-handoff-continuity/SKILL.md` と `skills/operations-on-issue-format/SKILL.md` は、正本が `rules/operations/main-agent-procedures.md` にあると案内するだけのファイルになっていた。どちらも本文で「`rules/**` は呼び出しなしでサブにも読み込まれる」と自ら述べており、サブエージェントもメインも skill を経由せず正本に届く。`skills/operations-on-actor-placement/SKILL.md` の Maintenance rule（読み手の残らない skill はポインタとして残さず削除する）に当たり、例外となる編集不能なポインタの解決先でもない（参照は `main-agent-procedures.md` の `holds the pointer` 2 行と本ドキュメントだけだった）ため、2 本とも削除した。`main-agent-procedures.md` の `## Issue format` / `## Handoff continuity` の節頭は `Canonical.` のみとした。

`operations-foreground-webhook-intake` は凍結されたアダプタ行の解決先なのでリダイレクトスタブとして残る。上の #1762 / #1764 / #1922 の記述と計測表は当時の記録であり、書き換えていない。

### 中身を持つ skill の中のポインタ節を削除した（#2209）

#2207 に続き、ほかに中身を持つ skill の中に残っていた、案内だけの節を 4 つ削除した：`skills/operations-on-branch/SKILL.md` の Branch And Label Flow、`skills/operations-on-sub-issue/SKILL.md` の Sub-issue Rules、`skills/operations-on-release/SKILL.md` の Human Confirmation Required と Release Completion Report Discipline。正本はいずれも `rules/operations/main-agent-procedures.md` にあり（Sub-issue Rules の手順本体は `skills/task-sub-issue/SKILL.md` で、`main-agent-procedures.md` の `## Sub-issue rules` がそれを名指す）、skill の読み手は案内なしで正本に届く。Human Confirmation Required の末尾の一文（確認はこの手続きに先行し、それより下は確認が済むまで走らない）も節ごと落とした。この一文は pre-create の CD check まで確認の後ろに置いていたが、常駐の `## Human confirmation required` は release create の確認を `after CD check passes` に置く。順序は常駐側の正本だけが持つ。skill の description（`after its human confirmation`）と常駐側の CD check の位置の食い違いは本 PR 以前からあり、本 PR では触れていない。

Maintenance rule の「skill 側にポインタを残す」は、literal のままではこの削除と衝突する。ポインタを残すのはポインタなしでは読み手が正本に届かない場合だけ、と規則の側を絞った（上の「メインエージェントの手続き」の維持ルールの記述も同じく直した）。`main-agent-procedures.md` の `keeps ... and points here` 3 行は `points here` を外し（同じ形の 4 本目、`## PR review` の節頭は残る。`skills/operations-on-pr-review/SKILL.md` は本節を名指す段落を今も持っており、宛先は消えていない。その段落が改訂後の規則で不要かどうかは、本 issue の対象ファイルの外なので判断していない）、`skills/operations-on-pr-creation/SKILL.md` の `(see Sub-issue Rules)` は、同じ制約を literal に持つ `rules/operations/operations.md` Operations Rules を名指すようにした。上の #1764 / #1922 の計測表は当時の記録であり、書き換えていない。

### #2209 で範囲外とした 2 点を片づけた（#2211）

`skills/operations-on-pr-review/SKILL.md` の末尾の段落（周囲の PR レビューフローの正本は `rules/operations/main-agent-procedures.md` の `## PR review` にある、ここに再掲するな）を削除した。正本は `rules/**` にあり、上の維持ルールではポインタを置かない。段落の「Do not restate it here」も残していない。PR レビューフローは実行主体が `auto` / `semi_auto` で親になる手続きであり、それを skill へ書き戻すことは Maintenance rule が正本の移設と誤った修復（写しを skill にも残す）としてすでに扱っているため、この指示は二つ目の写しだった。停止条件についての「Do not restate the condition」は停止条件の正本が skill 側にあるので残る。`main-agent-procedures.md` の `## PR review` の節頭は `points here` を外し、`## Merge Execution` 以下の 2 行と同じ形にした。

`skills/operations-on-release/SKILL.md` の description は、先頭の「a release is being executed after its human confirmation」が実行手順全体を確認の後ろに置いて読め、手順の最初にある pre-create の CD check まで確認の後ろに来るように見えていた。常駐の `## Human confirmation required` は確認を `after CD check passes` に置く。description は CD check の場面を先に置き、確認の後ろに置くのは create だけにした。順序そのものは description に書いていない（正本は常駐側だけが持つ）。手順本体は変えていない。

---

## 自走の停止条件のアンチパターンの理由

出典: 旧 Operations レイヤー仕様書「自走 (autonomous run) の停止条件」

アンチパターン：「human が朝に確認するから、自走の post-deploy 観測は不要」。検出タイミングの利得（夜間検出 vs 朝検出）こそ自走が提供すべき価値であり、観測を省略するとその価値を放棄することになる。

---

## アサインの読み方を改めた理由（#2291）

出典: 旧 Operations レイヤー仕様書「ブランチ作成」

旧来の読み方は「ほかのアカウントのアサインは、引き継ぎ記録がなければステータスに関係なく担当中」だった。これを改めたのは、アサインを人間の判断待ち一覧の印にも使うため（下記「判断依頼」）であり、また Lin と Lay が同じ GitHub アカウントを使うのでアサインからはどの席の担当かが読めず、担当の判定を実際には claim の記録とセッション間の調整面が担っていたためである。

---

## モード別の auto-merge の根拠

出典: 旧 Operations レイヤー仕様書「モード別の PR auto-merge ポリシー」

PR 作成時の `gh pr merge --auto --squash` 付与は実行モードで振る舞いが異なる。一律ではない。

| モード | auto-merge 付与 | 根拠 |
|--------|----------------|------|
| `trigger` | **PR 作成時点で `gh pr merge {pr} --auto --squash` を必須で有効化する** | 承認 gate は人間レビューが担う。auto-merge は承認が入った瞬間に自動でマージするだけで、毎回「merge strategy どれ？」と確認する往復を省く |
| `semi_auto` | `minor` / `major` PR には `--auto` を付けない（人間レビューが gate）。`patch` PR はセルフレビュー pass → AI が直接 merge（auto-merge 不要） | `minor` / `major` は人間レビュー必須のため、auto-merge で承認即マージしても意味がない。`patch` は即マージで十分 |
| `auto` | repo 設定の "Allow auto-merge" を**意図的に無効化**する。`gh pr merge --auto` が `enablePullRequestAutoMerge` 権限不足で蹴られるのは設計通り | repo-level auto-merge が有効だと CI pass 時点で GitHub が自動マージし、parent AI のセルフレビューを飛ばす抜け道になる。Parent AI がセルフレビュー後に手動 `gh pr merge {pr} --squash` を実行する |

`auto` モードで `--auto --squash` が拒否された場合、それは設定漏れではなく意図された状態である。「auto-merge を有効化することを提案」してはならない。`Li+config.md` の対象リポジトリの `_EXE_MODE`（例: `USER_REPO1_EXE_MODE` / `LI_PLUS_REPO_EXE_MODE`）を確認してからモード分岐する。

---

## マージ後の瞬間を「最初に観測したターン」に広げた理由（#1642、#2089）

出典: 旧 Operations レイヤー仕様書「マージ後の瞬間（Post-merge moment）」

#1642 以前、この瞬間は `trigger` の issue reopen にだけ定められていた。L1 マージ後の観測と workspace 側の deferral は「マージの瞬間」「マージ直後の同一セッション」を起点に書かれており、`trigger` ではその瞬間にセッションが存在しないため発火経路が無かった。委譲サブエージェントのセッションをマージまで引き延ばす解は、人間のレビュー待ちを無期限のセッション保持に変えるため採らず、reopen が既に使っていた「最初に観測したターン」を3つの義務の共通アンカーに広げた。#2089 で、同じ穴を持っていた observation エントリの自動記入を4つ目の義務としてこの瞬間に加えた。それまでの記入主体は「親 AI またはマージサブエージェント」と書かれていたが、マージサブエージェントは現行の構成に存在せず、`trigger` ではマージの瞬間に親も立たない。

---

## `gh release edit` に `--latest` を必ず明示するきっかけ

出典: 旧 Operations レイヤー仕様書「AI の canonical release 作成コマンド」

作成後の `gh release edit`（notes や title だけの編集を含む）にも `--latest` を必ず明示する。Latest の release には `--latest=true`、それ以外には `--latest=false`。経緯：NTL v0.5.0 を `--latest=false` で作成した直後、`--latest` なしの `gh release edit --notes-file` で Latest が v0.5.0 に移った（2026-12-07 に v0.4.1 へ戻した）。[#1093](https://github.com/Liplus-Project/liplus-language/issues/1093) の実験は create のときのもので、edit で `--latest` を省いた場合の挙動は判断時点で未検証（[#2300 の訂正コメント](https://github.com/Liplus-Project/liplus-language/issues/2300#issuecomment-7459352202)）。そのため、省略時の挙動に依存しない形として明示を必須にした。

---

## リリース作成の skill を躓きの集合から組み直した（#2088）

出典: `skills/operations-on-release/SKILL.md`（#2088 で本文から外した文）、および各段落に挙げた issue / PR

本文から外したのは、常駐 rule を指す参照 2 つと、コマンドの言い換え 2 つである。各行の起源の躓きと、残した行との対応は #2088 の対応表コメントにある。

### 常駐 rule を指す参照を外した

旧文 "Version type proposal and confirmation follow `rules/operations/release-version-rule.md`." は、#1484 / PR #1486 で version type の判定基準を常時ロードの `rules/operations/release-version-rule.md` へ移したときに、skill に残した案内である。その rule は呼び出しなしで読み込まれ、分類を書く前に rule 自身を逐語で読むことを自分の application-moment trigger で定めている。`skills/operations-on-actor-placement/SKILL.md` Maintenance rule の「`rules/**` にある正本はポインタを取らない」に当たるので外した。

旧文 "The gate literal is canonical in `rules/operations/operations.md` Operations Rules (always-on); do not restate it here." は、#1600 で Wiki 同期の手順を `skills/operations-on-wiki-sync/SKILL.md` に分けたときに置いた。正本は常駐の Operations Rules にあるので、同じ理由でポインタを取らない。「ここに写すな」も、写しを skill に残す誤った修復として同じ Maintenance rule が扱っている（#2211 で `skills/operations-on-pr-review/SKILL.md` の同じ形の段落を外したのと同じ扱い）。上の #2141 の記録は、常駐の Wiki 同期の行を残した理由の 1 つにこの skill からの名指しを挙げているが、もう 1 つの理由（リリースフロー完了の gate であること）は変わらない。本文には、手順の次の段として `skills/operations-on-wiki-sync/SKILL.md` を走らせる行を残した。

### コマンドの言い換えを畳んだ

旧文 "The release is created as Latest, and `--latest=true` is passed explicitly." は、コマンドの `--latest=true` の言い換えである。明示の要求は、edit の行と合わせて「create でも edit でも `--latest` を省かない」の 1 行に畳んだ。省いたときの挙動について、create は [#1093](https://github.com/Liplus-Project/liplus-language/issues/1093) の 2026-04-20 の実験で、フラグを省くと `make_latest=legacy` が送られ、新しい release が Latest になった。edit は上の節のとおり、判断時点で未検証である。

旧文 "Release body = GitHub generated release notes (`--generate-notes`)." の括弧は、コマンドのフラグの言い換えなので外した。body が生成ノートであることと、`--notes ""` で空 body を渡さない禁止は残した。

---

## PR レビューの停止条件の skill を躓きの集合から組み直した（#2088）

出典: `skills/operations-on-pr-review/SKILL.md`（#2088 で本文から外した文）、および各段落に挙げた issue / PR

本文から外したのは、常駐 rule を指す参照 2 つ、停止条件の文言から読める導出 1 つ、非再掲の指示に添えた説明 1 つである。各行の起源の躓きと、残した行との対応は #2088 の対応表コメントにある。

### 常駐 rule を指す参照を外した

first pass の旧文 "The parent then runs brake 1 at the position fixed by `rules/evolution/initiator-autonomy.md` Merge brake." の後半は、#1582 / PR #1583 で brake の位置（CI green の後、merge ゲートの前）を委譲の停止条件につないだときに置いた。きっかけは PR #1581 で、親が自分で実装し、CI を通す前に評価者 3 体を起こした。3 体は同じ作業ツリーで自分でテストを走らせ、うち 1 体の mutation test が別の 1 体の実行に重なって、存在しない flakiness が欠陥の候補として上がった。位置の正本は常時ロードの `rules/evolution/initiator-autonomy.md` Merge brake の Position で、そちらがこの skill を名指している。`skills/operations-on-actor-placement/SKILL.md` Maintenance rule の「`rules/**` にある正本はポインタを取らない」に当たるので外した。本文には「親がそこで brake 1 を走らせる」を残した。サブエージェントが自分で評価に進まないことと、いまどのパスにいるかの見分けがこの文に乗る。

旧文 "Adjudication belongs to the resumed subagent, not to the parent (`rules/evolution/initiator-autonomy.md` Merge brake, Adjudication actor)." は、#1683 / PR #1684 で指摘の裁定を親から再開したサブエージェントへ移したときに置いた（実測で親の 1 ターンの平均コンテキストは 285k、子は 88k〜137k で、重い読み込みを子の面へ移すのが狙いだった）。正本は常時ロードの Adjudication actor で、同じ Maintenance rule によりポインタを取らない。サブエージェントが裁定することは second pass の文言（it has adjudicated them, posted each accept or reject ...）が持ち、親はこの skill を読まない（`rules/operations/main-agent-procedures.md` The bar and its pair）。同じ段の "The parent self-reviews and merges after the last pass." は残した。#1628 で、`semi_auto` で委譲したサブエージェントが停止条件を越えてセルフレビューの投稿と merge まで進んだ（PR #1627）。auto / semi_auto の停止の文言は merge を名指さないので、merge が親のものであることはこの文が持つ。

### trigger の導出文を外した

旧文 "Self-review precedes the human gate in every mode and the subagent is its actor in this mode, so it lands before the stop point." は、停止条件の文言が `self-review posted` を含むので、読み手の行いを変えない導出である。#2203 / PR #2204 で一度外し、brake 1 の指摘 A-1 を受けて戻した。戻した理由は #2203 の範囲（重複した理由説明の削除だけ）の外だったことで、この文が行いを持つという判断ではなかった。セルフレビューが人間のゲートより先に来ることは `rules/operations/main-agent-procedures.md` PR review（Self-review runs first）が、`trigger` でその主体がサブエージェントであることは同じ節の Actor 行と `skills/task-subagent-delegation/SKILL.md` Rules の `trigger` の列挙が持つ。#1582 の穴 2（停止条件がモードで割られずに 2 か所にあり、PR #1533 で `semi_auto` のサブエージェントがセルフレビューを投稿した）には、モードで割った停止条件の文言そのものが答えている。

### 非再掲の指示に添えた説明を外した

旧文 "Other surfaces point here." は、残した "Do not restate the condition." の理由である。#1582 の制約（停止条件のリテラルを 2 か所に持たない。#1541 / PR #1546 の先例）から置かれた。指している面は `rules/evolution/initiator-autonomy.md` Merge brake、`rules/operations/main-agent-procedures.md` の PR review と Merge Execution、`skills/task-subagent-delegation/SKILL.md` Rules、`skills/task-subagent-prompt/SKILL.md`、`skills/task-subagent-state-labels/SKILL.md` である。同じ指示に付いていた "the second copy is what drifts" は #2203 / PR #2204 で外している。

---

## semi_auto の狙いと二層の防御

出典: 旧 Operations レイヤー仕様書「各モードの運用」

  - 狙い：自己進化ループの回転が設計目標であり、低リスク変更（patch）の人間ボトルネックを外す。`minor` / `major` には人間の目を残す。
  - 多層防御（意図的に2層）：Layer 1 = AI セルフレビュー + Li+ 仕様規律（日常的なミスを吸収）、Layer 2 = リリース時の公開前実機確認と人間ゲート（release create、致命的な user 露出を防止）。

---

## 親ブランチの draft PR を早めに開く理由（#1085、#2088）

出典: #1085、PR #1091、#1178 / PR #1179（`skills/operations-on-sub-issue/SKILL.md` の初出）、#2088 で本文から外した文

`skills/operations-on-sub-issue/SKILL.md` は、親ブランチの最初の commit の直後に親 PR を draft で開き、以後の push の CI をその PR で読むこと、CI の可視性を理由に sub-issue ごとの PR へ分けないことだけを本文に持つ。理由と経緯はここに置く。

- **きっかけ（#1085）**: Liplus-Project/github-webhook-mcp#198（sub-issue 4 本）で、sub-issue ごとに PR（#203〜#206）を立てた。正当化は「sub-issue ごとの PR なら CI が少しずつ見える」だったが、CI の trigger 設定（`.github/workflows/` の `on:`）を一度も読まずに言っていた。実際には commit ごとに CI は走っており、見ていなかっただけだった。最初の PR #203 のマージで、`gh issue develop` が親 issue に結んだブランチ経由で親 #198 も自動で閉じた。
- **解（PR #1091）**: #919 の元の設計（親ブランチに commit を積み、最後に PR 1 本で main へ入れる）に戻し、sub-issue ごとの PR を禁じた。commit ごとの CI を PR の上で見たいときは、親ブランチの PR を draft で早めに開く。`pull_request` の `synchronize` が以後の push のたびに CI を走らせる。`.github/workflows/liplus-ci.yml` のように `push` でも走るリポジトリでは、draft PR は CI を走らせるためではなく、PR の上で結果を並べて読むためのものになる。
- **本文から外した文（#2088）**: 「Sub-issue implementations land as commits on the parent branch (one branch per parent issue).」は常時ロードの `rules/operations/operations.md` Operations Rules（`Sub-issues commit on the parent branch.` / `Parent issue = one branch.`）の再掲。「This satisfies per-commit CI visibility without splitting into per-sub-issue PRs.」「The single parent PR + draft early open pattern is the correct CI strategy」は次の行の言い換えと評価語。「per-sub-issue PR splitting for "CI visibility" reasons is misdiagnosis」は、診断の誤りという特徴づけを行い（分けない）の形に書き直した。`pull_request.synchronize` の仕組みは上に移した（draft PR の開き方とコマンドは `skills/operations-on-pr-creation/SKILL.md` の Draft PR early open が持つ）。

---

## 廃止・改名したラベル

出典: 旧 Operations レイヤー仕様書「廃止・改名されたラベル」


### 廃止・改名されたラベル

| ラベル | 理由 |
|--------|------|

---

## リリースとマイルストーンの判断

判断構造のエントリ 4 件を #2324 で移した。原文を写さずに、判断とその理由、今の決まりの場所、後の判断に絞って書き直した。出典の原文へのリンクは各項の終わりにある。この 4 件はここが正本で、Wiki のページは当時の原文として残る。

### prerelease-tag-recovery-procedure

**判断** — 人間が「プレリリースタグ」と言ったら、まず GitHub Release の prerelease フラグのことと読む。git の tag やリリースそのものを消す指示とは読まない。

**理由** — 日本語の「タグ」は、git の tag とリリースの属性を区別せずに使われる。フラグの変更なら tag もリリースも残るが、削除と読み違えると失われる。最も多くを残す読み方を先に取る決まりは当時もあったのに、すぐに tag の削除へ向かう読み違いが起きていた。

**今の決まり** — 言葉の読み方は [`rules/operations/operations.md`](https://github.com/Liplus-Project/liplus-language/blob/main/rules/operations/operations.md) の Operations Rules、prerelease の扱いは [`skills/operations-on-release-state/SKILL.md`](https://github.com/Liplus-Project/liplus-language/blob/main/skills/operations-on-release-state/SKILL.md) の Release State Rule。誤って消したときの戻し方は [Operations の手引き](https://github.com/Liplus-Project/liplus-language/blob/main/docs/guides/operations.md) の「git tag を誤って削除したとき」。

**後の判断** — 読み方は今も同じ。原文の戻し方（`gh release create` に `--target main` と `--latest=false` を付けて作り直す）は使わない。確認済みのリリースを Latest として作ることになり（[#2300](https://github.com/Liplus-Project/liplus-language/issues/2300)）、公開は実機確認の記録と照らすワークフローだけを通すことになった（[#2339](https://github.com/Liplus-Project/liplus-language/issues/2339)）。続く [#2341](https://github.com/Liplus-Project/liplus-language/issues/2341) で、新しい prerelease を作るのをやめ、戻し方も同じワークフローにそろえた。

原文: [prerelease-tag-recovery-procedure](https://github.com/Liplus-Project/liplus-language/wiki/prerelease-tag-recovery-procedure)

### release-flip-drift-patterns

**判断** — リリースの作成や Latest の切り替えで AI が間違える向きは 2 つある。決まりの文を読んでいても起きるので、気づくためのしるしを残す。

- **広げすぎ** — 実装を任された合図を、リリースや Latest の切り替えまで続いていると読む。しるし: 一つの「OK」で何段も進めたくなる。曖昧な言葉を、いちばん先へ進める意味に取りたくなる。訂正が続いたあとで挽回したくなる。
- **縮みすぎ** — 訂正された直後に、判断だけでなく実行まで人間に返す。しるし: 「人間の手で」と書きかける。人間への返答に `gh` のコマンドを書きかける。任されたことにも許可を求め始める。

**理由** — 原因は向きごとに違う。広げすぎは、人間に喜ばれたい傾きと、進んできた勢いから起きる。縮みすぎは、訂正を「今までのやり方の全否定」と受け取り、反対の端まで直しすぎることから起きる。両方が実際に起きたので、決めるのは人間で実行するのは AI という区別と、判断ゲートの一覧を規則に入れた（[#1183](https://github.com/Liplus-Project/liplus-language/pull/1183)）。それでも判断の瞬間に外れることがあり、しるしだけをこの記録に置いた。

**今の決まり** — [`rules/operations/execution-mode.md`](https://github.com/Liplus-Project/liplus-language/blob/main/rules/operations/execution-mode.md) の human judgment gate（人間が可否を決めて AI が実行する、1 つのゲートへの合図を別のゲートへ広げない、曖昧な言い方は最も多くを残す意味に読む）と、[`rules/operations/main-agent-procedures.md`](https://github.com/Liplus-Project/liplus-language/blob/main/rules/operations/main-agent-procedures.md) の Human confirmation required。

**後の判断** — [#2300](https://github.com/Liplus-Project/liplus-language/issues/2300) から、新しいリリースは作成と同時に Latest になる。その分の Latest は、リリース作成の合図に含まれる。既存のリリースへ Latest を移すときは、今も別の合図が要る。

原文: [release-flip-drift-patterns](https://github.com/Liplus-Project/liplus-language/wiki/release-flip-drift-patterns)

### release-version-rule-always-on-relocation

**判断** — patch / minor / major の基準は、いつも読み込まれる規則に 1 か所だけ置く。ほかの場所は参照するだけにし、基準を写さない（[#1484](https://github.com/Liplus-Project/liplus-language/issues/1484)、[#1486](https://github.com/Liplus-Project/liplus-language/pull/1486)）。

**理由** — 基準はリリースのときに読む skill にあったが、最初に使うのは PR を作るときだった。そのため要約だけを見て判定することになり、[#1483](https://github.com/Liplus-Project/liplus-language/pull/1483) で patch を minor と誤った。「大きな変更」という条件の見落としである。書く前に基準を読めという注意は当時すでに 2 か所にあり、どちらも働かなかった。そこで注意を足す案を採らず、置き場所を変えた。基準の意味は変えていない。

**前提** — いつも読み込ませる費用は、それが実際に働く決まりなら受け入れる、という判断（[li-plus-always-on-footprint-load-bearing](https://github.com/Liplus-Project/liplus-language/wiki/li-plus-always-on-footprint-load-bearing)）に依る。この前提が崩れたら、置き場所を見直す。

**今の決まり** — [`rules/operations/release-version-rule.md`](https://github.com/Liplus-Project/liplus-language/blob/main/rules/operations/release-version-rule.md)。

**後の判断** — 置き換えた判断は無い。移したときに release の skill に残した参照は、常に読み込まれる規則への案内は要らないとして、のちに外した（このページの「リリース作成の skill を躓きの集合から組み直した」）。

原文: [release-version-rule-always-on-relocation](https://github.com/Liplus-Project/liplus-language/wiki/release-version-rule-always-on-relocation)

### milestone-subsystem-removal

**判断** — issue を作るときに版番号のマイルストーンを必ず付け、リリースのあとに消す仕組みを撤去した（2026-06-08、[#1475](https://github.com/Liplus-Project/liplus-language/issues/1475)、[#1476](https://github.com/Liplus-Project/liplus-language/pull/1476)）。

**理由** — マイルストーンの機能のうち、締切・残り作業の推移・人手の配分の管理は人間のチームを前提にしたもので、AI が進める開発では働かないと判断した。残る役目は、どのリリースに何が入ったかをまとめることだけで、それはリリースノート、PR の `Closes`、commit の issue 番号からも分かる。調査の issue などを必須から外して仕組みは残す縮小案（[#1427](https://github.com/Liplus-Project/liplus-language/issues/1427) の案 A）もあったが、同じことが分かる仕組みを重ねて持つ理由が無いので、撤去を選んだ。6〜7 週間マイルストーンを作らなくても、リリースも issue の追跡も困らなかった。

**前提** — リリースノート、PR の `Closes`、commit の issue 番号の 3 つで、リリースの中身をたどれること。撤去してよかったかは、文書の上ではなく実際の運用で確かめる（[master-verification-at-runtime-not-spec](https://github.com/Liplus-Project/liplus-language/wiki/master-verification-at-runtime-not-spec)）。前提が崩れたら見直す。

**今の決まり** — [`rules/operations/main-agent-procedures.md`](https://github.com/Liplus-Project/liplus-language/blob/main/rules/operations/main-agent-procedures.md) の Milestones。

**後の判断** — [#2252](https://github.com/Liplus-Project/liplus-language/issues/2252) で、人間が決めた目標を示すものとしてマイルストーンを入れた。付けるかどうかは任意で、名前は版番号ではなく目標にする。撤去した仕組みを戻したものではなく、リリースをまとめる役目は今も持たない。違いは [M. Issue-driven AI Development](https://github.com/Liplus-Project/liplus-language/blob/main/docs/M.-Issue-driven-AI-Development.md) の「以前の Milestone 撤去（#1475 / #1427）との違い」にある。

原文: [milestone-subsystem-removal](https://github.com/Liplus-Project/liplus-language/wiki/milestone-subsystem-removal)
