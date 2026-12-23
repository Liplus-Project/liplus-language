# Notifications レイヤーの記録

Notifications レイヤー（`rules/notifications/notifications.md`）の経緯と見通しの記録。#2322 で旧 Notifications レイヤー仕様書を削除したときに、そこにしか無かった分を移した。

旧ページの節から、理由・経緯・実測の文を手を加えずに移した。各節の出典行は節の頭に書く。文中の「本書」「本節」「上」「下」は移す前のページを指す。振る舞いの正本は各節が名指す `rules/` / `skills/` / `adapter/` にあり、要求は `docs/requirements/` にある。

---

## rules/notifications/ を立てた経緯（#2188）

出典: 旧 Notifications レイヤー仕様書「現状（ひな型）」

L5 Notifications Layer の受け取り手順は `rules/notifications/notifications.md`（`layer: L5-notifications`、常時ロード）に置く（#2188）。以前は channel 配信 GA 待ちとして `rules/notifications/` を意図的に不在にし、手順を L4 の `rules/operations/main-agent-procedures.md` に仮置きしていたが、その保留を解いて骨格だけを先に立てた。肉付けは後から行う。

骨格は二本立てである。
- 受け取り方：チャネル（イベント駆動、`LI_PLUS_WEBHOOK_DELIVERY=channel`）を使える環境で使い、使えない環境ではポーリング（`poll` / `mcp_hook`、および GitHub Notifications）で代える。
- 受け取る対象：webhook の受け取り（`## Foreground webhook notification intake`）と GitHub Notifications の管理（`## GitHub Notifications`）。

GitHub Notifications は環境変数 `GH_CLASSIC_TOKEN`（classic PAT、scope = notifications）だけで `gh api notifications` を呼べ、MCP を要らない。そのため余計なものがない初期環境でも使えるポーリング側の受け皿とする。受け取り先（MCP・ローカル store・GitHub Notifications）に優先順位は付けず、その環境で使えるものを使う。トークンは変数参照で渡し、値をコマンド文字列に書かない。`GH_CLASSIC_TOKEN` が無ければこの対象は黙ってスキップする。

consume した webhook イベントへの `mark_processed` 義務も、配信の形を問わない受け取り側の規定として `rules/operations/operations.md` から `rules/notifications/notifications.md` の `## Delivery shapes` へ移した。

暫定運用は、hooks による毎ターン re-arm と polling の組み合わせである。一方で意味論（`inspect` / `claim` / `ack` / `consume` / `mention` / `cleanup`）の定義自体は本文書で確定済みであり、transport が receptive 受信へ切り替わっても上位意味論は変わらない。詳細な判断経緯は [判断構造 layer-reorg-rationale](layer-reorg-rationale) を参照。

追記（#2372）：受け取り元の探し方、配信モードの詳細、所有の判定の各段、GitHub Notifications の API の表は `procedures/notification-intake.md` へ移した。`rules/notifications/notifications.md` には、毎ターン使う確認の芯と、禁止、手順ファイルを読む場面を残した。決め手にしてはいけない見た目（送信者が自分のアカウント、`main`、ワークフロー名）も常駐で名指した。一つのアカウントを複数のセッションが使い、`issues` イベントで起きた run の `workflow_run` は、自分の issue 編集が起こしたものでも、ブランチが `main` になる（push や pull_request で起きた run は、そのブランチを持つ）。実際に、自分の issue 編集が起こした CI 18 件を、`main`・送信者・ワークフロー名だけを見て「自分の物ではない」とした実測（#1997、2026-09-18）がある。

---

## transport の実装を L6 が抱えている間の見通し

出典: 旧 Notifications レイヤー仕様書「他レイヤーとの接続」

**L6 Adapter Layer:** 各ターン先頭で transport を `inspect` し、前景へ渡す summary を整える。関連性判断と destructive consume の正本は通知レイヤーに従う。L5 の realtime trigger が確定するまでの暫定期間、L6 Adapter は transport binding の実装責務（`on-user-prompt.sh` 経由の webhook polling 等）を抱え込む。これはアダプターの過渡的な膨らみであり、L5 側で realtime trigger が確定した段階で L6 から L5 へ移譲される。
