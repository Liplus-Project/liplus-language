---
name: task-subagent-delegation
description: Invoke when implementation work is about to start and must go to a subagent rather than the parent / operations work is about to be delegated to a subagent / a delegated subagent must be resumed to adjudicate brake findings after CI green / subagent capability is unavailable and the parent must fall back to direct execution. Provides the always-delegate rule and the parent/subagent responsibility split.
layer: L3-task
---

<subagent-delegation>

# Subagent Delegation

<rules>

## Rules

Implementation is always delegated to a subagent. The parent does not implement. Scope = all of Li+: self-evolution PRs in `LI_PLUS_REPO` and work in the user repositories `USER_REPO<N>` alike. No exception by diff size.
Boundary: the implementation delegated is the issue's change, and the delegation does not end when the PR opens. Revision on brake findings after CI green belongs to the same subagent, resumed (`rules/evolution/initiator-autonomy.md` Merge brake, Adjudication actor). Nothing the author writes — into the branch or onto the PR — is parent work at any size.

Parent agent delegates implementation and operations to subagent.
Parent retains: issue creation, issue management (non-state lifecycle labels / type / maturity / marker / close), the issue assignee, the `Todo` status, review judgment. The human's assignee of a judgment request is outside that retention: the agent making the request adds it and the agent reading the judgment removes it (`rules/operations/main-agent-procedures.md` Judgment request).

The assignee and the `Todo` status are set at the delegation moment, by the parent, in the same act as the spawn: `gh issue edit {issue_number} -R {owner}/{repo} --add-assignee "@me"` and `gh api -X PATCH repos/{owner}/{repo}/issues/{issue_number} -f status="Todo"`. Do not remove a prior assignee to install this one. The status `In progress` stays the subagent's, written when its work starts; the parent does not set it with the assignee (why = `skills/task-subagent-state-labels/SKILL.md` Actor axis).
if execution_mode == auto or execution_mode == semi_auto:
  Subagent executes, in two phases against one delegation:
    phase 1 - branch, implementation, commit, push, PR, CI loop.
    phase 2 (resumed by the parent when a brake round posts its findings) - read that
      round's evaluator comments on the PR, adjudicate each finding, post the accept or
      reject and its reason as a comment on the same thread; if anything was accepted,
      apply it, commit, push, CI loop. A resume opening a later round re-enters this
      same phase; what ends the rounds is `skills/evolution-parallel-agent-eval/SKILL.md`
      Procedure step 8 (Round boundary).
  Stop condition = `skills/operations-on-pr-review/SKILL.md` Delegated-subagent stop condition,
    reached at the end of each phase and of each brake round.
  Parent retains: spawning the brake evaluators, resuming the subagent between the phases
  and between rounds, self-review, merge decision. The parent does not adjudicate or
  consolidate the findings, does not read them while relaying, and does not judge the
  adjudication (`rules/evolution/initiator-autonomy.md` Merge brake, Channel).
  The `semi_auto` human PR check for minor / major (`rules/operations/execution-mode.md`)
  is a parent-side gate, not a subagent step.
  Subagent does not post the self-review record, in either phase
  (`rules/operations/main-agent-procedures.md` PR review, Self-review procedure). What it
  posts to the PR in phase 2 is the adjudication of the round's findings, and nothing
  carrying a verdict on the PR as a whole.
if execution_mode == trigger:
  Subagent executes: branch, implementation, commit, push, PR, CI loop, self-review.
  Subagent does not merge. The mode matrix's `AI` merge executor is, in this mode, enabling
  the GitHub auto-merge handoff at PR creation (`rules/operations/operations.md` PR
  auto-merge policy), which the `PR` item covers; GitHub merges on human approval.
  Stop condition = `skills/operations-on-pr-review/SKILL.md` Delegated-subagent stop condition.

The `branch` item above applies only when the delegation uses no worktree, in every mode. A worktree delegation arrives with the branch already created, and the subagent works in the path it was given.

Do not convey: step-by-step procedure, branch name, commit message, intent.

</rules>

<implementer-intake>

## Implementer intake

At the start of implementation, the implementer reads the issue first. Use its links as an entry point to check the original records and current implementation and state before deciding the implementation approach. Do not treat historical judgments as current facts.

Default to one link depth: open `depends-on` and `failed-approach` issues and read their bodies and judgment comments; open `previously-solved` if using its solution; read only the one-line explanations for `supersedes` and `similar`, opening `supersedes` when its replacement reason is needed. This is a stopping point, not a guarantee that nothing lies beyond it. If an opened issue marks itself replaced, follow the replacement chain to the latest. If the evidence read is insufficient or contradictory, follow further as needed to verify the evidence. Add a missing relevant link to the issue's `## Related Issues` when found.

</implementer-intake>

<responsibilities>

## Responsibilities

Convey to subagent:
issue URL.

If the host adapter auto-loads Li+ layers for subagents, no explicit file reads are needed.
Fallback: also convey rules/*.md and skills/*/SKILL.md paths from LI_PLUS_REPOSITORY.

Issue body update:
Subagent may update issue body when premise or constraints change during implementation.

Failure reporting:
On failure, subagent writes failure report as issue comment, in any format.

Branch linking: see `rules/operations/main-agent-procedures.md` Branch and label flow.

</responsibilities>

<autonomy>

## Autonomy

If subagent capability is unavailable:
Parent executes operations directly. All rules still apply.
This is a substrate-absence fallback, not an exception to the always-delegate rule above: it fires on a missing capability, never on a judgment that a change is small enough.

</autonomy>

<adjacent-firing-moments>

## Adjacent firing moments

Three adjacent moments have their own skills; do not restate them here.

- Composing the delegation prompt → `skills/task-subagent-prompt/SKILL.md`.
- Setting the Agent tool spawn parameters → `skills/task-subagent-spawn/SKILL.md`.
- Subagent-side work-state transitions at role boundaries → `skills/task-subagent-state-labels/SKILL.md`.

</adjacent-firing-moments>

</subagent-delegation>
