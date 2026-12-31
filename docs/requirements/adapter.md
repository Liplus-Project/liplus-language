# アダプター

## 目的

Li+ の規則と手順を、対応するホスト（Claude Code と Codex）の上で実際に効かせる。ホストごとに違う読み込み・起動・フックの仕組みに Li+ を結び付け、どのホスト・どの入口から始まったセッションでも、同じ規則が文脈にあり、同じ状態が示され、利用者が自分で書いた設定や内容を壊さずに更新できるようにする。

## 要求

- **R-1 Li+ の取り付け** — 対応ホストのホスト指示ファイルに Li+ の入口を置く。rules はすべて常に文脈にあり、skills は説明に書かれた場面で自動で読み込まれる。常駐させずに特定の場面でだけ読ませる手順は、skill にせず手順ファイルとして両ホストの同じワークスペース相対パスに置き、どの場面で読むかは常駐の規則が持つ。skills の説明は呼ぶ場面を落とさずに短く書き、提供する内容の説明は最小にして、ホストの skill 一覧の予算に収まる量に保つ。入口の本文には、読んだ者の行いを決める行だけを置き、常に読み込まれる面がすでに持つ内容を写さない。
- **R-2 文脈の継続** — 文脈の圧縮、再開、クリア、分岐のあとも rules は文脈に残る。ホストが自動で残さない場合は、そのすべての入口で入れ直す。入れ直すものが欠けていたら、一部だけを入れたり別の置き場所の内容で代えたりせず、更新が要ると示して止める。
- **R-3 キャラクターの置き場所** — キャラクター定義は、ホストが持つ仕組み（Claude Code の output style、Codex の利用者所有の output style または本体の設定）に置き、Li+ の入口ファイルには定義もその参照も置かない。配布の既定は 1 人とする。利用者が明示して無効にしたら、既定を入れ直さない。2 人分の定義を同時に渡さない。定義が読めない・壊れている・大きすぎるときは、不完全な本文を渡さずに止める。
- **R-4 言語の設定** — 配布先のワークスペースでは、人間との会話の言語と、issue・PR・commit などの成果物の言語を別々に決められる。設定値はセッション開始時に AI へ示される。未設定なら開始時に一度だけ人間に尋ねて設定へ書き戻し、セッションの途中では尋ね直さない。人間がその返答や成果物について明示した言語が設定より優先する。この取り決めは Li+ リポジトリ自身の運用言語を変えない。
- **R-5 起動時の状態** — セッション開始時に、Li+ の更新が要るかどうか（要るならその理由）、言語の設定値、読み取れない設定値、前提となるコマンドの欠落を AI が読める形で示す。更新が要る状態は、解消するまで各ターンで示し直す。再開のときに、前回と同じ状態が届かず古い状態が最新として残ることがない。
- **R-6 起動時の素材** — セッション開始時に、状態の合成に使う素材を集めて AI に渡す。フック自身は合成しない。新しいセッションでは前回から変わった素材だけを出し、何も変わらなければそのことを 1 行で示す。同じ作業ディレクトリを複数のセッションが共有していても、互いの差分を消費し合わない。日付や状態で期限が来る項目は、変化の有無によらず毎回出す。日付で期限が来る項目は、開いたまま日をまたぐセッションでも、日の区切り（既定は朝 7 時）を越えた最初のターンでもう一度出す。セッション開始時に出した回はその日の分として数え、日は席ごとに数える。素材を比べられない状態（初回、記録の破損、必要なコマンドの欠落）では、すべての素材を理由とともに出す。各項目を何として扱うかは Evolution の要求にあたる。
- **R-7 毎ターンの再提示** — 各ターンの始めに、判断の前の確かめのうちキャラクターの確かめと、通知の取り込みの扱い方を示し直す。通知の配信の形が選ぶのは、エージェントが自分で取りに行く指示を出すかどうかだけで、扱い方は常に示す。示すのは正本への短い呼び戻しであって、正本の写しではない。
- **R-8 作業の補助** — PR を作ったとき、本文が閉じる親 issue のサブ issue のうち本文に無いものを、閉じる参照として追記する。追記してもしなくても、どの終わり方だったかを 1 行の痕跡として残す。Claude Code では、書き込んだファイルの日本語やラテン文字の中に別の文字体系の文字が紛れ込んでいれば報告する。報告するだけで、ファイルもツールの結果も変えない。
- **R-9 実装と環境によらない挙動** — 同じフックの各実装（bash と PowerShell、Claude Code 版と Codex 版）は、同じ入力と設定値に対して同じ分岐と同じ出力になる。並べ方と大文字小文字の扱いは、ロケールや文化設定で変わらない。設定値とホストから渡る値は大文字小文字を区別して読み、決まった値でない設定値は黙って既定に倒さずに名指しする。プロジェクトのパスに空白があってもフックが動く。
- **R-10 問い合わせ先** — フックが GitHub に問い合わせる先は、設定にある Li+ リポジトリの URL から解決したリポジトリとし、フォークも指せる。解決できない値なら本家のリポジトリに倒れる。Li+ をクローンで置かない構成でも、クローンで置く構成と同じ状態と素材を示す。取得した Li+ のソースが欠けていれば、別のソースへ切り替えずに更新が要ると示して止める。
- **R-11 生成物と利用者の持ち物** — 更新で書き換えるのは Li+ が生成したもの（入口ファイルの Li+ の区画、フック、rules と skills と手順ファイルの写し、Li+ が持つ設定）だけで、区画の外の内容、利用者の設定、キャラクター定義は残す。生成物にはもとのタグを記し、タグが変われば作り直す。区画の境界があいまい、持ち主が分からない、利用者が書き換えている、のどれかにあたれば、変える前に止める。ただし、入れたものの記録がまだ無い rules・skills・手順ファイルの写しの最初の更新では、Li+ の印（frontmatter の `layer:`）を持つファイルは、書き換えられたのか前の版なのかを区別できないため、止めずに控えを取って、新しい版に替えるか、本家に無ければ消し、中身が違って替えたファイルと消したファイルを示す。新しいタグへの更新が rules・skills・手順ファイルの写しで止まったら、次のセッションでも更新が要ると示す。変える前に控えを取り、書いたあとで読み戻して確かめ、失敗したら元に戻す。同じ更新を繰り返しても重複しない。Codex のフックの信頼を利用者に頼むのは、Li+ のフックを初めて登録したときと、その登録が変わったときだけとし、フックの本体だけが変わった更新では頼まない。
- **R-12 サブエージェントの結び付け** — サブエージェントの定義は役を持たない。役と手順は委任のプロンプトが運び、モデルは委任ごとに親が選ぶ。Claude Code では思考の深さごとの定義を選んで深さを決め、Codex では定義を置かずに深さと文脈の引き継ぎ方を委任ごとに必ず明示する。指摘の裁定では、実装したサブエージェントをその識別子で再開し、識別子が無ければ決められた形で組み立て直す。
- **R-13 作業場所** — worktree とセッション用のクローンを作る・動かす・消すのは、メインのエージェントだけである。ワークスペースに置いた Li+ の共有クローンではブランチを切り替えない。同じブランチで並べてコミットするときだけ worktree で分け、同じ親 issue のサブ issue を並べるときはコミットの順を揃える。作業場所をまたいで退避した変更を取り違えない。使い終えたセッション用クローンは必ず消す。
- **R-14 自律の範囲** — 自己改善の記録への書き込みと、自己進化の流れ（issue を立てて実装し、自分で見直してマージする）の開始は、人間の許可を待たずに AI が行う。人間が明示して止めたときは、名指しされた範囲だけを外す。リリースの作成、Latest の切り替え、force push、タグやマージ済み PR の削除、取り消せない外への作用は、人間の判断に残す。

