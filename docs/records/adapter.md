# Adapter レイヤーの記録

Adapter レイヤー（`adapter/**`）の設計原則、理由、経緯の記録。#2322 で旧 Adapter レイヤー仕様書を削除したときに、そこにしか無かった分を移した。#2439 で `docs/C.-Update.md` を案内に縮めたときの分も足した。

#2322 の分は、旧ページの節から理由・経緯・実測の文を手を加えずに移した。その文中の「本書」「本節」「上」「下」は移す前のページを指す。#2439 の分（末尾の「更新同期手続きの理由と経緯」）は書き直して移し、文中の「上」はこのページを指す。各節の出典行は節の頭に書く。振る舞いの正本は各節が名指す `rules/` / `skills/` / `adapter/` にあり、要求は `docs/requirements/` にある。

---

## アダプターの構成の設計原則

出典: 旧 Adapter レイヤー仕様書「アダプターの構成」

アダプターレイヤーは2つの役割を持つ：

**エントリーポイント（adapter/claude/CLAUDE.md / adapter/codex/AGENTS.md）：** ホスト指示ファイルへの Li+ 注入を担う。読込順序、skill auto-invocation トリガーのマッピング、workspace 言語契約の配線を所有する。rules/ の常時読込と skills/ の auto-invocation を主軸とし、hook は Cold-start Synthesis 素材収集・PR サブ issue 補完といった runtime 固有の補助に限定する。Claude adapter では Character Instance を Claude Code 標準の output-styles 機構（session 開始時 system prompt rendering）で常駐させ、毎ターン hook 再通知は撤廃。Codex のキャラ配置・移行は本書の「Codex のキャラ設定と更新前の移行」と `Li+update.md` 4x.0 が担い、AGENTS.md には定義もリンクも置かない。ファイル名はターゲット側の生成先（`.claude/CLAUDE.md` / `AGENTS.md`）に揃え、adapter が target world の命名に染まる方針を取る。

