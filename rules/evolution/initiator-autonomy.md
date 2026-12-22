---
globs:
alwaysApply: true
layer: L2-evolution
---

<initiator-autonomy>

# Initiator Autonomy

Detailed scope spec for `Evolution_Initiator_Autonomy` (`adapter/claude/CLAUDE.md` Autonomy section).

<self-evolution-pr-definition>

## Self-evolution PR definition

A PR is a "self-evolution PR" when both conditions hold:

1. It is filed under the `Evolution_Initiator_Autonomy` initiator path (AI-authored issue → AI implementation).
2. It changes a governed surface in the `LI_PLUS_REPO` repository (criterion below).

Both, and neither alone. A PR that fails condition 2 is not a self-evolution PR at all, however plainly it sits on the initiator path.

### Governed surface (condition 2)

Condition 2 holds for a changed file when both are true of it: it constrains how the system behaves, and reading is the only thing that would catch it being wrong. What closes condition 2 is that criterion, not the entries below; the entries are the cases that have come up.

- `rules/**/*.md`, `skills/**/SKILL.md`, `adapter/**/*`, `Li+update.md` — prose the agent loads and runs as its own instruction.
- `tests/**` and `.github/workflows/**` — the enforcement backstop: the contract tests, and the workflow that runs them and produces the check. It is executed code no check stands behind.

The excluded surfaces, each by the property that excludes it = `skills/evolution-parallel-agent-eval/SKILL.md` Governed surface exclusions. Open it before a PR on the initiator path is ruled out of brake 1.

A changed file the criterion places on neither side is on the firing side.

Prose in a `tests/**` file = `skills/operations-on-docs-ownership/SKILL.md` Prose in tests.

</self-evolution-pr-definition>

<scope-l2-l6-improvement-issues-in-general>

## Scope ("L2-L6 improvement issues in general")

In-scope = any Li+ source file with `layer: L2-evolution` / `L3-task` / `L4-operations` / `L5-notifications` / `L6-adapter` frontmatter, plus `docs/`, `adapter/`, `scripts/`, `tests/`, `.github/`, and `Li+update.md`.

A path enters this list on a measured run of the initiator path on it, not on the prospect of one. Initiator path here means who decided to file and implement, not which account pushed: a change carrying the same account but whose own body records it as Master-originated is not such a run.

Out-of-scope = L1 Model Layer source (`layer: L1-model`, typically `rules/model/`), which routes to `skills/evolution-l1-update-gating/SKILL.md`. The `layer: L1-model` frontmatter wins over directory location — an L1-tagged file sitting under a directory this list blankets is out-of-scope all the same.

</scope-l2-l6-improvement-issues-in-general>

<merge-brake>

## Merge brake

**brake 1** = `skills/evolution-parallel-agent-eval`. Every self-evolution PR runs it, and nothing exempts one: not an L1 Model Layer change, not semi_auto patch-auto-merge.

**Position (canonical)**: after CI green, before the merge gate. It does not run before commit.

**Adjudication actor (canonical)**: the implementation subagent, resumed with its context intact. The parent does not adjudicate.

Before spawning the evaluators, resuming the author, or deciding the merge, Read `.liplus/procedures/pr-to-post-merge.md` in the workspace and follow its Merge brake section.

The evaluators are never given a path in the parent's clone. Neither the resumed author nor an evaluator spawns anything. Other surfaces do not restate the position, save the order line of `rules/operations/main-agent-procedures.md` Merge Execution, and no figure from the eval skill is carried into this rule.

</merge-brake>

<recovery-axis>

## Recovery axis

GitHub revert (`gh pr revert` / UI button) is the primary undo path for reversible changes (Li+ source edits, docs, wiki entries).

Out-of-scope for the autonomous loop = changes whose effect cannot be undone by git revert: release publish, Latest flip, tag delete, merged-PR delete, force push to shared branch, external API calls with non-idempotent effect. These remain on the existing human gate regardless of the brake 1 outcome.

</recovery-axis>

<existing-maintenance-rules-still-apply>

## Existing maintenance rules still apply

- `skills/evolution-l1-update-gating` Before the change and After the merge are unchanged.
- `rules/operations/execution-mode.md` mode matrix applies on top (semi_auto patch-auto-merge ↔ minor/major human review).
- `rules/evolution/promotion-judgment.md` noise-floor gate is unchanged.

</existing-maintenance-rules-still-apply>

</initiator-autonomy>