## 適用範囲

- Li+ を入れた Claude Code と Codex のワークスペース。Codex のフックは bash と PowerShell の両方で動く。
- Li+ をクローンで置く構成と置かない構成の両方。セットアップ前のセッションでは、更新の要否と言語の値は示されず、前提コマンドが欠けているときの案内だけが出る。
- R-8 の文字の紛れ込みの報告は、ファイル書き込みのツールをフックに渡す Claude Code でだけ行う。ファイルを経由しない面（部屋の発話、PR コメント、サブプロセスの出力など）と、空白や句読点に挟まれて単独で現れる紛れ込み（引用された語と区別できない）は見ず、受け入れた残余とする。
- 起動時の各項目の意味と扱い、通知の扱い、委任で何を渡し何を残すか、レビューとマージの手順は、それぞれ Evolution・Notifications・Task・Operations の要求にあたる。

## 合格条件

- **R-1** — 新しいセッションで、rules がすべて文脈にあり、skills が説明の場面で読み込まれる。skills の説明を短くした前後で、同じ場面では同じ skill が呼ばれる。手順ファイルは Claude Code でも Codex でも同じパスにあり、規則が指す場面で開かれて、その手順どおりに動く。入口ファイルの Li+ の区画に、常に読み込まれる面の写しが無い。
- **R-2** — 圧縮・再開・クリア・分岐のあとの各入口で、rules が文脈にある。入れ直すものが欠けている環境では、一部だけが入ることがなく、更新が要ると示される。
  - R-1・R-2 共通で、初回の判断前に規則の全文がモデル入力に届く。Codex の新規起動と再開では、フックの出力とモデル入力を照合し、中央の規則も省略されず、該当する判断で適用できることを確認する。
