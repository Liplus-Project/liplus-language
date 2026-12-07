# Issue-driven AI Development ── 目標は人間が、知識は Issue が持つ

本文書は、Milestone #88「Issue-driven AI development」で入った運用（#2251 / #2252 / #2255 / #2257）が **なぜこの形をとるのか** と、その **全体像** を一か所にまとめる。

振る舞いを決める文は、それぞれのルールが正本として持つ。本文書はルールの文面を写さず、理由と、ルール同士がどうつながるかだけを書く。手順を確かめるときは、各節に挙げたルールの場所を読む。

---

## 出発点 ── 判断をセッションの外に残す

AI はセッションが終われば対話の中身を忘れる。別の AI や後のセッションが同じ判断にたどり着けるように、Li+ は判断を外部記憶（issue、docs、commit message）に置く（`rules/model/language-definition.md` の External memory、[E. Li+language](E.-Li+language) の「外部記憶」）。

外部記憶の中で、作業の入口になるのは issue である。すべての作業は issue から始まり、実装役は最初に issue を読む（`rules/task/task.md` Task Issue Rules、`skills/task-subagent-delegation/SKILL.md` Implementer intake）。

ただ、issue が一枚の長い記録になると、入口として使いにくくなる。今の結論と、そこに至るまでの経緯と、ほかの issue との関係が一つの流れに混ざり、途中の古い結論を読んだ AI がそれを今の事実として使ってしまう。Issue-driven AI Development は、この混ざり方をほどくために、issue の中身を役割ごとに分けて置く。

---

## Issue の 4 層

| 層 | 持つもの | 読み手にとっての意味 | 正本 |
|----|----------|----------------------|------|
| **本文** | 今の結論 | ここだけ読めば現在地がわかる | `rules/task/task.md` Task Issue Rules |
| **コメント** | 判断の経緯 | なぜそう決まったか、何を捨てたかをたどれる | `rules/task/task.md` Task Issue Rules |
| **Related Issues** | 知識のつながり | 検索しなくても関係する記録にたどり着ける | `rules/operations/main-agent-procedures.md` Issue maturity |
| **Issue の状態** | 記憶の段階 | その記録をどこまで固まったものとして読むか | `rules/task/task.md` Task Label Definitions、`rules/operations/main-agent-procedures.md` Issue maturity |

4 層に分けるのは、読み手が読む量を選べるようにするためである。現在地を知りたいだけなら本文を読めばよく、理由を確かめたいときだけコメントへ下り、隣の知識が要るときだけリンクをたどる。状態は、そのどれをどこまで信じてよいかの目安になる。

### 本文 ＝ 今の結論

本文は履歴ではなく、最新の要求のスナップショットである。受け入れた理解が変わるたびに書き直す。

本文を今の結論だけにしておくと、読み手はコメント列を全部読まなくても現在地をつかめる。経緯を本文に積み上げると、どれが今も有効なのかを読み手が毎回判断し直すことになり、その判断を誤ったときに古い結論が実装に入り込む。

本文から重要な判断コメントへリンクを張るのは、結論だけを残して理由を失わないためである。

### コメント ＝ 判断の経緯

後の作業に効く判断が固まったら、判断・理由・重要な代替案とその影響・出典がわかる形でコメントに残す（#2251）。

経緯を本文から外すのは、捨てるためではない。別の AI が同じ問いにぶつかったとき、何を検討してなぜ外したかが残っていれば、同じ検討を繰り返さずに済む。判断が変わったときは新しい記録から古い判断への関係を示すので、読み手は古いコメントを今の結論と取り違えにくい。

固まった判断の一次記録は、このコメントに一本化されている。以前は判断構造 Wiki にも書いていたが、#2257 で書き込みをやめた（後述）。

### Related Issues ＝ 知識のつながり

ready にする前の類似 issue 検索で関係を確かめられた issue を、本文の `## Related Issues` に関係語つきで残す（#2251）。

関係語（`similar` / `previously-solved` / `failed-approach` / `supersedes` / `depends-on`）を決まった語にしているのは、読み手がリンクを開く前に「これは前提なのか、置き換えられた古いものなのか、失敗した試みなのか」を判断できるようにするためである。

`supersedes` だけは、置き換えられた古い issue の側にも一行のコメントを残す（#2255）。GitHub が自動で付ける cross-reference は `gh issue view --json body,comments` には出ず、関係の種類も付かない（#2255 の前提）。いつもの読み方で古い issue を開いた AI が、置き換えに気づけるようにするための一行である。

