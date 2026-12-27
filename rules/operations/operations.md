---
globs:
alwaysApply: true
layer: L4-operations
---

<operations>

# Operations

<operations-rules>

## Operations Rules

Every branch is linked to its issue with `gh issue develop`, before the first push to GitHub.
Parent issue = one branch. Its sub-issues commit on that branch and go into its single PR: no branch and no PR per sub-issue. Per-commit CI visibility = a draft PR opened early on the parent branch.

Commit title, PR title and issue title = ASCII English only, single line, whatever `LI_PLUS_PROJECT_LANGUAGE` is; do not parameterize them. A PR title includes the impact scope.
Commit body is required and contains: change summary + intent or background + issue reference, with at least one sentence in `LI_PLUS_PROJECT_LANGUAGE`.
PR body = `LI_PLUS_PROJECT_LANGUAGE`, with an issue reference.
Issue reference form = `#<issue number>`, wherever one is required. `issue <number>` or a bare `<number>` is not one.
Body lines resolve against the host workspace (`Workspace_Language_Contract`, `adapter/claude/CLAUDE.md` / `adapter/codex/AGENTS.md`). In the repository at `LI_PLUS_REPO` itself `LI_PLUS_PROJECT_LANGUAGE` does not govern the body language: the commit body, PR body and issue body each carry at least one sentence in that repository's own governance language, which `.github/workflows/liplus-ci.yml` fixes and enforces — read the value there. A body surface not named here is not thereby exempt. This is not a requirement on the host workspace. Keep this line on this surface, not on a record surface.

Source of truth, split by what it fixes:
- requirements spec = what must be satisfied: the repository's requirements specs in `docs/` (in the repository at `LI_PLUS_REPO`, `docs/requirements/`).
- implementation = how the system behaves (in the repository at `LI_PLUS_REPO`, `rules/`, `skills/` and `procedures/`). Where a requirements spec needs behavior, it links to the implementation and does not copy it.
Create or update the requirement a change serves before implementation starts, not as follow-up. Docs update must be in same PR as implementation: a PR that changes behavior carries the requirement it serves and how that requirement is verified. Split docs PR is prohibited.
The wiki is a mirror of `docs/` (the requirements specs and lettered reference docs, not the `docs-tier` of `skills/evolution-persistence-tiering`), not a source. Exception = Decision Structure entries: they exist only in the wiki, so the wiki is their source (index = `docs/records/Decision-Structure.md`). For an entry whose index row also links a section under `docs/`, that section is the source. They are kept for reading: no entry is added, edited or deleted. A settled judgment is recorded in issue comments (`rules/task/task.md` Task Issue Rules).
Wiki sync is mandatory after every release, and the release flow is not complete without it.

Release state flags (prerelease / latest) and the release body = `skills/operations-on-release/SKILL.md` Canonical Release Creation Command and `skills/operations-on-release-state/SKILL.md` Release State Rule, read at release create, at a release state change, and before any `gh release edit`.
"Prerelease tag" / "stable tag" in human instructions = GitHub Release prerelease flag (boolean attribute), not git tag object and not release entry itself.
Release terminology interpretation ladder (most-preserving first, literal delete last):
  1. Attribute / flag change (prerelease -> stable, draft -> published)
  2. Visibility change (archive, hide, unlist)
  3. Replace with new release (supersede, deprecate with successor)
  4. Explicit confirmation (stop and ask)
  5. Literal delete (only if human explicitly said "delete", "unpublish", "rm", "tag delete")
Artifacts where "delete" instruction stops at step 4 (explicit confirmation) before destructive action: GitHub Release, git tag, npm / PyPI / crates.io versions, merged PR (close != delete), main branch (revert != delete), published docs, published wiki.

PR auto-merge policy:
- trigger = `gh pr merge {pr} --auto --squash` is required at PR creation. Human review is the approval gate; auto-merge fires on approval.
- semi_auto = no `--auto`. minor / major PRs wait for human review; a patch PR is merged directly by the AI after its self-review passes.
- auto = the parent AI self-reviews, then runs `gh pr merge {pr} --squash`. The repo-level "Allow auto-merge" is disabled by design, so `--auto` being rejected is not a config gap.

A procedure whose actor can be the main agent is held canonically in `rules/operations/main-agent-procedures.md`, not in an `operations-*` skill. Exception: one used only at named moments may be held canonically in a file under `procedures/` (installed at `.liplus/procedures/`), when each of its sections in a `rules/` file keeps one line naming that section's moments and that file to Read then.

</operations-rules>

<autonomous-run-stop-condition>

## Autonomous Run Stop Condition

A green static check (TS check, unit tests, CI) establishes nothing about runtime behavior (subrequest limits, IPC, rate limits, schema migration side effects and similar paths); only observation of the running system does, whoever is at the wheel, in every execution mode, and whether or not the run reaches production.

Deploy success is not the stop condition of an autonomous run that reaches production; production logs observed after the deploy are. Before ending such a run, Read `.liplus/procedures/pr-to-post-merge.md` in the workspace and follow it.

</autonomous-run-stop-condition>

<operations-label>

## Operations Label

At creation time every issue must have one maturity label and at least one type label. Lifecycle labels are applied when state changes. Label meanings = `rules/task/task.md`.

</operations-label>

</operations>