- **R-3** — 入口ファイルにキャラクターの定義も参照も無い。新しく入れた環境の既定は 1 人で、無効にした環境や利用者が自分の定義を持つ環境は、更新のあともそのままである。定義の読み込みに失敗したセッションに、部分的な本文が届かない。
  - 失敗時: 読み込みに失敗したら、理由（秘密を含まない）を示して止め、旧来の置き場所へ戻らない。
- **R-4** — 設定済みのワークスペースでは、すべての入口で 2 つの言語の値がセッションに届く。未設定の値は未設定と示される。開始時に一度尋ねたあと、同じセッションで尋ね直さない。
- **R-5** — 更新が要るセッションでは、開始時に理由つきで示され、解消するまで各ターンで示される。解消すれば示されなくなる。決まった値でない設定値は値とともに名指しされる。再開を繰り返しても、最新の状態が届く。
- **R-6** — 何も変わらない 2 回目の開始では、変わらなかったことだけが示される。2 つのセッションがそれぞれ自分の差分を受け取る。期限の来た項目がある回には、変化が無くてもその項目が出て、「新しいものは無い」とは言わない。比べられない回はすべての素材を理由つきで出す。
  - 規則の写し: どの回にも、`rules/evolution/cold-start-synthesis.md` の frontmatter を除いて最初の H2 の手前まで（H2 が無ければ全体）が出る。差分の比較には載らない。
  - `startup` の出し方は 3 つ。
    - すべてを出す: 初回、比べられない回、すべての素材が変わった回。末尾に理由が付く。比べられない理由は、state file が無い・読めない、`sha256` が無い、`node` が無い、旧来の単一パーティションの形、この `LI_PLUS_AGENT_KEY` の記録が無い、のいずれかである。`sha256` と `node` が無いことは bash の 2 port だけの理由で、PowerShell port では state file とパーティションの理由だけが比べられない回を作る。
    - 変わった素材だけを出す: 同じパーティションの中で一部の素材だけが変わった回。変わった素材と規則の写しに、前回の基準が読まれた時刻（state の `last_emit_at`）を読み戻した 1 行が添う。時刻が無いか形が正しくなければ、その 1 行だけを省き、比べられない回にはしない。
    - 変わらなかったことだけを出す: すべての素材が変わらず、差分の外にある 4 つの面（下の表で section key を持たない面）のどれも出ていない回。`No new orientation material since last session` の 1 行と規則の写しだけが出る。
  - state は `LI_PLUS_AGENT_KEY`（既定 `default`）ごとに独立した `{sections, last_emit_at}` を持つ。未設定なら 1 つのパーティションとして動く。
  - `startup` 以外の matcher（`resume` / `clear` / `compact`、Claude Code では `fork` も）では差分を評価せず、規則の写しと、差分の外の面のうち出すものがある面を出し、state を書き換えない。
  - 日付で期限が来る 3 つの面（self-evolution observation・promotion tally expiry・memo expiry）は、ターンの始めにも出す。出すのは、その席（`LI_PLUS_AGENT_KEY`、既定 `default`）が今の日の始まりより後にまだ出していないときの 1 回だけである。日の始まりは `Li+config.md` の `LI_PLUS_DAY_BOUNDARY`（ローカル時刻の `HH:MM`、既定 `07:00`）で、その時刻より前の時刻は前の日に数える。どのターンも数える。
    - 記録: 3 つの面を出す処理が走るたびに、出すものが無くても、その席の 1 行 `<key><TAB><ローカル時刻 YYYY-MM-DDTHH:MM>` を `.claude/state/date-surfaces-last-run.txt`（Codex は `.codex/state/`）に書く。セッション開始時（すべての matcher）もターンの始めも書き、ほかの席の行は残す。上の差分の state とは別のファイルである。
    - 判定: その席の行の時刻が今より前の日に入るか、行が読めないか、その席の行が無ければ（ファイルが無い場合を含む）出す。行が無いのは、途中でこの hook を受け取ったセッションや記録が消えたセッションで、その日の実行の記録が無い状態である。ほかの席の行は読まない。
    - 出す処理は on-session-start の同じ関数で、on-user-prompt は on-session-start を引数 `date-surfaces` で呼ぶ。この呼び出しは 3 つの面を出して記録するだけで、ほかの状態も素材も出さない。
    - `LI_PLUS_DAY_BOUNDARY` が `00:00`〜`23:59` の `HH:MM` でなければ、キー名と値を名指しして既定に倒す。
  - どの項目が面に出るかの条件は次のとおり。`rules/evolution/cold-start-synthesis.md` の各 Surface 節と `rules/evolution/evolution.md` の Pattern Detection Surfacing At Cold-start が持つのは、項目が出たときに読む側が取る行動と、してはならないことだけで、条件はそこに写さない。
    - self-evolution observation: `memory/self-evolution-observation.md` のエントリのうち、`verdict_state` が `pending` で、`next_check` が今日以前のものは due、`expires` が今日より前のものは overdue として出す。両方に当たるエントリは overdue としてだけ 1 回出す。Claude Code の席では、ワークスペースのパスに英数字以外の文字（`_`・空白・日本語など）があっても、その席の記憶フォルダから読む。Claude Code が別の名前の記憶フォルダを割り当てるワークスペースの記憶は、このワークスペースを囲むフォルダのものを除いて読まない。`Foo_Bar` と `Foo-Bar` のように Claude Code が同じ記憶フォルダを割り当てるものは分けない。長いパスで Claude Code が名前を縮める場合は未確認で、この要件に含めない。
    - promotion tally expiry: 3 日の窓が閉じた cluster を出す。`expires` が今日以前なら due、今日より前なら overdue で、両方に当たる cluster は overdue としてだけ 1 回出す。cluster は verdict の欄を持たず、この面も読まない。ファイルに残っていること自体が未処理の状態で、しきい値の判定が cluster を消すまで毎回出す。
    - clone branch fetch: ワークスペースの Li+ のクローンで、`remote.origin.fetch` に source 側が `refs/heads/` の下にある refspec が 1 本も無いときに出す。
      - 述語は refspec の source 側であって、ワイルドカードの文字列との一致ではない。`--single-branch` で作ったクローン（`+refs/heads/<branch>:refs/remotes/origin/<branch>`）はそのブランチを動かせるので当たらない。
      - source 側は `[+]<src>:<dst>` の `<src>` で、`refs/heads/` はそこでだけ読む。`<dst>` 側にだけ現れるもの（`+refs/tags/v1:refs/heads/mirror`）は述語を満たさない。除外の `^<pattern>` は、どの名前空間でも満たさない。
      - 日付ではなく状態で決まる。条件が成り立つあいだは毎回出し、成り立たなくなれば出さない。`verdict_state` も `expires` も片づけの手順も持たない。この不在は設計であり、補わない。
    - dependency ordering: Li+ リポジトリの open な issue のうち、open な issue を待つものを、その open な blocker とともに出す。closed の blocker は数えず、blocker がすべて closed の issue は出さない。関係は起票者が書いたとおりに読み（書き方は `rules/operations/main-agent-procedures.md` の Issue format）、親子の構造から導かず、欠けた関係を補わない。
    - memo expiry: メモの置き場（`rules/operations/main-agent-procedures.md` の Memo store）のうち、あるものはどちらも同じ回に読む。見直しが出口か延長を取るまで毎回出す。
      - memo issue: Li+ リポジトリの open な `memo` の issue のうち、本文の `review_by` 行の日付が今日以前のものと、読める `review_by` 行の無いもの。
      - NTL のチケット: active なチケットのうち、`review_by` 欄の日付が今日以前のもの。`review_by` の無いチケットは出さない（NTL はメモ以外も持つため）。
    - promotion candidates: memory から Li+ ソースへの昇格の候補を、起動時の素材の 1 つとして、合成の指示より前に出す。拾う対象は、自己評価ログで繰り返された miss、最近足されたか書き換えられた memory のエントリ、memory のエントリの題と Li+ ソースに共通する語の 3 つである。しきい値と検出の細かな論理はアダプターが決める。
  - 面ごとの出す形は次の表のとおり。見出しの文言・並び・区切りはアダプターが選ぶ。

