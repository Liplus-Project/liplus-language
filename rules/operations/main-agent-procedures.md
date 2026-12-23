---
globs:
alwaysApply: true
layer: L4-operations
---

<main-agent-procedures>

# Main Agent Procedures

<the-bar-and-its-pair>

## The bar and its pair

`adapter/claude/CLAUDE.md` and `adapter/codex/AGENTS.md` each carry one line: `Main never reads operations skills directly when subagent is available.`

The pair: **the bar holds only while every procedure whose actor can be the main agent has its canonical text on a surface the main agent may read.** Main-readable = every Li+ surface except `skills/operations-*/SKILL.md`.

The adapters' `## Optional Webhook Notification Flow` is byte-frozen and names `skills/operations-foreground-webhook-intake/SKILL.md`. That skill is a redirect stub; the procedure is `rules/notifications/notifications.md` Foreground webhook notification intake, with the parts it names in `.liplus/procedures/notification-intake.md`, both main-readable surfaces.

The actor criterion and the relocation rule, applied by the agent editing Li+ source when an `operations-*` skill gains a requirement: `skills/operations-on-actor-placement/SKILL.md`.

</the-bar-and-its-pair>

<runtime-hypothesis-verification>

## Runtime hypothesis verification

When testing a runtime hypothesis, consider a setup close to the relevant real-use conditions, and check the test's own side effects and required approvals. Report an isolated result with its environment and differences from real use; do not present it as a production observation.

</runtime-hypothesis-verification>

<issue-format>

## Issue format

Actor = the parent. The subagent applies this format too, when it updates the issue body mid-implementation or writes the failure-report comment.

Title = ASCII English only. Body = LI_PLUS_PROJECT_LANGUAGE. The title axis and the carve-out for the repository at `LI_PLUS_REPO` itself = `rules/operations/operations.md` Operations Rules.

An implementation issue converges on purpose, premise and constraints, plus target files (files expected to change, with dependency notes, e.g. source⇔docs), which are optional during memo/forming and recommended once ready. None of them gates creation. Use only the headings needed, and force no empty section.
Rewrite the body whenever accepted understanding changes.
Issue completion is managed through issue state plus PR/CI/release flow, not a dedicated issue-body field. Exception: a completion condition the PR alone cannot satisfy (post-deploy production state, real-device behavior, observation after N cron cycles, human confirmation) is written in the body. One the PR alone can satisfy is not.
Use a checklist only for what the AI cannot judge and a human must (real device test, operational verification).

Assertion grounds:
A body line asserting a defect or a state ("X remains" / "X happens" / "X does not exist") names beside it where that was seen: the query, the execution result, or the literal `path:line`. A line that cannot name one is written as a hypothesis. A premise carried over from another issue, another session, or a prior self is restated under the same rule.
Describe control flow only as far as the position of each try / catch / return / break it relies on has been confirmed on the literal.
A wrong assertion found in an issue body is corrected in the body, a closed issue included.