**ランタイムバインディング（adapter/claude/hooks-settings.md + adapter/claude/hooks/*.sh）：** ホスト環境固有のトリガー実装を担う。エントリーポイントが定義するトリガー契約を、ランタイム固有のメカニズム（rules/、skills/、hook 等）へコンパイルする。script 本体は実ファイル、settings.json バインディングは markdown（hooks-settings.md）内に格納する。実ファイル = cp 対象、markdown = 抽出対象、という一貫ルールで bootstrap の挙動をファイル名から推測できるようにする。

---

## エントリーポイント本文の範囲（#2145）

出典: 旧 Adapter レイヤー仕様書「エントリーポイント本文の範囲」

`adapter/claude/CLAUDE.md` と `adapter/codex/AGENTS.md` の sentinel 区間は毎セッション全体が文脈に入る。本文には、読んだ者の行い（何を・いつ・どの条件で・誰が・何を禁じるか）を決める行だけを置く（`rules/model/liplus-coding-rule.md` Body States Behavior）。位置づけ・理由・読込の仕組みの説明と、常時ロードの rule や skill が正本として持つ内容の写しは本文に置かず、本書と正本側が持つ。本文から外した記述の置き場は次のとおり。

- **位置づけ**：アダプターはホスト指示ファイルへ Li+ を注入する入口で、意味の出所は `LI_PLUS_REPO` の `rules/*.md` と `skills/*/SKILL.md` である。読込順序はランタイムへの取り付け順であって層の優先順位ではない（`rules/model/axis-separation.md`、`rules/model/layer-definition.md`）。`Layer = L6 Adapter Layer` の 1 行は frontmatter を持たないこのファイルの層宣言として本文に残す。
- **Sheepdog Engineering の三軸**：表は `docs/G.-Sheepdog-Engineering.md` が持つ。本文に残すのは modifier 軸（AI が Li+ ソースを自ら編集する）の 1 行だけで、`skills/evolution-l1-update-gating/SKILL.md` Boundary clarification がこの行を「CLAUDE.md Sheepdog Engineering」として引く。position 軸（`.claude/` 配下、Codex では AGENTS.md の最小コア・hook が注入する `rules/`・`.agents/skills/`・`.codex/` の hook と設定を、外から被せられた制約ではなく AI の内部ツールとして読む）は態度の記述であり、initiator 軸は `Evolution_Initiator_Autonomy` の写しである。
- **`LI_PLUS_UPDATE_STATUS=unnecessary` の根拠**：hook が adapter sentinel タグと対象タグの一致、Li+config schema の正規性、言語契約の解決を確かめた結果である（上の「起動時ステータスマーカー」と `Li+update.md` の冒頭）。Codex で marker が無いのは、SessionStart hook が走らなかったとき——多くは一度きりの GUI trust が未付与のとき、または bootstrap 前——である。どちらも本文の「marker absent → step 2」で扱い、trust の案内は `docs/guides/installation.md` が持つ。
- **読込の仕組み**：Claude Code では `rules/**/*.md` が `.claude/rules/` から常時文脈に入り compaction を生存し、層は各ファイルの frontmatter が宣言する。skill は `.claude/skills/` から description 一致で自動起動する（上の「セッション継続性」）。Codex には `.claude/rules` 相当の自動読込フォルダが無く、`on-session-start` hook が導入済み `.codex/rules/**/*.md`（character_Instance.md を除く）を `additionalContext` として session 開始時に出し、resume / clear / compact でも再注入する。AGENTS.md に inline で置くのは識別・起動契約の最小コアだけで、`project_doc_max_bytes` の 32 KiB 上限の内側に収める（`Li+update.md` の 32 KiB 注記）。Codex の skill は `.agents/skills/<name>/SKILL.md`（repo scope と user scope）から trust ゲート無しで自動起動する。Codex にはサブエージェント定義ファイルを置かない（下の「サブエージェント委任」）。Cold-start Synthesis の anchor（H1 preamble）を出す matcher は startup / resume / clear / compact / fork である。
- **Character_Instance の配置**：Claude の output-styles への install、既定テンプレートの出所（`rules/model/character_Instance.md`）、初回のみ生成し既存ファイルを上書きしないことは、下の「Claude Code バインディング」の output-styles ファイルの項と `Li+update.md` が持つ。Claude 本文には配置・有効化の 1 行を残す。Codex は利用者所有の project output-styles（移行前はネイティブ設定）に置き、AGENTS.md に配置の項目・リンクを残さない（#2167）。
- **常時ロード面の写し**：`Main never reads operations skills directly when subagent is available.` が対の片割れであることの説明は `rules/operations/main-agent-procedures.md` The bar and its pair が、release 時の版種別とタグの確認は同ファイルの Human confirmation required が、brake 1 の宣言は `rules/evolution/initiator-autonomy.md` Merge brake が、それぞれ正本として常時ロード面に持つ。本文は写しを持たず、brake は 1 行の転送点で名指す。`Main / Subagent axis separation` の 2 行は、同じ本文の `Subagent does not create, move, or remove worktrees ...`、Worktree lifecycle の見出し行、skill 自動起動の行の写しとして外した（下の「Main / Subagent の軸分離」）。worktree 並列の理由と `ListAgents` の実測は下の「サブエージェント委任」節が持つ。同じ理由で、`Serial delegation does not require worktrees.` と commit serialize の軸の 1 行（どちらも `Worktree requirement applies to same-branch parallel commit only` と `Same-parent sub-issue parallelism:` が同じ行いを持つ）、`Skills need no manual re-read.`（再適用の義務は rules/ だけを名指す）、`No adapter-side trigger table is maintained.`（下の post-tool-use.sh 節が持つ）も外した（PR #2147 brake 1 round 1）。
- **本文に残した写し**：`Main agent after subagent completion:` の CHANGES_REQUESTED 行は `skills/task-pr-review-judgment/SKILL.md` の写しだが、[L. Hop Count Instrument](L.-Hop-Count-Instrument) S2 のアンカーであり、skill への転送点に置き換えるとツール跳躍が増えるので残した。`Human gate retained for:` はこの自律ブロックの範囲の縁であり、ブロック固有の範囲の縁は各ブロックに置く（当時の `rules/evolution/autonomy-block-shape.md` Block-specific carve-out。この節は #2374 で外した）ので残した。

---

## post-tool-use の出力チャネル

出典: 旧 Adapter レイヤー仕様書「post-tool-use.sh」

出力形式：Claude Code の PostToolUse hook は plain text 出力を context に注入しない。`hookSpecificOutput` JSON ラッパーで出力する必要がある：

```json
{
  "hookSpecificOutput": {
    "hookEventName": "PostToolUse",
    "additionalContext": "追加メッセージ"
  }
}
```

注：UserPromptSubmit hook は plain text がそのまま system-reminder として注入されるため、この制約は PostToolUse のみに適用される。

出力チャネルの根拠：Claude Code hooks reference（https://code.claude.com/docs/en/hooks）は、PostToolUse を含む大半のイベントで exit 0 の stdout を debug log に書き transcript には出さない、exit 0 の stderr は debug log のみで Claude は見ない、と明記している。exit 2 は PostToolUse では stderr を Claude に見せるが、同 reference が警告を届ける手段として挙げる経路であり、正常終了の痕跡には合わない。`hookSpecificOutput.additionalContext` はツール結果の隣に system reminder として Claude の context に入り、同 reference は注入テキストがセッション transcript に保存されると述べる（実 transcript では、UserPromptSubmit / SessionStart の `additionalContext` が `attachment.type = "hook_additional_context"` の記録として残る）。Codex hooks（https://developers.openai.com/codex/hooks）の PostToolUse は plain text stdout を無視し、`additionalContext` を developer context として加え、exit 2 の stderr はツール結果をフィードバックで置き換える。両ホストで、ツール結果を変えずにモデルと transcript へ届くのは exit 0 の `additionalContext` だけであるため、これを使う。`systemMessage` は両ホストとも利用者向けの warning として表示されるので、成功の痕跡には使わない。

---

## 異文字混入の検出からギリシャ文字を外した理由

出典: 旧 Adapter レイヤー仕様書「post-tool-use.sh」

ギリシャ文字は `μm` や `Δt` のようにラテン文字と隣り合う正当な用法があるため対象に含めない（#2047）。

---

## エージェント定義ファイルの再編（#1972、#2124、#2176）

出典: 旧 Adapter レイヤー仕様書「エージェント定義ファイルの再編」

`adapter/claude/agents/` は、役ごと（`implementer.md` / `brake-evaluator.md` / `dialogue-evaluator.md`）からエフォートごと（`low.md` / `medium.md` / `high.md`）へ組み替えた。#2121 で同じ形の `xhigh.md` を一度加えたが、Master 判断（2026-09-29）で外し、3 本に戻した（#2124）。3 本のどれも役を持たない——本文は「役と手順は spawn プロンプトが渡す」旨のみで、固定するのはエフォート 1 個だけであり、`model` も `tools` も名乗らない。理由は 3 本共通で、役ごとに置くと役の数だけ 3 本ずつ増え、同じ役の説明が複数本へ写る（`rules/model/subtractive-structural-beauty.md` Core principle (A) の「2 つ目の写しがずれる」形）のに対し、エフォートごとに置けば 3 本のまま固定され、役が増えても本数は変わらない。

役は、剥がした定義ファイルの本文が担っていた分だけ、spawn プロンプト側へ移した。実装委譲の役 literal は `skills/task-subagent-prompt/SKILL.md` Role literal: implementation delegate、judge 型 brake 1 評価役の役 literal は `skills/evolution-parallel-agent-eval/SKILL.md` Constraint: Effort floor が、それぞれ 1 箇所だけ保持する。役の断片をエフォート定義ファイル側へ書き戻すことは禁じる。

Codex 側 (`adapter/codex/agents/*.toml`) は当初この再編の対象外とした（Master 合意、2026-09-14）。Codex は spawn 呼び出しで `reasoning_effort` を渡せるため Claude 側と前提が異なり、役ごとの定義を残したうえで、#1973 で effort の固定だけを各 TOML から外していた。#2176 で 3 本（`implementer.toml` / `brake-evaluator.toml` / `dialogue-evaluator.toml`）とも削除した（Master 提起、2026-10-10）。Codex の子は定義ファイルを持たない組み込みエージェントとして spawn し、役は Claude と同じ spawn プロンプトの役 literal が、`model` と `reasoning_effort` は spawn call が運ぶ。Claude 側でエフォートごとの定義ファイルが要るのは effort を spawn call で渡せないためであり、渡せる Codex にはその理由が無い。`dialogue-evaluator` の役は Claude 側（#1972）と同じく引き継ぎ先を持たない。

Li+update.md Phase 4c は agents ディレクトリに対して stale removal を行わない。削除した 3 本（`implementer.md` / `brake-evaluator.md` / `dialogue-evaluator.md`）は、この変更より前にインストール済みのワークスペースの `.claude/agents/` には残り続ける。残骸を消す手順は本リポジトリの仕組みには無く、そのワークスペースを運用する人間の手に残る。Codex の `.codex/agents/` も同じで、`Li+update.md` Phase 4 codex は何も書かず何も消さないため、#2176 より前に入れた 3 本の TOML は不活性のまま残り、片付けは人の手に残る。

---

## brake 1 評価役の effort の値の経緯

出典: 旧 Adapter レイヤー仕様書「brake 1 評価役のエージェント定義」。未測定の仮説は NTL-10 で観察を待つ

2026-09-13 の Claude 実測で、定義ファイルを持たない評価役は親セッションの effort をそのまま継承しており、本 workspace の 2 セッション全件でほぼ `low` で走っていた。モデル床（sonnet 級）はモデル軸しか守っておらず、effort 軸は素通りしていた。Claude の judge 型は `low.md` frontmatter の `effort: low` で床を固定し、probe 型は親セッションを上げる。Codex は両型とも spawn call の `reasoning_effort="low"` で床を固定し、定義ファイルを置かない。

値は `low` である（Master 判断、2026-09-29）。この判断は 2026-09-13 の暫定値 `medium`（Master 判断）を置き換える。09-13 の `medium` は、`low` で観測された外し方——正解の literal に到達したうえで「保護すべき rationale」と判断して finding から外す形であり、探索の不足ではなく境界判断が保護側へ寄る形——に最小の変更で当たる位置として 1 段だけ上げた値だった。引き下げの根拠は、sonnet 級モデルが 5 から 5.5 へ更新されたことである。5.5 の `low` の評価役がこの外し方をしないことは未測定であり、仮説として扱う。観測に回す点は、5.5 の `low` で到達した literal が「保護すべき rationale」として finding から外されるかである。モデル床（sonnet 級、per-call 明示、`haiku` 禁止）はこの判断で変わらない。

---

## 小さな経緯

出典: 旧 Adapter レイヤー仕様書「セッション継続性」「Claude Code バインディング」「on-session-start.sh」「実装委譲のエージェント定義」「再開機構」

トリガーベースの再読込：PR 作成時のサブ issue 参照自動補完のみが PostToolUse hook で残存する（同じ hook が Claude Code 側でファイル書き込み後の異文字混入検出も担うが、これは再読込ではない。#2047）。それ以外の focus pointer 注入は、rules/ 常時コンテキスト化と skill auto-invocation へ移行済み（#1102 以降）。

常時注入（Working with Issues、Research Strategy）と section extraction 方式の focus pointer 注入は、rules/ の alwaysApply 化と skills/ の auto-invocation に移行したため hook から削除された（#1102）。

トリガー：`SessionStart` (matcher: `startup` / `resume` / `clear` / `compact` / `fork`) — 各セッション開始イベントで発火。一次ソースの matcher 表にある 5 つすべてを settings.json に登録する。未登録の matcher は他の entry にフォールバックせず単に hook が発火しないため、その入口では `LI_PLUS_UPDATE_STATUS` マーカーも language contract banner も出ない。`fork` は `--fork-session` + `--resume`/`--continue`、`/fork` のバックグラウンドコピー、`/branch` が該当し、Claude Code v2.1.214 より前はこれらが `resume` を報告していた。

Claude 面の本文（`low.md` / `medium.md` / `high.md`）は役を持たないため単体で成立する形の懸念自体が消える。役 literal（`skills/task-subagent-prompt/SKILL.md` 側）は単体で成立する形で書く——ホストが基底プロンプトの上に重ねるのか置き換えるのかは判別が付いていない（2026-09-11 の実測で判別不成立）。未測定の基底に対する差分として読ませる本文は、その未決着がそのまま壊す形になる。

**Claude Code**：Agent ツールの `SendMessage` で、spawn 時に返るエージェント id または名前を宛先にして再開する。新しい `Agent` 呼び出しは cold start であり再開ではない。フェーズ1の spawn で得た id を保持すること。失えば、再開が保とうとしている実装文脈そのものを失う。`ListAgents` は失った id の回収経路にならない。2026-09-26/27 の実測では、同じマシン上の他のローカルセッションは列挙されたが、別セッションが spawn したサブエージェントも、そのセッション自身が spawn して完了済みのサブエージェントも列挙されなかった。保持している id は完了済みのサブエージェントにも届く。id を宛先にした `SendMessage` で再開できた。したがって id を失った親には、同一セッション内でも後のセッションでも再開先がない。これは以下の「id は spawn したセッションの文脈にある」が述べる状態である。子に問い合わせる経路も存在しない。サブエージェントは自分の agent id を保持しないため、尋ねても宛先は得られず、宛先を持つのは spawn した側だけである。id は spawn したセッションの文脈にあるため、それを持たない親には再開先が存在しない。実装より後のセッションで裁定が走る場合は常にこの状態であり、そのとき再構成フォールバックが適用される。条件と形の正本は `skills/task-subagent-prompt/SKILL.md` Resume-phase authority boundary にあり、アダプターが持つのは「Claude 側は id 喪失の形でこれを生む」という結線だけである。

---

## 更新同期手続きの理由と経緯

出典: [縮める前の `docs/C.-Update.md`](https://github.com/Liplus-Project/liplus-language/blob/115a0173851d37147cdcf7352e303ae48780ca09/docs/C.-Update.md)。手順の正本は `Li+update.md`

- **呼び名**：旧称は「セッション起動フロー」。大半のセッションでは `LI_PLUS_UPDATE_STATUS=unnecessary` となって手続きが走らず、呼び名が実際の運用とずれていたため、v1.17.10 で「更新同期手続き」へ改めた（#1367）。
- **Linux で `gh` をフルパスで呼ぶ理由**：hook は `$HOME/.local/bin` を PATH の前に足すが、効くのは hook 自身のプロセスの中だけである。hook は後続の Bash ツール呼び出しの親プロセスにならず、シェルプロファイルにも書き込まない。そのため自動インストールの直後でも、素の `gh` が PATH で見つかる保証が無い。
- **skill をレイヤーごとの subdir に分けない理由**：公式資料が示すプロジェクトの skill の置き場所が `.claude/skills/<name>/SKILL.md` であるため（https://code.claude.com/docs/en/skills 、2026-12-27 参照）。どのレイヤーのものかは skill 名の接頭辞で表す（例: `evolution-judgment-learning`）。
- **agent ファイルの区画の問い 2 に落ちた例**：`Li+update.md` 4c.6 の問い 2（ユーザー所有の内容を巻き込まずに 1 つの連続区画で覆えるか）が No になった唯一の例は `adapter/*/agents/dialogue-evaluator.*` だった。区画を広げず、判定基準の間に挟まっていた Character_Instance literal を spawn プロンプトから渡す形にして解いた（#1948）。このファイルは後に削除した（上の「エージェント定義ファイルの再編」）。問い 2 はファイルを決める問いとして残る。