| 面 | 出す形 | section key と差分 | 黙って出さない条件 |
|---|---|---|---|
| self-evolution observation | 1 件 1 行に `DUE (next_check <date>)` か `OVERDUE (expires <date>, human judgment needed)` の印を付ける | 持たない。差分の外 | ファイルが無い、該当するエントリが無い |
| promotion tally expiry | 先頭に読んだ tally のパスを出し、1 cluster 1 行に `DUE (expires <date>)` か `OVERDUE (expires <date>, threshold judgment not taken)` の印と occurrence の件数を付ける。tally は memory とは別に `$HOME/.liplus/tally/promotion_tally.md` から読み（同じホストでは 3 port とも同じ 1 ファイル）、memory の場所が決まらない回にも届く | 持たない。差分の外 | ファイルが無い、窓の閉じた cluster が無い |
| clone branch fetch | 設定済みの refspec と期待する形を並べる。`LI_PLUS_UPDATE_STATUS` には状態としても理由としても載せない | 持たない。差分の外 | clone が無い（api モード）、`git` が無い |
| memo expiry | memo issue は `is:issue is:open label:memo` の REST 検索 1 ページ（100 件）で読み、1 件 1 行に `(review_by <date>, DUE)` か `(no readable review_by line)` を付け、`blocked` とステータス `In progress` を併記する。日付として読む行は ASCII の `review_by: ` と暦日だけで、行末の空白とタブは許す。NTL のチケットは目録 CLI（PATH 上の `ntlib list-tickets`、無ければ `%LOCALAPPDATA%\Programs\Neuron Tickets Library\NTL.exe --list-tickets`）を `--due --as-of <今日> --sort review_by` で 1 回呼び、CLI の返す順に `(review_by <date>, DUE)` と owner（`[claimed by <owner>]`）を出す。どちらも残りがあればそう書く。2 つの置き場は互いに独立に飛ばす。すべての matcher で出す | 持たない。差分の外 | bash の 2 port で `node` が無い、または 2 つの置き場がどちらも、読めないか期限の来たものが無い |
| dependency ordering | 1 件 1 行に `#<n> <title> <- blocked by #<m>, <owner>/<repo>#<k>`。GraphQL（`Issue.blockedBy`）で読み、gh CLI の依存フラグを使わない。open issue 1 ページ（100 件）まで読み、残りがあればそう書く | `open_blocked_by_open_issues`。差分に載る | クエリが失敗した、open issue を待つ issue が無い |
| promotion candidates | 検出の対象ごとに、しきい値に達したものを並べる。件数の多い一覧は途中で切り、残りの件数を書く | `promotion_candidates`。差分に載る | 読む元が無い、どの対象もしきい値に達しない |

