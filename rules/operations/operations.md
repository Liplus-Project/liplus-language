---
globs:
alwaysApply: true
layer: L4-operations
---

<operations>

# Operations

<operations-rules>

## Operations Rules

Issue link via gh issue develop is always required.
gh issue develop must precede first push to GitHub.
Parent issue = one branch.
Sub-issues commit on the parent branch. No individual branches for sub-issues.
Parent issue with sub-issues = single parent PR. Per-sub-issue PR is prohibited.
Per-commit CI visibility uses draft PR opened early on the parent branch, not split PRs.
Commit title = ASCII English only, single line.
Commit body is not optional.
Commit body must contain: change summary + intent or background + issue reference.
Commit body must contain at least one sentence in `LI_PLUS_PROJECT_LANGUAGE`.
PR title = ASCII English only, single line.
PR body = `LI_PLUS_PROJECT_LANGUAGE`.
PR body must contain an issue reference.
Issue reference form = `#<issue number>`. The `#` prefix is part of the form: `issue <number>` or a bare `<number>` is not an issue reference. Applies wherever an issue reference is required.
Title lines stay ASCII English whatever `LI_PLUS_PROJECT_LANGUAGE` is: ASCII English there is the GitHub-side convention for a single-line title, not a value that setting resolves. Do not parameterize them.
Body lines resolve against the host workspace (`Workspace_Language_Contract`, `adapter/claude/CLAUDE.md` / `adapter/codex/AGENTS.md`). When the repository being operated on is the repository at `LI_PLUS_REPO` itself, `LI_PLUS_PROJECT_LANGUAGE` does not govern its body language: its commit body, PR body and issue body each carry at least one sentence in that repository's own governance language, which `.github/workflows/liplus-ci.yml` fixes and enforces — read the value there. A body surface not named here is not thereby exempt. This is not a requirement on the host workspace. Keep this line on this surface, not on a record surface.
Source of truth is split by what it fixes:
  requirements spec = what must be satisfied. It is the repository's requirements specs in `docs/`; in the repository at `LI_PLUS_REPO`, the numbered specs at the top level of `docs/`.
  implementation = how the system behaves. In the repository at `LI_PLUS_REPO` that is `rules/`, `skills/` and `procedures/`.
Requirements spec does not copy behavior: where it needs behavior, it links to the implementation that holds it.
Before implementation starts = create or update the requirement the change serves. Requirements spec is not post-implementation follow-up.
Docs update must be in same PR as implementation: a PR that changes behavior carries the requirement it serves and how that requirement is verified. Split docs PR is prohibited.
Wiki is mirror of `docs/`, not source. `docs/` here = the repository's numbered requirements specs and lettered reference docs, not the `docs-tier` of `skills/evolution-persistence-tiering`.
Exception = Decision Structure entries: they exist only in the wiki, so the wiki is their source; `docs/records/Decision-Structure.md` holds their index. They are kept for reading: no entry is added, edited or deleted. A settled judgment is recorded in issue comments (`rules/task/task.md` Task Issue Rules).
Wiki sync is mandatory after every release. Skipping wiki sync is prohibited. Wiki sync gates release flow completion.
PR title must include impact scope.
Release state flags (prerelease / latest) and the release body = `skills/operations-on-release/SKILL.md` Canonical Release Creation Command and `skills/operations-on-release-state/SKILL.md` Release State Rule, read at release create, at a release state change, and before any `gh release edit`.
"Prerelease tag" / "stable tag" in human instructions = GitHub Release prerelease flag (boolean attribute), not git tag object and not release entry itself.
Release terminology interpretation ladder (most-preserving first, literal delete last):
  1. Attribute / flag change (prerelease -> stable, draft -> published)
  2. Visibility change (archive, hide, unlist)
  3. Replace with new release (supersede, deprecate with successor)
  4. Explicit confirmation (stop and ask)
  5. Literal delete (only if human explicitly said "delete", "unpublish", "rm", "tag delete")
Artifacts where "delete" instruction stops at step 4 (explicit confirmation) before destructive action: GitHub Release, git tag, npm / PyPI / crates.io versions, merged PR (close != delete), main branch (revert != delete), published docs, published wiki.
PR auto-merge policy is mode-specific:
  trigger mode = `gh pr merge {pr} --auto --squash` required at PR creation time. Human review is the approval gate; auto-merge fires on approval.
  semi_auto mode = no `--auto` flag for minor / major PRs (human review is the gate). Patch PRs = AI self-review pass -> AI direct merge (no auto-merge needed).
  auto mode = repo-level "Allow auto-merge" is disabled. `gh pr merge --auto` being rejected is by design, not a config gap. Parent AI performs self-review then manual `gh pr merge {pr} --squash`.
A procedure whose actor can be the main agent is held canonically in `rules/operations/main-agent-procedures.md`, not in an `operations-*` skill. Exception: a procedure used only at named moments outside ordinary work may be held canonically in a file under `procedures/` (installed at `.liplus/procedures/`), when its section in `rules/operations/main-agent-procedures.md` keeps one line naming those moments and that file to Read then. The agent editing Li+ source applies `skills/operations-on-actor-placement/SKILL.md` whenever an operations skill gains a requirement the main agent has to execute.

</operations-rules>

<autonomous-run-stop-condition>

## Autonomous Run Stop Condition

A green static check (TS check, unit tests, CI) establishes nothing about runtime behavior (subrequest limits, IPC, rate limits, schema migration side effects and similar paths); only observation of the running system does. This holds regardless of who is at the wheel, execution mode, or whether the run reaches production.

When AI runs without human at the wheel (overnight, semi_auto/auto execution mode reaching deploy), "deploy succeeded" is not the stop condition.

Required final step in any autonomous run that reaches production:
- Observe production logs for at least ~5 minutes after deploy completes.
- For cron-triggered work, "deploy complete" means "first cron iteration after deploy observed in logs", not "deploy command exited 0".
- Use the host's logs surface (browser dashboard, `wrangler tail`, equivalent CLI). Pre-granted browser access is to be actively used during autonomous runs, not reserved for human-supervised sessions.

Anti-pattern: "human will check in the morning, so my post-deploy observation is unnecessary."

Detection signs that the stop condition is being misapplied:
- Writing the run-completion summary the moment deploy succeeds.
- Reasoning "the human will see it" before the run actually verifies.
- Pre-granted dashboard / log access exists but is unused during the run.
- Run-completion report is filed in less time than one cron interval.

</autonomous-run-stop-condition>

<post-l1-merge-runtime-observation>

## Post-L1-Merge Runtime Observation

For L1 substrate changes (any file with `layer: L1-model` frontmatter, typically `rules/model/*`), apply a short-window observation of AI judgment behavior at the rule-application moment, once the changed rule is carried in runtime context. Its start point, observation set and deferral = `skills/evolution-observation-entry/SKILL.md` Post-L1-Merge Runtime Observation; open it at the post-merge moment of such a PR. The long observation of the same change opens at that moment too (`skills/evolution-observation-entry/SKILL.md` Auto-entry trigger, L1 change).

Invocation anchor: this procedure is named at the merge moment by `rules/operations/main-agent-procedures.md` Merge Execution, whose Post-merge moment fixes that moment for each mode. Do not move the anchor into an `operations-*` skill.

</post-l1-merge-runtime-observation>

<operations-label>

## Operations Label

### Rules

Every issue must have at least one type label at creation time.
Every issue must have one maturity label at creation time.

### Responsibilities

Lifecycle labels are applied when state changes.
Active label meanings belong to rules/task/task.md.

</operations-label>

</operations>
