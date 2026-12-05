---
name: task-subagent-delegation
description: Invoke when implementation work is about to start and must go to a subagent rather than the parent / operations work is about to be delegated to a subagent / a delegated subagent must be resumed to adjudicate brake findings after CI green / subagent capability is unavailable and the parent must fall back to direct execution. Provides the always-delegate rule and the parent/subagent responsibility split.
layer: L3-task
---

<subagent-delegation>

# Subagent Delegation

<rules>

## Rules

Implementation is always delegated to a subagent. The parent does not implement. Scope = all of Li+: self-evolution PRs in `LI_PLUS_REPO` and work in the user repositories `USER_REPO<N>` alike. No exception by diff size. A rule that branches demands a judgment at its application moment, and simplicity of the rule is the axis this one was decided on. Accepted cost: a one-line change still carries the cost of writing a delegation prompt.
Boundary: the implementation this rule delegates is the issue's change, and the delegation does not end when the PR opens. Revision on brake findings after CI green belongs to the same subagent, resumed (`rules/evolution/initiator-autonomy.md` Merge brake, Adjudication actor). There is no parent-side revision window to bound, so the rule needs no clause bounding one — the earlier carve-out ("the parent may apply what an adjudicated finding calls for") is removed rather than narrowed. Nothing the author writes — into the branch or onto the PR — is parent work at any size.

Parent agent delegates implementation and operations to subagent.
Parent retains: issue creation, issue management (non-state lifecycle labels / type / maturity / marker / close), the issue assignee, the `Todo` status, review judgment. The human's assignee of a judgment request is outside that retention: the agent making the request adds it and the agent reading the judgment removes it (`rules/operations/main-agent-procedures.md` Judgment request).

The assignee and the `Todo` status are set at the delegation moment, by the parent, in the same act as the spawn: `gh issue edit {issue_number} -R {owner}/{repo} --add-assignee "@me"` (parent and delegated subagent authenticate as the same GitHub actor, so `@me` names the account that will hold the issue) and `gh api -X PATCH repos/{owner}/{repo}/issues/{issue_number} -f status="Todo"`. Do not remove a prior assignee to install this one; `--add-assignee` is additive and that is the specification. Neither joins the work state — the status `In progress` stays the subagent's, written when its work starts, and is not pulled forward with the assignee: a running-claim set before the runner exists produces a false lock. Why the split is asymmetric, and how the Assignees field is read, are held at `skills/task-subagent-state-labels/SKILL.md` Actor axis.
if execution_mode == auto or execution_mode == semi_auto:
  Subagent executes, in two phases against one delegation:
    phase 1 - branch, implementation, commit, push, PR, CI loop.
    phase 2 (resumed by the parent when a brake round posts its findings) - read that
      round's evaluator comments on the PR, adjudicate each finding, post the accept or
      reject and its reason as a comment on the same thread; if anything was accepted,
      apply it, commit, push, CI loop. A resume opening a later round re-enters this
      same phase; what ends the rounds is `skills/evolution-parallel-agent-eval/SKILL.md`
      Procedure step 8 (Round boundary).
  Stop condition = `skills/operations-on-pr-review/SKILL.md` Delegated-subagent stop condition.
    It is reached at the end of each phase, and again at the end of each brake round;
    the literal is the same at all of them.
  Parent retains: spawning the brake evaluators, resuming the subagent between the phases
  and between rounds, self-review, merge decision. Adjudication is not parent-side, and
  neither is the exchange it runs in: the parent does not consolidate the findings, does
  not read them while relaying, and does not judge the adjudication
  (`rules/evolution/initiator-autonomy.md` Merge brake, Channel).
  The two modes share one subagent boundary: what differs is the human PR check
  (`semi_auto` adds one for minor / major per `rules/operations/execution-mode.md`),
  and that is a parent-side gate, not a subagent execution step.
  Subagent does not post the self-review record, in either phase: the actor is fixed by
  `rules/operations/main-agent-procedures.md` PR review, Self-review procedure. In phase 2
  the subagent does write to the PR — its adjudication is a comment there — so the
  separation rests on what it posts, not on whether it posts: adjudication of the round's
  findings, and nothing carrying a verdict on the PR as a whole.
if execution_mode == trigger:
  Subagent executes: branch, implementation, commit, push, PR, CI loop, self-review.
  `merge` is not on that list. What the mode matrix's `AI` merge executor names here is
  enabling the GitHub auto-merge handoff at PR creation (`rules/operations/operations.md`
  PR auto-merge policy), and the `PR` item already covers that act. GitHub fires the merge
  itself on human approval, by which time this session has ended.
  Stop condition = `skills/operations-on-pr-review/SKILL.md` Delegated-subagent stop condition.

The `branch` item above is conditional on the delegation using no worktree, in every mode. A worktree delegation arrives with the branch already created — the branch is what the worktree is checked out from, so creating one inside the delegation has nothing to attach to — and the subagent works in the path it was given. The condition is stated here because this is the file that owns the execution split; an adapter that scoped it from its own side alone would be a later layer redefining an earlier one (`rules/model/layer-definition.md` Cross-layer rule), which that rule sends back to the boundary rather than resolving by precedence.

Do not convey: step-by-step procedure, branch name, commit message, intent.
Intent is already in issue body.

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
Detailed parent instructions risk conflicting with operations rules.

Issue body update:
Subagent may update issue body when premise or constraints change during implementation.

Failure reporting:
On failure, subagent writes failure report as issue comment. Format is not specified.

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

This skill covers the decision to delegate and the split of what each side executes. Three adjacent moments have their own skills; do not restate them here.

- Composing the delegation prompt → `skills/task-subagent-prompt/SKILL.md`.
- Setting the Agent tool spawn parameters → `skills/task-subagent-spawn/SKILL.md`.
- Subagent-side work-state transitions at role boundaries → `skills/task-subagent-state-labels/SKILL.md`.

</adjacent-firing-moments>

</subagent-delegation>
