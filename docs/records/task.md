# Task レイヤーの記録

Task レイヤー（`rules/task/*.md`、`skills/task-*/SKILL.md`）の各規定の理由と経緯の記録。#2088 で `skills/task-subagent-delegation/SKILL.md` を躓きの集合から組み直したときに、本文から外した理由を移すために設けた。

振る舞いの正本は各節が名指す `rules/` / `skills/` / `adapter/` にあり、要求は `docs/requirements/task.md` にある。各節の出典行は節の頭に書く。

---

## 委任の規定の理由と経緯（#2088）

出典: `skills/task-subagent-delegation/SKILL.md`（#2088 で本文から外した文）、および各段落に挙げた issue / PR

### 実装を常に委譲する理由

親が実装しない規定の起こりは #882 である。github-webhook-mcp #62 で親が直接オペレーションを実行した結果、親のコンテキストが膨らみ、親 issue が自動クローズされる事故が起きた。続く #886 で、親が編集してから「コミットだけして」と渡す形が構造的に破綻することが分かり、実装を含む一巡をまるごと委ねる形になった。

差分の大きさで例外を置かない（#1582 / PR #1583）。分岐する規則は適用の瞬間に判断を要求し、規則の単純さがこの規定を決めた軸である。受け入れた対価は、一行の変更でも委譲プロンプトを書く費用がかかること。判断の全体は wiki `implementation-always-delegated` にある。本文からはこの理由の文（旧文 "A rule that branches demands a judgment at its application moment, and simplicity of the rule is the axis this one was decided on. Accepted cost: ..."）を外した。

### brake 後の修正を親に戻さない理由

PR #1583 の brake 1 で、評価者 3 体が独立に同じ穴を指摘した。「判定の内側であり再委譲の点ではない」とだけ書くと、薄い委譲実装のあとに親が大きく書き直す形で、サイズの例外が「判定」の名前で戻ってくる。そのときは親の修正を、裁いた指摘が要求する範囲に閉じる条項で縛った。

#1683 / PR #1684 で、指摘を裁く主体を実装したサブエージェントの再開へ移した。親の側に修正の窓がなくなったので、それを縛る条項も要らなくなり、条項（"the parent may apply what an adjudicated finding calls for"）は狭めずに削除した。本文からは、この経緯を述べた文（旧文 "There is no parent-side revision window to bound, so the rule needs no clause bounding one — the earlier carve-out ... is removed rather than narrowed."）を外した。

### `@me` で足りる理由

親と委譲先のサブエージェントは同じ GitHub アカウントで認証する。そのため `--add-assignee "@me"` が、issue を持つことになるアカウントを名指す（#1678 / PR #1718）。本文の括弧書きにあった理由で、外した。

### 担当者と `In progress` を分ける理由

担当者を足す操作が前の担当者を外さないのは仕様である。途中での引き継ぎ自体が情報になるからで、`skills/task-subagent-state-labels/SKILL.md` Actor axis が持つ。本文には「前の担当者を外さない」という行いだけを残し、"`--add-assignee` is additive and that is the specification" を外した。

`In progress` を親が担当者と一緒に先に付けない理由は、偽のロックである（実装前の調査段階でサブエージェントが落ちると、「作業中」の主張だけが残り、誰も解除しない）。#1678 の完了条件として、将来の単純化に耐えるよう、この理由はソースに書くことになっていた。いまは Actor axis が持つので、本文は行いとその節への参照だけを残し、"Neither joins the work state — ... a running-claim set before the runner exists produces a false lock." と "Why the split is asymmetric, and how the Assignees field is read, are held at ..." を外した。

### auto と semi_auto が同じ境界を持つ理由

#1578 / PR #1579 まで、分担の一覧は auto と trigger しか挙げておらず、semi_auto のセルフレビューの主体が決まっていなかった。PR #1533 では、サブエージェントが自分の停止条件の一部としてセルフレビューを投稿し、親が後から 5 本投稿した。2 つのモードで違うのは minor / major の人間の PR 確認だけで、それは親の側のゲートである。本文では "The two modes share one subagent boundary: what differs is ..." を、親側のゲートであるという行いの一文に畳んだ。