- **R-7** — 各ターンの始めに、キャラクターの確かめと通知の扱い方が示される。エージェントが自分で取りに行く配信の形でだけ、取りに行く指示が出る。
- **R-8** — サブ issue の参照の足りない PR では、足りない参照が追記され、追記したと痕跡に出る。追記に失敗したら、追記したとは出ない。追記しなかった実行も理由つきの痕跡を残す。紛れ込みのあるファイルを書けば報告が出て、ファイルは書き換わらない。
- **R-9** — 同じ入力に対して、すべての実装が同じ分岐と同じ出力を返す。トルコ語系のロケールや文化を意識する並べ方の下でも結果が割れない。仕様にない大文字小文字の値は、どの実装でも同じ既定側に倒れる。
  - 失敗時: 実装間で結果が割れれば CI が赤になる。
- **R-10** — フォークを指す設定では、タグも issue もフォークから読まれる。解決できない値では本家が使われる。クローンを置かない構成で、クローンを置く構成と同じ素材が出る。ソースの取得に失敗したとき、作業ツリーの内容で代えずに止まる。
- **R-11** — タグの更新を重ねても、区画の外の内容と利用者の設定がバイト単位で変わらず、区画は 1 つに保たれる。持ち主の分からないファイルや書き換えられたファイルがあると、何も変えずに止まる。写しの記録がまだ無い最初の更新では、`layer:` を持つファイルは止めずに替わるか、本家に無ければ消え、もとの中身が控えに残り、中身が違って替えたファイルと消したファイルが示される。新しいタグへの更新が rules・skills・手順ファイルの写しで止まったあとの新しいセッションで、更新が要ると示される。書き込みに失敗したら、元のバイトに戻っている。Codex のフックの本体だけが変わった更新の完了報告に、信頼の依頼が無い。
- **R-12** — Claude Code の定義が深さだけを決め、役もモデルも持たない。Codex には定義が無く、各委任が深さと文脈の引き継ぎ方を明示している。裁定が、実装したサブエージェントの文脈のまま行われる。
- **R-13** — サブエージェントが worktree やクローンを作っていない。共有クローンのブランチが動いていない。マージ済みまたは取りやめた作業のセッション用クローンが残っていない。
- **R-14** — 自己改善の記録への書き込みや自己進化の開始の前に、人間への許可の問いが出ていない。人間の判断に残した操作が、明示の了承なしに実行されていない。

