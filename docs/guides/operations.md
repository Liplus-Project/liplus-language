# Operations の手引き

GitHub の操作で迷いやすい場面の手順と例。規則ではない。規則の正本は `rules/operations/*.md` と `skills/operations-*/SKILL.md` にあり、要求は [Operations 要求](requirements-operations) にある。#2322 で旧 Operations レイヤー仕様書を削除したときに、そこにしか無かった分を移した。

---

## PR タイトルの例

PR タイトルは ASCII の英語 1 行で、影響範囲を含める（`rules/operations/operations.md` Operations Rules）。何を直したかではなく、振る舞いがどう変わるかが読めるように書く。

```
# bad:  fix(config): negative duration handling
# good: fix(config): treat negative durations as below-minimum rather than error
```

---

## HTTPS push で認証画面が開くとき

HTTPS の push で Git の認証画面が開く環境では、`gh` が対象ホストに認証済みなら、既存の設定を変えずにその push に限って `gh` の credential helper を指定できる。認証方式は環境に合わせて選ぶ。push の手順そのものは `skills/operations-on-commit/SKILL.md` にある。

```bash
git -c credential.helper= -c credential.helper='!gh auth git-credential' push origin {session-branch}:{target-branch}
```

---

## git tag を誤って削除したとき

tag の削除は人間の判断ゲートの操作である（`rules/operations/execution-mode.md` human judgment gate）。誤って消したときは、ローカルに残っている SHA から tag を戻し、release を作り直す。Latest にするかどうかは別の判断ゲートなので、作り直しでは `--latest=false` を明示する。

```
git for-each-ref refs/tags/...                       # ローカル保持 SHA 確認
git push origin refs/tags/{tag}                      # tag 復元
gh release create {tag} --generate-notes --latest=false  # release 復元
```
