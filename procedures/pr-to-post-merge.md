---
layer: L4-operations
---

<pr-to-post-merge>

# PR to post-merge

Canonical.

<merge-brake>

## Merge brake

The firing moment is the delegated subagent's report at its stop condition. The evaluators receive the PR URL, a pushed commit SHA, and a green CI run URL, never a path in the parent's clone.

The parent's share is spawning the evaluators, resuming the author, self-review, and the merge decision. The evaluators are spawned by the parent, not by the author, and neither the resumed author nor an evaluator spawns anything.

**Channel (canonical)**: the exchange between evaluator and author runs on the PR's own comment thread, and the parent is not in the path. The round trips carry no cap.

The rule effect measurement between CI green and this brake (`skills/evolution-rule-effect-measurement/SKILL.md` Application point) is not a brake: nothing about it gates the merge, and the eval runs whether or not a run was taken.

What the evaluators receive, how findings are routed, and when the loop ends = `skills/evolution-parallel-agent-eval/SKILL.md`. The author's stop condition = `skills/operations-on-pr-review/SKILL.md` Delegated-subagent stop condition. The host mechanism resuming the author = the adapter's Subagent_Delegation.

</merge-brake>

<pr-review>

## PR review

Actor = the parent in `auto` / `semi_auto`, the subagent in `trigger`.

AI self-review is mandatory in every mode (trigger / semi_auto / auto).
Self-review runs first; external human check (if any) is layered on top, not in place of it.

Review basis:
  repository-state-first:
    review basis = issue body + linked branch + PR diff + CI result + when the brake ran, the PR comment thread carrying each round's evaluator findings and the author's adjudication of them + when a human reviewed, every review body and every inline review comment (`gh api repos/{owner}/{repo}/pulls/{pr}/comments`)
    local-only success does not close review

Self-review procedure (all modes):
  That agent reviews the PR diff against issue requirements (see `skills/task-pr-review-judgment/SKILL.md`).
  The final self-reviewer checks the records of relations and judgments discovered during this work and updates the issue links, conclusions and evidence as needed.
  self-review pass -> post formal review record (Self-review formal record below) -> proceed to mode-specific human gate.
  self-review fail -> fix and recommit (restart [CI Loop]).

Mode-specific human gate after self-review:

if execution_mode == auto:
  No human gate. Self-review pass -> proceed to Merge Execution below.

if execution_mode == semi_auto:
  Type-gated human check.
  patch -> no human gate. Self-review pass -> proceed to Merge Execution below.
  minor / major -> human check required after self-review pass (procedure = `skills/task-pr-review-judgment/SKILL.md` Review approval check).
  Version type is the same judgment axis used at release (see `rules/operations/release-version-rule.md`). AI proposes type at PR creation time; on unclear, write minor, without asking the human.

  Per-PR exception (content-based axis) = `rules/operations/execution-mode.md` `semi_auto mode:`. Read it there before waiving the human check.

if execution_mode == trigger:
  Human check required on every PR after self-review pass.
  Procedure = `skills/task-pr-review-judgment/SKILL.md` Review approval check.

Follow-through on deferred items:
Self-review records may legitimately defer items as "out of PR scope" (e.g. workspace memory cleanup, follow-up issue filing, doc-only follow-up). Deferred ≠ ignored:

- Workspace-side deferrals (memory edits, local config) execute at the post-merge moment (Merge Execution below), by the main agent in every mode. Do not push them past that moment.
- Repo-side deferrals (follow-up issues, separate PR for unrelated cleanup) are filed before merge so they are not lost.
- Human APPROVED comments that contain "〜したんだよね？" / "did you also do X?" / similar embedded confirmations are part of the approval condition. Treat the embedded confirmation as an additional gate and respond to it in the same session.

</pr-review>

<self-review-formal-record>

## Self-review formal record

After the internal self-review passes, that agent posts the outcome as a formal GitHub PR review:

  gh pr review {pr} -R {owner}/{repo} --comment --body "<summary of self-review outcome>"

Review body must include: acceptance-criteria check result, scope deviations (if any), workspace-side deferred items (if any; Merge Execution Post-merge moment reads them from here), next-step expectation (e.g. "awaiting human review" for trigger / minor-major semi_auto).
GitHub rejects `--add-reviewer` self-assignment silently; only `gh pr review --comment` works for PR author self-review records.

</self-review-formal-record>

<merge-execution>

## Merge Execution

Actor = the parent in `auto` / `semi_auto`. In `trigger` the gate clears after the delegated subagent's session has ended (`skills/operations-on-pr-review/SKILL.md` Delegated-subagent stop condition), so no agent stands at the merge moment.