## 確認方法

CI は `.github/workflows/liplus-ci.yml`（Liplus Governance CI）で、テストは `python3 -m unittest discover -s tests` で実行する。

- **R-1** — `tests/test_skill_description_limit.py` 「test_every_skill_declares_a_description」、`tests/test_skill_reference_resolution.py` 「test_every_referenced_skill_exists」「test_every_rules_path_reference_resolves」。skills の説明と参照先の存在を検査するもので、ホストが実際に読み込むかは観測しない。説明を短くした前後で同じ skill が呼ばれるかは `scripts/probe_skill_firing.py` で測り、一覧の予算は、Claude Code では文脈の大きさの 1% で設定でも変わり（https://code.claude.com/docs/en/skills 、2026-12-18 参照）、Codex の予算は確かめていないため、CI では見ない。規則が名指す手順ファイルの実在は `tests/test_skill_reference_resolution.py` 「test_every_procedures_path_reference_resolves」が、手順ファイルの frontmatter の `layer:` キーは `tests/test_skill_layer_frontmatter.py` 「test_every_procedure_frontmatter_carries_a_layer_key」が検査する。配布先の両ホストで同じパス（`.liplus/procedures/`）に置かれること、規則が指す場面で開かれること、開いたあとその手順どおりに動くことは、テストでは観測せず、配布後の両ホストの実機で確かめる。
- **R-2** — `tests/test_codex_installed_rules_hook.py` 「test_both_ports_all_matchers_read_installed_rules_and_omit_character」「test_missing_anchor_requests_installation_without_stale_fallback」「test_missing_recorded_non_anchor_rule_stops_injection_on_all_matchers」。Codex だけを検査し、Claude Code で圧縮のあとに rules が残るかは観測しない。
  - R-1・R-2 共通で、`tests/test_codex_output_style.py` 「test_json_toml_registration_parity」が両登録形式の規則用コマンドと省略設定を検査する。モデル入力への到達と規則の適用は実機で確認する。
