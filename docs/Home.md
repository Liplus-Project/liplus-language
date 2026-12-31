# Li+ Wiki

Li+ 自体はここで閉じた定義に固定しない。
この公開面では、`Li+ language` を **最高級プログラム言語**、`Li+ program` を **AIエージェント上でその言語を走らせる実行系**、`Li+AI` を **対話型コンパイラ** として扱います。

Li+は、要求仕様書、優先順位、行動規則、再適用条件をレイヤーとして固定し、AIがどう判断し、どう実行し、どこで止まり、どう自己修正するかを定義します。

Li+は新しい構文を定義しません。**プロンプトより一段上の層で、接続済みAIエージェントをどう統治して動かすか** を定義します。

Li+ v1.0.0 の成立条件は到達済みとみなし、現在の本番はその一般化です。

`docs/` は人間向けの文書です。AI やランタイムが実行時に読む本体は、リポジトリの `rules/`・`skills/`・`procedures/`・`adapter/` と、ルート直下の `Li+config.md`・`Li+update.md` です。

---

## 要求仕様書

各レイヤーが何を満たすかを定義する。どう振る舞うかの正本は `rules/` と `skills/` にある。実装前に作成または更新し、issue で採用された要件をまとめる。

| ページ | 内容 |
|--------|------|
| [Model 要求](requirements-model) | モデルレイヤーの要求仕様 |
| [Evolution 要求](requirements-evolution) | 進化レイヤーの要求仕様 |
| [Task 要求](requirements-task) | タスクレイヤーの要求仕様 |
| [Operations 要求](requirements-operations) | オペレーションレイヤーの要求仕様 |
| [Notifications 要求](requirements-notifications) | 通知レイヤーの要求仕様 |
| [Adapter 要求](requirements-adapter) | アダプターレイヤーの要求仕様 |

## 記録と手引き

| ページ | 内容 |
|--------|------|
| [Model 記録](records-model) | モデルレイヤーの理由と実測の記録 |
| [Evolution 記録](records-evolution) | 進化レイヤーの理由と実測の記録 |
| [Task 記録](records-task) | タスクレイヤーの理由と経緯の記録 |
| [Operations 記録](records-operations) | オペレーションレイヤーの理由と移設の経緯 |
| [Notifications 記録](records-notifications) | 通知レイヤーの経緯と見通し |
| [Adapter 記録](records-adapter) | アダプターレイヤーの設計原則と経緯 |
| [Operations の手引き](guides-operations) | PR タイトルの例、push の認証、tag の復元 |

---

## 参考文書（A–D）

構想・設定・導入手順などの参照資料。

| ページ | 内容 |
|--------|------|
| [A. Concept](A.-Concept) | Li+の概要と navigation、Lin/Lay コメント、動作環境（README への案内と試行履歴） |
| [B. Configuration](B.-Configuration) | 設定リファレンス |
| [C. Update](C.-Update) | アダプター / 設定の更新同期手続きの案内 |
| [D. Installation](D.-Installation) | Quickstartセットアップ手順 |

---

## 設計思想（DiDD ＋ E–H）

Li+ プログラムの設計思想。三軸（対話駆動 / 構造駆動 / 現実駆動）を束ねる総称が **DiDD（対話駆動開発）**、各軸を軸別に蒸留した独立 docs が E–H。

| ページ | 担う軸 |
|--------|--------|
| [DiDD（対話駆動開発）](DiDD) | 三駆動を束ねる総称（対話駆動 / 構造駆動 / 現実駆動）、看板コピーと命名 |
| [E. Li+language](E.-Li+language) | Li+ language の定義と三位一体（要求仕様 = code、対話型コンパイラ、外部記憶） |
| [F. Behavior-First](F.-Behavior-First) | 動いている挙動が正しさ（foundational invariant、CI = 現実判定装置、Ceiling-by-design） |
| [G. Sheepdog-Engineering](G.-Sheepdog-Engineering) | 装具を頭の中に置く（ハーネス → アジリティ → シープドッグ、pal / Lilayer、Character_Instance） |
| [H. Roles-and-Evaluation](H.-Roles-and-Evaluation) | 役割分離と評価軸（human / AI / Lin / Lay の役割、AI 実機の振る舞いが評価面） |

---

## ソース形式・計測（K–L）

Li+ source ファイル (`rules/*.md` / `skills/*/SKILL.md`) の構造仕様と、常時ロード分に対する計測面。

| ページ | 内容 |
|--------|------|
| [K. Source-File-Format](K.-Source-File-Format) | semantic tag wrap 形式 (Option Y, H1+H2, lowercase kebab-case) の規約と運用 |
| [L. Hop-Count-Instrument](L.-Hop-Count-Instrument) | 跳躍数計測の固定面（12シナリオ集合・計数規則・baseline・経路ゼロ検査） |

---

## 運用の考え方（M）

個々のルールが「なぜこの形なのか」と全体像を、ルールの文面を写さずに説明する。

| ページ | 内容 |
|--------|------|
| [M. Issue-driven-AI-Development](M.-Issue-driven-AI-Development) | Issue の 4 層（本文 / コメント / Related Issues / 状態）、人間は Milestone で目標を決め AI が Issue を回す分担、知識の置き場と探し方の分離、判断構造 Wiki の位置 |