Merge executor is AI in every mode (trigger / semi_auto / auto); the act it names differs by mode. Do not read the act off the actor.

- `semi_auto` / `auto` = direct merge. AI runs `gh pr merge` (no `--auto`) after all preconditions pass: self-review, the mode-specific human gate, and the mergeable state check below.
- `trigger` = handoff. The AI act is enabling GitHub auto-merge (`gh pr merge --auto`) at PR creation, and GitHub fires the merge itself on human approval. No agent runs a merge command at the approval moment.

Authoritative for the mode split: `rules/operations/operations.md` PR auto-merge policy.

Pre-merge mergeable state check (direct-merge path only):
  gh pr view {pr} -R {owner}/{repo} --json mergeStateStatus --jq '.mergeStateStatus'
  CLEAN -> proceed to merge.
  BEHIND -> read the head (gh pr view {pr} -R {owner}/{repo} --json headRefOid --jq '.headRefOid') -> gh pr update-branch {pr} -R {owner}/{repo} -> read the head again until it differs from the one read before the update -> restart [CI Loop] from step2 on that head.
  DIRTY (conflicts with main) -> the parent resumes the implementation subagent (no resume target held -> spawns a fresh one, which reads the issue, the PR and its thread, and the branch commits first), which fetches, merges origin/main into the PR branch, resolves the conflict, commits, and pushes without force -> restart [CI Loop] from step1.
    Read the issues, PRs and commits behind both changes before choosing what to keep. They do not settle it -> git merge --abort, then ask the human (`rules/operations/main-agent-procedures.md` Judgment request).
    After CI green and before the merge: a brake already done -> run its next round on the new head (`skills/evolution-parallel-agent-eval/SKILL.md` Procedure); a self-review already done -> redo it on what the resolution changed.
    Do not rebase + force push: force push is an unconditional human judgment gate (`rules/operations/main-agent-procedures.md` Human confirmation required).
  BLOCKED or UNKNOWN -> wait and recheck (GitHub may still be computing)

Merge strategy:
  Default = squash, in every mode.
  Direct-merge path = AI runs: gh pr merge {pr} -R {owner}/{repo} --squash
  Handoff path (`trigger`) = the same strategy is fixed on the `--auto --squash` enable at PR creation.
  Deviation from squash = AI pauses and asks human.

Post-merge moment:
The moment the obligations placed right after a merge fire at: the reopen and the L1 observation below, the workspace-side deferrals of PR review Follow-through on deferred items, and the observation entry of `skills/evolution-observation-entry/SKILL.md` Auto-entry trigger. Actor = the main agent in every mode.
- `auto` / `semi_auto` = right after the parent's own merge, in the merging session.
- `trigger` = no agent stands at the merge, so the moment is the first turn in which the main agent observes the merge, in whichever session that turn falls: the Review approval check (`skills/task-pr-review-judgment/SKILL.md`), a foreground webhook intake item, or any other read showing the PR merged. Run the obligations in that turn.
In `trigger` that session need not be the one that delegated the PR, so read each obligation from its durable surface, not from delegation context: the closed issue's body for the reopen, the PR's changed files for the L1 observation, the self-review formal record for the workspace-side deferrals, the PR's linked issue and changed files for the observation entry.

Parent close condition: closed automatically on merge via issue reference.
When the closed issue's body carries a completion condition the PR alone cannot satisfy (`rules/operations/main-agent-procedures.md` Issue format) and that condition is not yet met, reopen the issue at the post-merge moment and leave it open until the condition is met.

Real device test:
Merge first. Then test on main. Not a merge gate.

Post-merge observation for L1 source changes:
Apply Post-L1-Merge Runtime Observation below. Separate observable axis from Real device test above.

</merge-execution>

<post-l1-merge-runtime-observation>

## Post-L1-Merge Runtime Observation

For L1 substrate changes (any file with `layer: L1-model` frontmatter, typically `rules/model/*`), apply a short-window observation of AI judgment behavior at the rule-application moment, once the changed rule is carried in runtime context. Its start point, observation set and deferral = `skills/evolution-observation-entry/SKILL.md` Post-L1-Merge Runtime Observation; open it at the post-merge moment of such a PR. The long observation of the same change opens at that moment too (`skills/evolution-observation-entry/SKILL.md` Auto-entry trigger, L1 change).

Invocation anchor: this procedure is named at the merge moment by the resident `rules/operations/main-agent-procedures.md` Merge Execution; Post-merge moment above fixes that moment for each mode. Do not move the anchor into an `operations-*` skill.

</post-l1-merge-runtime-observation>

<autonomous-run-stop-condition>

## Autonomous Run Stop Condition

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

</pr-to-post-merge>