- **R-3** — `tests/test_agent_sentinel_contract.py` 「test_no_agent_source_embeds_a_character_instance_literal」、`tests/test_codex_character_migration.py` 「test_fresh_default_is_lay_only」「test_explicit_native_character_and_opt_out_win」「test_updated_adapter_has_no_literal_or_configuration_pointer」、`tests/test_codex_output_style.py` 「test_legacy_default_disable_override_and_no_double_body」「test_default_missing_and_invalid_types_fail_without_inline_fallback」「test_resolve_is_one_line_body_free_and_hook_errors_are_secret_free」。
- **R-4** — `tests/test_on_session_start_language_contract.py` 「test_resolved_values_reach_the_session_context」「test_unresolved_values_still_emit_the_block」「test_every_session_entry_point_carries_the_values」。一度だけ尋ねて書き戻すことは未。
- **R-5** — `tests/test_update_status_rearm.py` 「test_needed_records_target_and_sentinel」「test_lagging_sentinel_is_reemitted」「test_sentinel_caught_up_is_silent」、`tests/test_on_session_start_resume_dedup.py` 「test_repeated_resume_output_is_not_byte_identical」、`tests/test_config_value_parity.py` 「test_unknown_value_is_named_on_every_port」。前提コマンドの欠落の案内は未。
- **R-6** — `tests/test_on_session_start_observation_surface.py` 「test_marker_appears_when_nothing_changed_and_nothing_is_due」「test_surfaced_observation_suppresses_the_marker」、`tests/test_on_session_start_agent_partition.py` 「test_two_agent_keys_each_get_their_own_first_full_emit」「test_second_key_still_observes_a_change_the_first_key_already_read」「test_legacy_single_partition_shape_migrates_without_losing_a_run」、`tests/test_on_session_start_resume_surfaces.py` 「test_every_non_startup_matcher_carries_the_three_surfaces」、`tests/test_on_session_start_observation_surface.py` 「test_h2_sections_are_cut_and_the_preamble_survives」「test_non_startup_matcher_reanchors_only_and_leaves_state_untouched」「test_adapters_agree_on_due_overdue_and_skipped_entries」「test_all_three_ports_read_the_live_memory_layout」「test_single_observation_stays_below_every_threshold」「test_surface_cap_truncates_the_list_and_still_reports_the_total」「test_empty_memory_directory_is_a_silent_skip」「test_claude_slug_encodes_every_non_alphanumeric_character」「test_claude_glob_fallback_rejects_a_sibling_named_by_our_prefix」「test_claude_glob_fallback_does_not_cross_into_another_workspace」、`tests/test_on_session_start_last_emit_at.py` 「test_diff_only_reads_back_the_planted_stamp」「test_unusable_stamp_drops_the_line_without_fail_safe」、`tests/test_on_session_start_tally_surface.py` 「test_overdue_due_and_open_windows_are_classified」「test_every_port_names_the_file_it_read」「test_tally_resolves_with_no_memory_directory_at_all」、`tests/test_on_session_start_native_memory_unwatched.py` 「test_unrecorded_index_surfaces_nothing」、`tests/test_on_session_start_memo_expiry_surface.py` 「test_due_and_undated_memos_surface」「test_cli_reads_due_tickets_as_of_today」「test_scan_cap_is_noted」、`tests/test_on_session_start_dependency_surface.py` 「test_open_blockers_only_surface」「test_scan_cap_is_noted」「test_section_is_in_diff_only_set」、`tests/test_clone_refspec_branch_check.py` 「test_tag_only_refspec_is_reported」「test_no_port_stacks_it_on_the_update_status_marker」、`tests/test_on_user_prompt_date_surfaces.py` 「test_recorded_day_decides_against_the_boundary」「test_first_turn_of_a_new_day_runs_and_records_once」「test_each_seat_keeps_its_own_day」「test_session_start_counts_as_the_days_run」「test_seat_without_a_line_runs_once」「test_unrecognized_boundary_is_named_and_defaults」「test_ports_agree_on_the_surfaced_items」。日の区切りをまたぐ実時間の経過そのものは観測せず、記録の時刻と区切りの値を置いて判定を検査する。
- **R-7** — `tests/test_on_user_prompt_webhook_rearm.py` 「test_handling_half_is_emitted_in_every_delivery_mode」「test_call_half_is_suppressed_where_something_replaces_it」「test_the_rearm_points_at_the_canonical_instead_of_copying_it」。キャラクターの確かめの再提示は未。
- **R-8** — `tests/test_post_tool_use_firing_trace.py` 「test_append_emits_appended_trace_and_patches_body」「test_failed_patch_is_not_reported_as_appended」「test_each_no_append_exit_names_its_reason」、`tests/test_post_tool_use_stray_script.py` 「test_observed_file_surface_shapes_are_reported」「test_file_is_not_rewritten」。
- **R-9** — `tests/test_config_value_parity.py` 「test_known_values_route_to_their_own_branch_on_every_port」「test_mixed_case_value_resolves_nothing_on_every_port」、`tests/test_hook_host_input_case_sensitivity.py` 「test_off_spec_casing_falls_to_startup_on_every_port」、`tests/test_on_session_start_observation_surface.py` 「test_ports_agree_on_order_when_the_ambient_locale_is_culture_aware」「test_ports_agree_on_case_folding_under_a_turkish_locale」、`tests/test_target_tag_sort_key_parity.py` 「test_all_surfaces_agree_on_one_key」。空白を含むパスでの動作は未。
- **R-10** — `tests/test_on_session_start_target_repo.py` 「test_fork_url_forms_resolve_to_the_fork」「test_unresolvable_values_fall_back_to_upstream」「test_clone_is_looked_up_under_the_repository_name」、`tests/test_on_session_start_api_mode.py` 「test_api_mode_without_clone_emits_the_full_startup_material」、`tests/test_codex_windows_source_loading.py` 「test_failed_git_empty_tar_and_failed_tar_stop_without_working_tree」「test_extraction_with_either_tar_first_on_path」。最後のテストは、GNU tar と Windows の tar（bsdtar）を順に PATH の先頭へ置き、どちらでもソースを展開できるかを見る。GNU tar が見つからなければその分を飛ばし、bsdtar が見つからなければ、Windows では失敗とし、ほかの環境では飛ばす。
- **R-11** — `tests/test_adapter_update_contract.py` 「test_sequential_tag_updates_remove_legacy_duplicates_and_preserve_user_suffix」「test_workspace_copies_are_installed_before_the_adapter_sentinel」、`tests/test_agent_sentinel_contract.py` 「test_tag_bump_replaces_the_region_and_preserves_everything_outside」、`tests/test_codex_rules_installation.py` 「test_unowned_and_modified_conflicts_stop_before_mutation」「test_failed_rule_save_restores_prior_bytes」、`tests/test_workspace_copies_installation.py`（Claude Code の rules、両ホストの skills と手順ファイルの写し）「test_an_edited_copy_stops_everything_until_approved」「test_first_run_without_a_record_backs_up_and_reports_what_differed」「test_a_failed_write_restores_every_byte」「test_both_hosts_share_the_procedure_record」、`tests/test_codex_character_migration.py` 「test_write_failure_restores_old_config_and_keeps_old_agents」、`tests/test_codex_output_style.py` 「test_install_preserves_other_handlers_updates_owned_helper_and_noop」。最後のテストは、出力スタイルのインストーラーが、登録を加えたときと変えたときは信頼が要ると返し、本体だけの更新では返さないことも見る。更新の完了報告が条件どおりに信頼を頼むかは、テストでは観測せず、Codex の席の更新で確かめる。写しの記録が無い席の最初の更新が終わって記録ができること、次の更新が書き換えられた写しで止まってその名前を示すことは、配布後の席で確かめる。写しの導入が入口ファイルの更新より先に書かれていることはテストで見る。止まったあとの新しいセッションで更新が要ると示されることは、配布後の席で確かめる。
- **R-12** — `tests/test_implementer_agent_contract.py` 「test_claude_agent_is_named_by_effort_not_role」「test_claude_definition_pins_no_model」「test_claude_definition_carries_no_role_fragment」、`tests/test_codex_subagent_context_contract.py` 「test_adapter_encodes_the_complete_contract」「test_no_codex_agent_definition_source_exists」。再開による裁定は未。
- **R-13** — 未。
- **R-14** — 未。