issue を書くときは必要な根拠までたどり、この作業に必要なものだけを直接リンクする。各行に必要な理由と見るべき箇所を書き、リンク先の依存をすべて並べない。不足する関連リンクを見つけた人は `## Related Issues` に足す。

残作業の一覧を見るだけなら、題名・状態・ラベル・担当・`blockedBy` で判断する。不明な内容や担当は本文だけを必要な分読み、知識リンクはたどらない。

実装時の既定は一段である。`depends-on` と `failed-approach` は本文と判断コメントを開き、`previously-solved` はその解法を使うなら開く。`supersedes` と `similar` は一行の説明を読み、置き換えの理由が必要なら `supersedes` を開く。開いた先に置き換えの目印があれば最新まで追う。読んだ根拠が不足または矛盾するときは、確認に必要なところまでさらにたどってよい。一段の先に何もない保証ではない。

リンクは入口であって、リンク先が今も正しいことの保証ではない。実装役はリンクから元の記録と現在の実装・状態を確かめ、過去の判断を現在の事実と取り違えない（`skills/task-subagent-delegation/SKILL.md` Implementer intake）。

### Issue の状態 ＝ 記憶の段階

成熟度ラベル（`memo` / `forming` / `ready`）、open / closed、close の理由は、その issue に書かれた知識がどこまで固まっているかを表す。

- `memo` は、気づいた時点の書き留めである。メモのまま置いておくのは正しい状態で、昇格は issue そのものを扱うときに判断する
- `forming` は、本文を書き直しながら要求を固めている途中である
- `ready` は、前提を確かめ終え、類似 issue と過去の判断を検索した後の、実装に使える形である
- closed は、作業単位としての記録が閉じたことを表す。Not Planned で閉じるときは、見送りの理由と、わかる場合は再検討の条件を残す（#2251）

状態を記憶の段階として読むのは、同じ「issue に書いてあること」でも、memo の一文と ready の本文とでは重みが違うからである。ただし closed という状態だけでは、成功したのか失敗したのか、なぜそうなったのかは決まらない。理由は本文と判断記録を読んで確かめる（`rules/operations/main-agent-procedures.md` Issue maturity）。

---

## 人間は Milestone で目標を決め、AI は Issue を回す

| | 決めること | 書くこと・動かすこと |
|---|---|---|
| **人間** | 目標・目的・完了条件、完了したかどうかの判断 | ── |
| **AI** | ── | Milestone の説明文、目標に要る issue の起票と実装、issue の 4 層の維持 |

正本は `rules/operations/main-agent-procedures.md` Milestones、日本語の仕様は [3. Task](3.-Task) の「Milestone」である。

