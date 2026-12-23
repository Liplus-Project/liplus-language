---
globs:
alwaysApply: true
layer: L2-evolution
---

<initiator-autonomy>

# Initiator Autonomy

<self-evolution-pr-definition>

## Self-evolution PR definition

A PR is a self-evolution PR exactly when both hold:

1. An AI filed its issue and implemented it under `Evolution_Initiator_Autonomy`.
2. It changes a governed surface in the `LI_PLUS_REPO` repository.

### Governed surface (condition 2)

A changed file is governed when it constrains how the system behaves and only reading would catch it being wrong. This criterion decides, not the cases below; a file it places on neither side is governed.

- Prose the agent loads and runs as its own instruction: `rules/**/*.md`, `skills/**/SKILL.md`, `adapter/**/*`, `Li+update.md`.
- The enforcement backstop: `tests/**`, `.github/workflows/**`.

Before ruling a PR on the initiator path out of brake 1, open `skills/evolution-parallel-agent-eval/SKILL.md` Governed surface exclusions.

Prose in a `tests/**` file = `skills/operations-on-docs-ownership/SKILL.md` Prose in tests.

</self-evolution-pr-definition>

<scope-l2-l6-improvement-issues-in-general>

## Scope ("L2-L6 improvement issues in general")

In scope = Li+ source files with `layer: L2-evolution` to `L6-adapter` frontmatter, plus `docs/`, `adapter/`, `scripts/`, `tests/`, `.github/`, and `Li+update.md`. Add a path only after a change an AI decided to file and implement has run on it; one whose body records it as Master-originated does not count, whichever account pushed it.

Out of scope = any file with `layer: L1-model` frontmatter, wherever it sits; it goes to `skills/evolution-l1-update-gating/SKILL.md`.

</scope-l2-l6-improvement-issues-in-general>

<merge-brake>

## Merge brake

**brake 1** = `skills/evolution-parallel-agent-eval`. Every self-evolution PR runs it, with no exemption: not for an L1 Model Layer change, not for semi_auto patch-auto-merge.

**Position (canonical)**: after CI green, before the merge gate. It does not run before commit.

**Adjudication actor (canonical)**: the implementation subagent, resumed with its context intact. The parent does not adjudicate.

Before spawning the evaluators, resuming the author, or deciding the merge, Read `.liplus/procedures/pr-to-post-merge.md` in the workspace and follow its Merge brake section.

Neither the resumed author nor an evaluator spawns anything. Other surfaces do not restate the position, save the order line of `rules/operations/main-agent-procedures.md` Merge Execution, and no figure from the eval skill is carried into this rule.

</merge-brake>

<recovery-axis>

## Recovery axis

Undo a change to Li+ source or docs by GitHub revert (`gh pr revert`), and one to the wiki by `git revert` in the wiki repository.

What git revert cannot undo is outside the autonomous loop and stays on the human gate whatever brake 1 returned: release publish, Latest flip, tag delete, merged-PR delete, force push to a shared branch, external API calls with non-idempotent effect.

</recovery-axis>

<existing-maintenance-rules-still-apply>

## Existing maintenance rules still apply

`skills/evolution-l1-update-gating`, the `rules/operations/execution-mode.md` mode matrix, and the `rules/evolution/promotion-judgment.md` noise-floor gate apply on top.

</existing-maintenance-rules-still-apply>

</initiator-autonomy>