### phase 2 で PR に書くものを内容で分ける理由

#1864 で、brake 1 の評価者と著者が PR のコメントで直接やり取りする形になった。それまで（#1787 時点）は "In phase 2 the subagent posts no PR comment at all" と書けたが、裁定が PR のコメントになったので、セルフレビューとの分離は「書くかどうか」ではなく「何を書くか」に乗るようになった。本文には、書くものの中身（その回の指摘の裁定であり、PR 全体の判定を担うものではない）を残し、"In phase 2 the subagent does write to the PR — its adjudication is a comment there — so the separation rests on what it posts, not on whether it posts" を外した。

親が指摘を読む経路について。#1733 では親が N 体分の指摘を 1 本のコメントにまとめていたが、#1864 でその段がなくなった。本文の "does not read them while relaying" は残した。親は著者の再開という形で中継だけを行い（`skills/evolution-parallel-agent-eval/SKILL.md` Procedure step 4）、その間に指摘を読まない。#2103 以降、親は再発の判定のためにだけ指摘を読む（`skills/evolution-parallel-agent-eval/SKILL.md` Procedure step 8）。

停止条件が各フェーズと各ラウンドの終わりで同じ文言であること（旧文 "the literal is the same at all of them"）は、参照先が 1 つであることから読めるので外した。

### trigger でサブエージェントがマージしない理由

#1715 / PR #1716 まで、`trigger` で誰がマージするかについて Li+ source が 4 面で割れていた。2 面（この skill の trigger の列挙、`skills/task-pr-review-judgment/SKILL.md` の APPROVED 分岐）は「サブエージェントがマージする」、残る 2 面（停止条件の文言、`rules/operations/operations.md` PR auto-merge policy）は「GitHub がマージする」だった。既存の運用記述との衝突が少ない後者に揃えた。`--auto` を有効にするのは PR 作成時なので、その行為は列挙の `PR` 項目にすでに含まれる。GitHub が承認でマージするときには、委譲先のセッションは終わっている（旧文 "by which time this session has ended"）。

### ブランチ作成の条件をこのファイルに書く理由

#1630 / PR #1677 で、adapter（L6）の Worktree lifecycle に「main がブランチを作るのは worktree を使うときだけ」を足した。この skill（L3）の `Subagent executes: branch, ...` が無条件のままだったため、worktree の経路で両者が文面上ぶつかった。brake 1 の評価者 2 体がこれを独立に指摘した。`rules/model/layer-definition.md` Cross-layer rule は、後の層が前の層を上書きして見えるときは構造エラーとして境界を直すよう定めている。L6 の側だけで例外を切る形はそれに当たるので、条件は実行の分担を持つこの skill に置いた。評価者 1 体は「adapter がこの skill を名指すので読み手は一意に着地する」として整合と判定したが、層の上下で読み替える手に当たるので採らなかった。

本文からは "The condition is stated here because this is the file that owns the execution split; ..." と、worktree の委譲ではブランチが先にある理由（"the branch is what the worktree is checked out from, so creating one inside the delegation has nothing to attach to"）を外した。

### 委譲で伝えないものの理由

細かい親の指示はオペレーションの規則とぶつかるおそれがある（#882 / PR #885、旧文 "Detailed parent instructions risk conflicting with operations rules."）。意図を伝えないのは、意図が issue 本文にすでに書かれているからである（#890 / PR #895、旧文 "Intent is already in issue body."）。

失敗報告の形式は、#886 で運用を見てから収束させるとして決めずに置いた。本文の "Format is not specified." を「形式は問わない」の一句に畳んだ。

### 隣の skill を写さない理由

この skill は委譲するかどうかの判断と、両者が何を実行するかの分担を持つ（旧文 "This skill covers the decision to delegate and the split of what each side executes."）。#1600 で発火の瞬間ごとに skill を分け、#1814 / PR #1969 で、隣の skill の節の一覧を括弧で写していた形をやめた（`task-subagent-prompt` が 6 節あるのに 4 節しか挙げておらず、後から足された節に要約が追いつかなかった）。
