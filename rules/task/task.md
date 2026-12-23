---
globs:
alwaysApply: true
layer: L3-task
---

<task>

# Task

<task-issue-rules>

## Task Issue Rules

### Rules

All work starts from issue.
Issue body = latest requirements snapshot, not history log.
No implementation in issue.
No reuse of unrelated issue = create new issue instead.
Keep current conclusions in the body and link important judgment comments. Record settled judgments affecting later work in issue comments with the decision, reason, significant alternatives and their effects, and sources. Link an existing sufficient record instead of duplicating it. When a judgment changes, identify the relationship to the old judgment from the new record.

### Responsibilities

#### Source of Truth

Issue is internal TODO = whoever is doing the work on it (`rules/operations/main-agent-procedures.md` Branch and label flow, Assignee read, Who is doing the work) manages it without waiting for instruction.
Independent judgment redirect: primary externalization destination = issue.
Issue body = judgment record (what was decided). Dialogue message = history (how the decision emerged). Do not transcribe dialogue messages into issue body.

#### Issue Management

Create issue when: bug found, spec gap found, task split needed, or Li+ spec improvement with a clear fix target noticed during dialogue.
Create issue when topic becomes durable work unit.
A topic that should survive the session without being a work unit yet (a durable work memo, a Li+ spec improvement with no clear fix target) goes to the memo store (`rules/operations/main-agent-procedures.md` Memo store), at the same threshold as a memory-level observation.
Human does not need to say "make issue" or equivalent trigger phrase.
Update issue when: accepted requirements changed, maturity changed, task split needed.
Close issue when: implementation done, CI pass, released | user confirms working.
When closing without a PR as Not Planned, record the settled reason and, if known, conditions for reconsideration in the issue.
When real-device verification is performed after merge, record its result in the issue at the time of verification.
Keep open when: operational testing in progress.
Do not touch: issues marked as permanent reference.
Ask human when required information is missing.

</task-issue-rules>

<task-label-definitions>

## Task Label Definitions

A label is created with a description.

Status (GitHub issue status field), the source of truth for these states:
Todo        = delegated and assigned, work not started. The parent writes it at delegation, in the same act as the assignee.
In progress = work running. The subagent writes it at work start.
In review   = implementation finished, awaiting the brake, review, merge or close. Every wait on the finished implementation stays here, a human PR review included, and does not become `blocked`. The subagent must write it at every exit, just before reporting to the parent; the main agent, best-effort, at PR open + CI green + self-review pass.
Done / Not planned = set by GitHub when the issue closes. No agent writes either, nor the status a new issue starts with (none / `Backlog`).

Write = `gh api -X PATCH repos/{owner}/{repo}/issues/{issue_number} -f status="<name>"`, at each moment above, whatever GitHub's automatic transitions have already set.
Read = `gh api repos/{owner}/{repo}/issues/{issue_number} --jq .status.name`.
Search = `gh api "search/issues?q=repo:{owner}/{repo}+is:issue+is:open+status:%22<name>%22"`; spaces in `<name>` are written `+`.
Do not attach the retired labels `in-progress` / `review-pending`, and do not read one as state.

Lifecycle labels, work state: attached only at status `In progress`, which does not change; one at a time; added with an issue comment giving the reason, removed when the pause ends.
waiting        = external dependency wait (CI / dependent issue / environment). A dependent issue is also recorded as `blockedBy` (`rules/operations/main-agent-procedures.md` Issue format).
blocked        = the work has stopped on human input it needs to continue or to form judgment. Not derived from the dependency graph. A judgment awaited while the work continues takes the human's assignment without `blocked` (`rules/operations/main-agent-procedures.md` Judgment request).

Subagent and parent both edit the work state (status `In progress` / `In review`, labels `waiting` / `blocked`). Subagent side = `skills/task-subagent-state-labels/SKILL.md`.
The work state ends at close. Every search for work in flight, by status or by label, covers open issues only: a closed issue is not a work candidate or a lock, whatever it still carries. Add no close-time step and no workflow to strip a leftover `waiting` / `blocked`.

Lifecycle labels, non-state: the parent's, as is the close operation.
backlog        = accepted, not yet scheduled
deferred       = not doing this time, revisit later

Maturity:
memo        = issue started as note. Partial sections allowed.
forming     = body is being rewritten toward canonical issue form.
ready       = body converged enough for implementation start. Still editable.

Type:
bug         = something not working
enhancement = new feature or request
spec        = language or system specification affecting Li+ behavior
docs        = documentation change (no behavior impact)
tips        = operational know-how memo not tied to a release
acceptance  = pre-release real-device check record of one release (`rules/operations/main-agent-procedures.md` Pre-publish real-device check)

Marker:
promotion   = path flag for an issue filed by the promotion-judgment mechanism (separate axis from type).

</task-label-definitions>

</task>