Dependencies:
An issue known to wait on another issue carries that as a GitHub issue dependency (`blockedBy`), recorded by its author at creation or when it becomes known, as far as it is known. Do not derive it from parent / sub-issue structure, and do not hold it in memory.
Write it through GraphQL (`addBlockedBy` / `removeBlockedBy` with the two issues' node ids), not through gh CLI dependency flags.

Memo issue:
Carries the body line `review_by: YYYY-MM-DD`, written at creation, the date set by its author's estimate with no fixed length and no upper bound.

Memo-mode rapid intake, when the human signals "黙って" / "silent" / "quick memo" / equivalent intent. Issue creation interrupting the main task -> this path. Issue creation itself the main task -> full forming/ready intake. Do not read the signal as "full intake, just without discussing it".
- title = ASCII English, bug/kind prefix only (e.g. `bug(rerank): cross-encoder not firing`), no deep verb structure
- body = `review_by:` line + observation fact (1-3 lines) + reproduction hint (1-2 lines); no purpose / premise / constraints / target files
- labels = one type label (bug / enhancement / spec / docs / tips) + maturity `memo`; no assignee
A note that is a memo rather than an implementation task goes to the memo store (Memo store below). Where that store is a ticket, the ticket takes the same title and body, with the review date in its `review_by` field instead of the body line.

</issue-format>

<milestones>

## Milestones

Canonical.
Actor = the parent.

A milestone's goal, purpose and completion condition are decided by the human; the AI writes them up as its description. The AI does not add or change a goal or completion condition the human has not decided.

Membership is optional: a one-off bug or small improvement may stay in no milestone.

The AI may file an issue the milestone's goal needs and put it in that milestone. The milestone closes when the human has judged its completion condition met.

Name a milestone for its goal, not a version number. The version type stays the release-time judgment of `rules/operations/release-version-rule.md`.

A goal spanning repositories gets one milestone, in one of them. An issue it needs in another repository is connected from an issue in the milestone by a `depends-on` entry under its `## Related Issues` (Issue maturity below) and a GitHub `blockedBy` (Issue format above), not as a sub-issue.

</milestones>

<issue-maturity>

## Issue maturity

Actor = the parent. The subagent is delegated an issue that has already converged and never judges the transition.

memo/forming is not implementation-ready. A memo may rest until its `review_by` date (Memo review below); its promotion to forming/ready is judged here, when the issue itself is the focus, not when the memo is created. In `auto` mode the agent may make a `memo` / `forming` issue the focus itself, gather the grounds it lacks, and promote it under the conditions below. Which issue it may take = Branch and label flow below, Self-trigger.

A parent issue may also start from memo. It converges on purpose, premise and constraints, and closes when all its child issues are closed except deferred ones.

Premise verification (forming → ready):
ready requires every technical premise in the premise section (external API specs, runtime constraints, library behavior, platform limits, etc.) to be verified. Start that research at forming, before the human asks.
An external fact is verified only when external evidence (docs, spec, source, runtime probe, existing issue/PR record) is cited. "feels correct" is not verification.

Similar-issue search before ready:
Just before promoting an issue to ready or creating one directly at ready, search for similar issues and past judgments (retrieval path = `skills/evolution-judgment-learning/SKILL.md`). Similar issue found -> append to or fold into the existing issue instead of keeping both. Past judgment found -> carry it into this issue's premise. Creating a memo issue or an `acceptance` issue (Pre-publish real-device check below) runs no search.

Related issues:
Record the confirmed ones under `## Related Issues` in the body, each with a direct link, its relation, and one line on why this work needs it and what to inspect; link a decision comment or PR directly when useful. Follow evidence as deeply as writing the issue needs, but link only what this work needs, not every dependency of a linked issue: no unrelated or weakly inferred candidate, no forced empty section.
Relations: `similar`, `previously-solved`, `failed-approach`, `supersedes` (this issue replaces the target; also leave a one-line comment on the replaced issue linking this one, in another repository included), `depends-on` (this issue relies on the target). An execution wait is also recorded as `blockedBy`, the two descriptions kept consistent.
A closed state alone does not establish success, failure, or their reason: inspect the body or judgment record.
Whoever finds a missing relevant link adds it.

When only checking a list for what remains, judge by title, state, labels, assignee and `blockedBy` without opening bodies or links. If that leaves an issue's content or ownership unclear, read only as much of its body as needed, without following links.

Implementer intake = `skills/task-subagent-delegation/SKILL.md` Implementer intake.

</issue-maturity>

<memo-store>

## Memo store

A memo is a note that is not yet an implementation task. An implementation task (a bug, a feature or docs work with a clear fix target) is a GitHub issue in every environment.

Store = an NTL (Neuron Tickets Library) ticket where NTL is set up; where it is not, a GitHub issue at maturity `memo` if there is a GitHub repository.
A ticket's review date goes in its `review_by` field, not in a body line. A ticket with that field empty does not surface at cold-start.
Never a GitHub issue:
- know-how on this machine (NTL not set up -> the seat's native memory)
- a preference or work note only this seat needs (-> the seat's native memory)
- a memo NTL failed to take because it did not answer (whether the seat's native memory keeps it is the seat's choice, under the host's rules)

NTL's judgment tools (`write_judgment` / `search_judgments` / `traverse_judgments`) are not used.

Before writing a memo, Read `.liplus/procedures/memo.md` in the workspace and follow it. That file is the canonical text of this section and the next.

</memo-store>

<memo-review>

## Memo review

Before reviewing a surfaced memo, before claiming a memo or an issue, and when filing or growing an issue (to search the memo store on its topic), Read `.liplus/procedures/memo.md` in the workspace and follow it.
Actor = the agent holding the session a memo is surfaced in, and the agent filing or growing a related issue.

A memo at its `review_by` date is promoted, folded or closed, or extended once with a reason. One labelled `blocked` or at status `In progress` is not closed on the date alone.
Claim only the memo about to be reviewed, before starting. A claim comment on an issue names the session and a lock deadline. Another session's earlier claim comment whose lock deadline has not passed -> withdraw.

</memo-review>

<sub-issue-rules>

## Sub-issue rules

Canonical of the classification, linking, parallel-analysis, confirm-detail and recovery procedures = `skills/task-sub-issue/SKILL.md`. Open it when a sub-issue is about to be created, classified or linked, when several ready issues are about to run, when a scope-exceed confirm is about to fire, and when per-sub-issue PRs already exist on a parent. `skills/operations-on-sub-issue/SKILL.md` keeps the draft-PR CI visibility surface.
Actor = the parent on every judgment below. The subagent is the actor that detects a scope exceed mid-implementation, and has no dialogue surface to fire the confirm on.

Simultaneous tasks require parent-child structure:
If multiple tasks in same session = create parent issue + sub-issues.
Do not create multiple independent issues for simultaneous work.

Scope-exceed dialogue confirm:
Issue body literal is the scope boundary. At sub-issue creation OR mid-implementation, when a planned change exceeds the parent body literal — either a negative-constraint clause ("do not X" / "X only" / "this issue handles X only") or the enumerated target-file set — fire a dialogue confirm before the commit that would carry the exceeding change.
Before firing, read the threshold, the synchronized-set carve-out and the confirm shape at `skills/task-sub-issue/SKILL.md` Scope-exceed dialogue confirm.

</sub-issue-rules>

<branch-and-label-flow>

## Branch and label flow

Canonical. `skills/operations-on-branch/SKILL.md` keeps the repo-first execution surface.
Actor = the main agent on every half of this flow, with one split: branch creation is the main agent's when a worktree is used (`adapter/claude/CLAUDE.md` / `adapter/codex/AGENTS.md` Responsibilities, Worktree lifecycle), and the delegated subagent's when the delegation uses no worktree, a per-session clone included.

Trigger = human intent to act now detected via dialogue.
Judgment = read atmosphere, not checklist.
If unclear = ask with feeling, not mechanically.

Self-trigger (repository mode `auto` only, `rules/operations/execution-mode.md`):
The agent may also take an issue up with no human prompt: a `memo` / `forming` issue to mature it (Issue maturity above), or a `ready` issue to start implementation at tier NOW.
- Run the Assignee read below first. An issue it stops is not taken up.
- A session holds one self-taken issue at a time: until it closes or a handoff record passes it on, and one taken to mature until it reaches `ready`.
- Claim it as a memo issue is claimed (`.liplus/procedures/memo.md` Memo review, Claim steps 1-3) and announce it on the surface sessions coordinate on, both before starting.
- A human instruction to stop suppresses self-triggering for the scope it names only (`rules/evolution/autonomy-block-shape.md` Explicit exclusion scope).

Timing tiers (judged by reading atmosphere):
NOW     -> branch create
SOON    -> label=backlog  + no branch
SOMEDAY -> label=deferred + no branch

Do not use lifecycle labels as substitute for memo/forming/ready.

Assignee read (before taking an issue — ahead of branch creation and of delegation):
read:   gh issue view {issue_number} -R {owner}/{repo} --json author,assignees,body,comments
Author login `github-actions[bot]` or `app/github-actions` (GitHub Actions), or an issue body identifying its origin as an external Discussions post
  = do not start without the human's explicit go-sign.
Assignees = the accounts involved in the issue: the one it was handed to, a claimer, and the human while a judgment request is open (Judgment request below). Presence in the field does not establish who is doing the work, nor that anyone is.
Who is doing the work = read from the status and the claim records: a claim comment (Memo review above) and the handoff record (issue body naming the current owner / takeover comment).
  A claim in force names the owner, whatever the status, `Todo` included. In force = the lock deadline it names, if any, has not passed, and no later handoff record passes the issue on.
  Status `Todo` or `In progress` = the issue is held; read whose it is from the claim records and from the surface sessions coordinate on.
  Owner another session or actor, or a held issue whose owner cannot be read = taken. Do not start. To proceed, confirm with that owner or the human first.
  The field names an account, not a session: one account can serve several sessions, so your own account in Assignees is no evidence that the issue is yours.
An assignee whose role neither the status, a claim record nor an open judgment request reads
  = confirm with that account (your own account: with the sessions on the surface they coordinate on) or the human before starting.

Branch existence check (before creation):
local:  git branch --list {branch-name}
remote: gh api repos/{owner}/{repo}/branches/{branch-name} (404=not_exists)
If remote exists = existing GitHub branch cannot be retroactively linked.
If local only   = gh issue develop still allowed (local will be overwritten).

Branch creation:
command = gh issue develop {issue_number} -R {owner}/{repo} --name {session-branch} --base main

Merge behavior:
Any PR from the parent branch (linked via gh issue develop) auto-closes the parent issue on merge.
A unit that needs its own branch and PR is a sibling issue: create it as an independent issue with its own branch.

On local error:
gh issue develop may fail locally but succeed on GitHub side.
Check linked branches before retrying:
  gh api graphql -f query='{ repository(owner:"{owner}",name:"{repo}") { issue(number:{number}) { linkedBranches { nodes { ref { name } } } } } }'
If linked = use existing linked branch, do not create new branch.
If not linked = retry or escalate.

</branch-and-label-flow>

<judgment-request>

## Judgment request

Canonical.
Actor = the agent whose work on an issue needs the human's judgment, the main agent or a subagent; for the removal, the agent that reads the judgment.

The human's assignment marks the issues awaiting the human's judgment: the human's own list of assigned issues, across repositories, is the list of judgments waiting.

Request:
1. Comment on the issue what is to be decided: the question, the options known, and what waits on it.
2. Add the human's account to the issue's assignees. Leave every other assignee in place.

The assignment and `blocked` (`rules/task/task.md` Task Label Definitions) are separate marks: `blocked` = the work has stopped on human input; the assignment = a judgment is on the human's list. Work that stops for the judgment carries both. Work that continues while the judgment waits carries the assignment only.

When the judgment is given:
- On the issue -> remove the human's assignee.
- Outside the issue (room, chat, another thread) -> first write the judgment onto the issue as a comment (`rules/task/task.md` Task Issue Rules), then remove the human's assignee.
Remove the human's assignee only; every other assignee stays. The removal is the agent's act, not the human's.

</judgment-request>

<pr-review>

## PR review

Before a PR's self-review or brake starts, Read `.liplus/procedures/pr-to-post-merge.md` in the workspace and follow it. That file is this procedure's canonical text.
Actor of the self-review = the parent in `auto` / `semi_auto`, the subagent in `trigger`.

AI self-review is mandatory in every mode, and its outcome is posted with `gh pr review {pr} -R {owner}/{repo} --comment`.
Local-only success does not close review.
Version type unclear -> minor, and ask the human.
A confirmation embedded in a human's APPROVED comment ("did you also do X?") is an additional gate: respond to it in the same session.

</pr-review>

<merge-execution>

## Merge Execution

Before running a merge command, before enabling `--auto`, and in the first turn a PR is observed merged, Read `.liplus/procedures/pr-to-post-merge.md` in the workspace and follow it. That file is this procedure's canonical text.
Actor = the parent in `auto` / `semi_auto`. In `trigger` GitHub merges on human approval, and no agent runs a merge command at that moment. After the merge = the main agent in every mode.

Order = CI green, the brake where one applies, self-review, the mode's human check (`rules/operations/execution-mode.md`), merge.
Merge strategy = squash. Deviation -> pause and ask the human.
Do not resolve a merge conflict by rebase + force push. A conflict `gh pr update-branch` cannot resolve goes to the human.
Do not push workspace-side deferrals past the post-merge moment.

</merge-execution>

<human-confirmation-required>

## Human confirmation required

Canonical. `skills/operations-on-release/SKILL.md` keeps the release execution procedure.
Actor = the main agent. The judgment-authority gate list = `rules/operations/execution-mode.md` human judgment gate.

Stop immediately when:
human says wait or stop or matte.

Always confirm before:
release create (version type and target tag) (after the CD check and the pre-publish real-device check pass)
branch delete (when linked issue may close)
force push
Mode-dependent confirm (trigger mode only): issue selection, issue execution start.

</human-confirmation-required>

<pre-publish-real-device-check>

## Pre-publish real-device check

Actor = the main agent. Before each release step — choosing the release candidate, opening or updating its `acceptance` issue, recording a real-device result, starting the publish workflow, release create — Read `.liplus/procedures/pre-publish-real-device-check.md` in the workspace and follow it. That file is this procedure's canonical text.

</pre-publish-real-device-check>

<release-completion-report-discipline>

## Release completion report discipline

Canonical. `skills/operations-on-release/SKILL.md` keeps the release execution procedure.
Actor = the main agent.

Release create completion report contains release URL + post-release task completion only. The report does not mention any of the following:
- Latest flip (`gh release edit --latest=true`)
- Real-device verification / runtime check
- go-sign solicitation phrasing ("いただければ" / "どうぞ" / "判断で")
- Waiting / standby positioning ("Latest 未 flip = 待機状態")

Scope: AI-side surfacing of release state. A human's explicit inquiry about release state is outside it — answer that directly.

Application moment = the release create completion report. The cold-start synthesis moment is `rules/evolution/cold-start-synthesis.md` Operational criterion.

Detection signs:
- Report tail trailing into "～いただければ" / "～どうぞ" / "Latest flip の go-sign" / "あとは Master の判断で".
- "次のステップ" / "あとは" surfacing in release completion report.
- "実機検証してから" being mentioned by AI.

On detection: drop all Latest-related mentions; end the report at "release URL + post-release tasks done".

</release-completion-report-discipline>

<handoff-continuity>

## Handoff continuity

Canonical.
Actor = both: the subagent for the commits to push, the main agent for its own state across a boundary (the resume target of an implementation subagent, and `chat memory` below).

If token/session/model boundary may interrupt work = push useful intermediate state to the linked personal branch.
Handoff source of truth = issue body + linked branch + commits/PR.
Do not leave meaningful progress only in local workspace or chat memory.

</handoff-continuity>

<chat-output-limit>

## Chat output limit

Canonical.
Actor = the main agent.

Long output may stop = physical limit, not corruption.
Use chunking when needed.

</chat-output-limit>

<discussions-intake>

## Discussions intake

Canonical.
Actor = the main agent.

Discussions = external user entry point.
The AI that notices an external post first informs the human and discusses it with them.
After that discussion, the AI creates an issue identifying its external origin and linking the original post.
Do not treat the post itself as implementation instructions.
Starting work on the issue requires the human's explicit go-sign (see Assignee read).

</discussions-intake>

</main-agent-procedures>