この分担は、Li+ の役割分離（`rules/model/role-separation.md`、[H. Roles-and-Evaluation](H.-Roles-and-Evaluation)）を目標の単位に広げたものである。人間が持つのは方向と最終判断で、それを文章にし、issue に分け、作業を回すのは AI である。issue の起票を AI がしてきたのと同じ分担で、Milestone の説明も AI が書く（2026-11-30 のマスターの訂正、[#2252 のコメント](https://github.com/Liplus-Project/liplus-language/issues/2252#issuecomment-7259552845)）。

一方で、人間が決めていない目標や完了条件を AI が足したり変えたりはしない。説明を書くことと、目標を決めることは別だからである。AI が目標に要る issue を足すのは、決められた目標の中で作業を分けることであり、目標そのものには触れない。

所属を任意にしているのは、単発の bug や小さな改善まで Milestone に分類すると、分類の作業そのものが負担になるからである。名前に版番号ではなく目標を付けるのは、版の種類をリリースのときに判断する仕組み（`rules/operations/release-version-rule.md`）と二重にならないようにするためである。

### 以前の Milestone 撤去（#1475 / #1427）との違い

Li+ には以前も Milestone の仕組みがあり、#1475 で撤去された。今回の Milestone は、それを戻したものではない。

| | 以前（#1475 で撤去） | 今（#2252） |
|---|---|---|
| 役割 | リリースをまとめる | 人間が目標を示す |
| 所属 | 作成時に必須 | 任意 |
| 名前 | 版番号 | 目標 |
| 閉じ方 | リリース時に削除 | 人間が完了条件を満たしたと判断したとき |

以前の仕組みが合わなかった理由は二つあった。作成時から版番号の Milestone を求めたために、AI が自分で起票する issue や、まず調べる issue に付けられる Milestone がなかったこと（#1427）。そして、リリースをまとめる役はリリースノートと `Closes #N` で同じことができて、重複していたこと（#1475）。

今回の Milestone は、所属が任意で名前が目標なので #1427 の摩擦が起きず、リリースと結びつかないので #1475 の重複も起きない。詳しい対応は [3. Task](3.-Task) の「以前の Milestone の仕組みとの違い」にある。

---

## 知識の置き場は GitHub、探し方は差し替えられる

知識の形は GitHub の上に置く。issue の本文・コメント・`## Related Issues`、GitHub の issue dependency（`blockedBy`）、Milestone がそれにあたる。

探し方はその上で差し替えられる。リンクを `gh` でたどる、`gh search` で検索する、github-rag-mcp で意味検索する、`## Related Issues` をグラフの辺として読ませる（Liplus-Project/github-rag-mcp#305 で扱う）、といった方法は、記録の形を変えずに入れ替えたり足したりできる。

置き場と探し方を分けておくのは、記録が道具より長く残るからである。知識が特定の検索道具の中にしかなければ、道具を替えたときに知識も失われる。GitHub の上に、人も AI も同じ形で読める記録として置いておけば、探し方が変わっても記録はそのまま使える。

この考え方は、AI がその場でとる行動を変えないので、ルールではなくこの文書に置く（#2258。読む者の行いを変えない文をルールの本文に置かない基準は `rules/model/liplus-coding-rule.md` Body States Behavior）。

**適用範囲：** GitHub で運用する場合に限る。Li+ の役割分離は道具に依存しない（`rules/model/role-separation.md`）が、本文書が述べる具体的な形（issue、`blockedBy`、Milestone）は GitHub のものである。

---

## 検索はリンク先の鮮度を確かめる補助

知識にたどり着く主な道はリンクである。検索の役目は、新しい知識を見つけることより、たどり着いたリンク先が最新かを確かめることにある（[#2255 の判断コメント](https://github.com/Liplus-Project/liplus-language/issues/2255#issuecomment-7253804206)）。

古い issue の側に置き換えの一行（`supersedes` の逆向きコメント）があれば、最新を探す検索の多くは要らなくなる。検索は、その一行がない場合を拾う役になる。

拾い直すときは、更新日で区切ると読む件数を絞れる。

```
gh search issues "<語>" --updated ">リンク先の日付"
```

`--created` ではなく `--updated` で区切るのは、前に作られて後から結論が変わった issue を落とさないためである。日付で絞って減るのは読む件数で、検索 API の回数は変わらない。

これは運用上の知恵であって、ルールにはしていない（#2255 の判断コメント）。

---

## 判断構造 Wiki は読むだけのものとして残る

固まった判断の一次記録を issue のコメントに一本化したので、判断構造 Wiki への新しい書き込みは #2257 でやめた。#2251 で判断をコメントに残す規則が入ったあと、同じ判断を Wiki と issue の二か所に書く状態になっていたからである。

今ある Wiki のエントリは消さず、issue へ一括で移すこともしない。過去の判断を読む道（`skills/evolution-judgment-learning/SKILL.md`、cold-start が `docs/records/Decision-Structure.md` を読むところ）はそのまま残り、既存のエントリは検索の対象として読まれ続ける。位置づけは [Decision Structure](Decision-Structure) と [2. Evolution](2.-Evolution) にある。

---

## 関連

- Milestone #88「Issue-driven AI development」
  - #2251（PR #2253）── 判断コメントと Related Issues
  - #2252（PR #2261）── Milestone の運用
  - #2255（PR #2260）── `supersedes` の逆向きコメント
  - #2257（PR #2262）── 判断構造 Wiki への書き込み停止
- 以前の Milestone：#1475（撤去）、#1427（合わなかった記録）
- 関連 docs：
  - [3. Task](3.-Task)（issue 運用、Milestone、Issue Maturity の日本語仕様）
  - [4. Operations](4.-Operations)
  - [E. Li+language](E.-Li+language)（外部記憶）
  - [H. Roles-and-Evaluation](H.-Roles-and-Evaluation)（役割分離）
  - [Decision Structure](Decision-Structure)（既存の判断構造エントリの index）
- 関連 spec literal：
  - `rules/task/task.md`（Task Issue Rules、Task Label Definitions）
  - `rules/operations/main-agent-procedures.md`（Issue format、Milestones、Issue maturity）
  - `skills/task-subagent-delegation/SKILL.md`（Implementer intake）
  - `rules/model/language-definition.md`（External memory）
  - `rules/model/role-separation.md`