## 実現

- [adapter/claude/CLAUDE.md](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/claude/CLAUDE.md) / [adapter/codex/AGENTS.md](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/AGENTS.md) — 入口、起動時の手順、言語の取り決め、委任と作業場所、自律の宣言
- [adapter/claude/hooks-settings.md](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/claude/hooks-settings.md) — Claude Code のフックの登録と配信の形ごとの描き分け
- [adapter/codex/hooks-config.md](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/hooks-config.md) — Codex のフックの登録
- [adapter/claude/hooks/on-session-start.sh](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/claude/hooks/on-session-start.sh) / [adapter/codex/hooks/on-session-start.sh](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/hooks/on-session-start.sh) / [on-session-start.ps1](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/hooks/on-session-start.ps1) — 起動時の状態と素材、rules の入れ直し、問い合わせ先の解決
- [adapter/claude/hooks/on-user-prompt.sh](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/claude/hooks/on-user-prompt.sh) / [adapter/codex/hooks/on-user-prompt.sh](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/hooks/on-user-prompt.sh) / [on-user-prompt.ps1](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/hooks/on-user-prompt.ps1) — 毎ターンの再提示
- [adapter/claude/hooks/post-tool-use.sh](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/claude/hooks/post-tool-use.sh) / [adapter/codex/hooks/post-tool-use.sh](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/hooks/post-tool-use.sh) / [post-tool-use.ps1](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/hooks/post-tool-use.ps1) — PR 作成時の補完と文字の紛れ込みの報告
- [adapter/codex/character-config.md](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/character-config.md) / [adapter/codex/character-instructions.toml](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/codex/character-instructions.toml) — Codex のキャラクターの置き場所と既定
- [adapter/claude/agents/low.md](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/claude/agents/low.md) / [medium.md](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/claude/agents/medium.md) / [high.md](https://github.com/Liplus-Project/liplus-language/blob/main/adapter/claude/agents/high.md) — Claude Code のサブエージェントの定義
- [skills/task-subagent-spawn/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/task-subagent-spawn/SKILL.md) / [skills/task-subagent-prompt/SKILL.md](https://github.com/Liplus-Project/liplus-language/blob/main/skills/task-subagent-prompt/SKILL.md) — 委任先と深さの選び方、役の文面、再開と組み立て直し、退避の手順
- [scripts/install_workspace_copies.py](https://github.com/Liplus-Project/liplus-language/blob/main/scripts/install_workspace_copies.py) — Claude Code の rules、両ホストの skills と手順ファイルの写しの導入（記録、書き換えの検出、控え、復旧）
- [rules/evolution/cold-start-synthesis.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/evolution/cold-start-synthesis.md) — 起動時の素材を使う側
- [rules/evolution/initiator-autonomy.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/evolution/initiator-autonomy.md) / [rules/evolution/memory-entry-format.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/evolution/memory-entry-format.md) / [rules/evolution/autonomy-block-shape.md](https://github.com/Liplus-Project/liplus-language/blob/main/rules/evolution/autonomy-block-shape.md) — 自律の範囲と、明示の禁止の効く範囲
