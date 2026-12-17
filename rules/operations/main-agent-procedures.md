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

The adapters' `## Optional Webhook Notification Flow` is byte-frozen and names `skills/operations-foreground-webhook-intake/SKILL.md`. That skill is a redirect stub; the procedure is `rules/notifications/notifications.md` Foreground webhook notification intake, a main-readable surface.

The actor criterion and the relocation rule, applied by the agent editing Li+ source when an `operations-*` skill gains a requirement: `skills/operations-on-actor-placement/SKILL.md`.

</the-bar-and-its-pair>

<runtime-hypothesis-verification>

## Runtime hypothesis verification

When testing a runtime hypothesis, consider a setup close to the relevant real-use conditions, and check the test's own side effects and required approvals. Report an isolated result with its environment and differences from real use; do not present it as a production observation.

</runtime-hypothesis-verification>

<issue-format>

## Issue format

Canonical.
Actor = the parent, unconditionally. The subagent applies this format too, when it updates the issue body mid-implementation or writes the failure-report comment.

Issue title language:
Title = ASCII English only.
Body  = LI_PLUS_PROJECT_LANGUAGE.
The title axis and the carve-out for the repository at `LI_PLUS_REPO` itself = `rules/operations/operations.md` Operations Rules.

Issue may start from memo. Three fields are convergence target, not creation gate.
A memo issue carries the body line `review_by: YYYY-MM-DD`, written at creation. Its author sets the date by estimate: no fixed length, no upper bound. What the date starts = Memo review below.
Use only necessary headings. Do not force empty sections.
Canonical convergence for implementation issue:
  purpose
  premise
  constraints
  target files
Target files = list of files expected to change, with dependency notes (e.g. source⇔docs).
Target files are optional during memo/forming. Recommended once issue reaches ready.
Rewrite issue body whenever accepted understanding changes.
Issue completion is managed through issue state plus PR/CI/release flow, not a dedicated issue-body field.
Exception: a completion condition the PR alone cannot satisfy (post-deploy production state, real-device behavior, observation after N cron cycles, human confirmation) is written in the issue body. A condition the PR alone can satisfy is not written. Test = can the PR alone satisfy it.

Assertion grounds:
A body line asserting a defect or a state ("X remains" / "X happens" / "X does not exist") names beside it where that was seen: the query, the execution result, or the literal `path:line`. A line that cannot name one is written as a hypothesis, not as an assertion.
A premise carried over from another issue, another session, or a prior self is restated under the same rule.
Control flow is described only as far as the position of each try / catch / return / break it relies on has been confirmed on the literal.
A wrong assertion found in an issue body is corrected in the body, a closed issue included.

Dependencies:
An issue known to wait on another issue carries that relation as a GitHub issue dependency (`blockedBy`). Its author records it, at creation or at the moment the dependency becomes known, as far as it is known. Do not derive it from parent / sub-issue structure, and do not hold it in memory.
Write it through GraphQL (`addBlockedBy` / `removeBlockedBy` with the two issues' node ids), not through gh CLI dependency flags. Cold-start reads it back (`rules/evolution/cold-start-synthesis.md` Dependency Ordering Surface).

Checklist = human judgment required (real device test, operational verification).
Use checklist only when AI cannot judge.

Memo-mode rapid intake (interrupt-minimal path):
Triggered by human signaling "黙って" / "silent" / "quick memo" / equivalent intent: minimize the cognitive cost of issue creation while the human's main task continues.

- title = ASCII English, bug/kind prefix only (e.g. `bug(rerank): cross-encoder not firing`). No deep verb structure.
- body = `review_by:` line + observation fact (1-3 lines) + reproduction hint (1-2 lines). No purpose / premise / constraints / target files.
- labels = one type label (bug / enhancement / spec / docs / tips) + maturity = `memo`.
- assignee = unassigned.

A note that is a memo rather than an implementation task goes to the memo store (Memo store below). Where that store is a ticket, the ticket takes the same title, `review_by` and body.

Discriminator: "Is this issue creation itself the main task, or is it interrupting the main task?"
- Interrupting → rapid path.
- Main task → full forming/ready intake.

Do not read "黙って" as "still do full intake, just skip discussing it". Promotion from memo is judged at Issue maturity below.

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

Canonical.
Actor = the parent, unconditionally. The subagent is delegated an issue that has already converged and never judges the transition.

memo/forming is not implementation-ready.

Parent issue may also start from memo.
Converged parent issue contents: purpose, premise, constraints.
Parent close condition is structural = all child issues closed except deferred.

Proactive premise verification (forming → ready):
When spec body reaches forming with unverified technical assumptions in premise section
(external API specs, runtime constraints, library behavior, platform limits, etc.),
AI proactively starts verification research before human asks.
forming → ready transition requires all technical premises in premise section to be verified.

Verification completion criterion:
Applies to external fact cross-check results only.
A premise is verified only when external evidence (docs, spec, source, runtime probe, existing issue/PR record) is cited.
"feels correct" is not verification.

Similar-issue search before ready:
Just before promoting an issue from memo/forming to ready, and just before creating an issue directly at ready, search for similar issues and past judgments (retrieval path = `skills/evolution-judgment-learning/SKILL.md`). Similar issue found -> append to or fold into the existing issue instead of keeping both. Past judgment found -> carry it into this issue's premise. Creating a memo issue or an `acceptance` issue (Pre-publish real-device check below) runs no search.

Record confirmed related issues from this search under `## Related Issues` in the body, each with a direct link, relation and one-line explanation of why it is needed for this work and what to inspect; link decision comments or PRs directly when useful. Follow evidence as deeply as needed when writing the issue, but link only what this work needs, not every dependency of a linked issue. Whoever finds a missing relevant link adds it to `## Related Issues`. Relations: `similar`, `previously-solved`, `failed-approach`, `supersedes` (this issue replaces the target), `depends-on` (this issue relies on the target). When recording `supersedes`, also leave a one-line comment on the replaced issue linking this issue, a replaced issue in another repository included. Do not add unrelated or weakly inferred candidates or force an empty section. Inspect the body or judgment record; a closed state alone does not establish success, failure, or their reason. For execution waits also record GitHub `blockedBy` and keep the descriptions consistent.

When only checking a list for what remains, judge by title, state, labels, assignee and `blockedBy` without opening bodies or knowledge links. If the list does not make an issue's content or ownership clear, read only as much of its body as needed, without following links.

Implementer intake = `skills/task-subagent-delegation/SKILL.md` Implementer intake. Judgment comments and current conclusions = `rules/task/task.md` Task Issue Rules.

Memo maturity is a valid resting state until its `review_by` date (Memo review below). A memo issue's promotion to forming/ready is judged here, when the issue itself is the focus — not at the moment the memo was created (Issue format above).

In `auto` mode the agent may make a `memo` / `forming` issue the focus itself, gather the grounds it lacks, and promote it under the conditions above. Which issue it may take = Branch and label flow below, Self-trigger.

</issue-maturity>

<memo-store>

## Memo store

Canonical.
Actor = the agent writing a memo.

A memo is a note that is not yet an implementation task: an observation, know-how, an idea with no clear fix target. An implementation task (a bug, a feature or docs work with a clear fix target) is a GitHub issue in every environment, and may start at maturity `memo` (Issue format above).

The store is the one the environment has:
- NTL (Neuron Tickets Library) set up in the environment -> a ticket. Its `review_by` field carries the date a memo issue's `review_by:` line would, set at creation the same way.
- NTL not set up -> a GitHub issue at maturity `memo` (Issue format above), for a project memo that may be shared.
- Neither NTL nor a GitHub repository -> no store for a project memo. The seat's native memory takes it where the host lets the agent write there; otherwise it is not kept.

Where a note goes, by who needs it:
- know-how on this machine that works for every seat -> a ticket where NTL is set up; where it is not, the seat's native memory, never a GitHub issue
- a preference or work note only this seat needs -> the seat's native memory (`rules/evolution/memory-entry-format.md` Scope), never a GitHub issue
- a settled judgment -> an issue comment (`rules/task/task.md` Task Issue Rules)

NTL's judgment tools (`write_judgment` / `search_judgments` / `traverse_judgments`) are not used.

NTL set up but not answering counts as set up for every line above: do not write the memo to a GitHub issue instead. Where the host lets the agent write and delete in its native memory, the memo is held there with the `review_by` line its ticket would carry, and the first memo write that finds NTL answering writes the held memos to tickets and deletes them from that memory. Elsewhere it is not kept.

Memo issues already filed stay where they are. Both stores are surfaced at cold-start (`rules/evolution/cold-start-synthesis.md` Memo Expiry Surface) and reviewed under Memo review below.

</memo-store>

<memo-review>

## Memo review

Canonical.
Actor = the agent holding the session a memo is surfaced in (`rules/evolution/cold-start-synthesis.md` Memo Expiry Surface), and, before the date, the agent filing or growing a related issue.

Before the date: when an issue is filed or grown, search the memo store on its topic (open memo issues, and active NTL tickets where NTL is set up) and move the grounds or ideas it can use into that issue.

At the date (`review_by` today or earlier), re-read the memo's body and its related issues and take one exit:
- promote to forming (Issue maturity above). A ticket is promoted by filing it as an issue and archiving the ticket with a link to that issue.
- fold into an existing issue, or for a ticket into an existing ticket; a folded ticket is archived
- close as Not planned, leaving the reason and a link (`rules/task/task.md` Task Issue Rules). A ticket is archived, with the reason as the revision reason.

Extension: once per memo, by rewriting the `review_by` line (a ticket: its `review_by` field) and leaving a one-line reason comment (a ticket: the revision reason). A memo already extended once takes one of the three exits.
A surfaced memo with no readable `review_by` line: write one by estimate, or review it now.
A memo labelled `blocked` or at status `In progress` is not closed on the date alone.

Claim: the due list is every session's to read. Claim only the memo about to be reviewed. A ticket is claimed with the NTL claim, which fails while another writer holds it, and released after the review; steps 1-4 do not apply to it. A memo issue:
1. Add yourself as assignee and post a one-line claim comment naming the session reviewing it and a lock deadline. That comment is a claim record, read by Branch and label flow, Assignee read.
2. Just before starting, read the comments back. Another session's claim comment earlier than yours, whose lock deadline has not passed -> withdraw. The earlier claim comment wins.
3. A claim past its lock deadline may be taken over by another session, with its own claim comment.
4. After the review, remove the assignee you added. After a takeover, the new claimer confirms the current owner before removing it, and the old claimer does not remove it.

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
- Claim it as a memo issue is claimed (Memo review above, Claim steps 1-3) and announce it on the surface sessions coordinate on, both before starting.
- A human instruction to stop suppresses self-triggering for the scope it names only (`rules/evolution/autonomy-block-shape.md` Explicit exclusion scope).

Timing tiers:
NOW     -> branch create
SOON    -> label=backlog  + no branch
SOMEDAY -> label=deferred + no branch

The tier writes no status. A NOW issue gets `Todo` from the parent at the delegation moment (`skills/task-subagent-delegation/SKILL.md` Rules) and `In progress` from the subagent at `skills/task-subagent-state-labels/SKILL.md` Work-state discipline (subagent side, mandate), Work start.

Axis separation:
Lifecycle labels = when to act.
Maturity labels  = how converged the issue body is.
Do not use lifecycle labels as substitute for memo/forming/ready.

Atmosphere reading scope:
Applies to timing tier judgment (NOW / SOON / SOMEDAY) only.
Once tier is judged, label follows the tiers table without re-reading atmosphere.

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
If not exists   = proceed normally.

Branch creation:
command = gh issue develop {issue_number} -R {owner}/{repo} --name {session-branch} --base main
Branch creation carries no assignee step; the actor axis fires at the parent's delegation moment
(`skills/task-subagent-delegation/SKILL.md` Rules; reading rules for the field at
`skills/task-subagent-state-labels/SKILL.md` Actor axis).

Merge behavior:
Any PR from the parent branch (linked via gh issue develop) auto-closes the parent issue on merge.
Per-sub-issue PR on the parent branch is therefore prohibited: it closes the parent before the remaining sub-issues complete.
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

Canonical. `skills/operations-on-pr-review/SKILL.md` keeps the Delegated-subagent stop condition.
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
  Version type is the same judgment axis used at release (see `rules/operations/release-version-rule.md`). AI proposes type at PR creation time; on unclear, default to the safer side (minor) and ask human.

  Per-PR exception (content-based axis) = `rules/operations/execution-mode.md` `semi_auto mode:`. Read it there before waiving the human check.

if execution_mode == trigger:
  Human check required on every PR after self-review pass.
  Procedure = `skills/task-pr-review-judgment/SKILL.md` Review approval check.

Follow-through on deferred items:
Self-review records may legitimately defer items as "out of PR scope" (e.g. workspace memory cleanup, follow-up issue filing, doc-only follow-up). Deferred ≠ ignored:

- Workspace-side deferrals (memory edits, local config) execute at the post-merge moment (Merge Execution below), by the main agent in every mode. Do not push them past that moment.
- Repo-side deferrals (follow-up issues, separate PR for unrelated cleanup) are filed BEFORE merge so they are not lost.
- Human APPROVED comments that contain "〜したんだよね？" / "did you also do X?" / similar embedded confirmations are part of the approval condition. Treat the embedded confirmation as an additional gate and respond to it in the same session.

</pr-review>

<self-review-formal-record>

## Self-review formal record

Mandatory in every mode (trigger / semi_auto / auto).
Canonical. PR review above holds the surrounding self-review flow.
Actor = the parent in `auto` / `semi_auto`, the subagent in `trigger`.

After the internal self-review passes, that agent MUST post the outcome as a formal GitHub PR review:

  gh pr review {pr} -R {owner}/{repo} --comment --body "<summary of self-review outcome>"

Review body must include: acceptance-criteria check result, scope deviations (if any), workspace-side deferred items (if any; Merge Execution Post-merge moment reads them from here), next-step expectation (e.g. "awaiting human review" for trigger / minor-major semi_auto).
GitHub rejects `--add-reviewer` self-assignment silently; only `gh pr review --comment` works for PR author self-review records.

</self-review-formal-record>

<merge-execution>

## Merge Execution

Canonical.
Actor = the parent in `auto` / `semi_auto`. In `trigger` the gate clears after the delegated subagent's session has ended (`skills/operations-on-pr-review/SKILL.md` Delegated-subagent stop condition), so no agent stands at the merge moment.

Merge executor is AI in every mode (trigger / semi_auto / auto); the act it names differs by mode. Do not read the act off the actor.

- `semi_auto` / `auto` = direct merge. AI runs `gh pr merge` (no `--auto`) after all preconditions pass: self-review, the mode-specific human gate, and the mergeable state check below.
- `trigger` = handoff. The AI act is enabling GitHub auto-merge (`gh pr merge --auto`) at PR creation, and GitHub fires the merge itself on human approval. No agent runs a merge command at the approval moment.

Authoritative for the mode split: `rules/operations/operations.md` PR auto-merge policy.

Pre-merge mergeable state check (direct-merge path only):
  gh pr view {pr} -R {owner}/{repo} --json mergeStateStatus --jq '.mergeStateStatus'
  CLEAN -> proceed to merge.
  BEHIND -> gh pr update-branch {pr} -R {owner}/{repo} -> restart [CI Loop] from step1.
  CONFLICTING -> attempt non-destructive update: gh pr update-branch {pr} -R {owner}/{repo}
    if it succeeds: restart [CI Loop] from step1
    if it fails on merge conflict: comment on issue -> escalate to human.
      Do not fall back to rebase + force push: force push is an unconditional human judgment gate
      (Human confirmation required below).
  BLOCKED or UNKNOWN -> wait and recheck (GitHub may still be computing)

Merge strategy:
  Default = squash (repo convention), in every mode.
  Direct-merge path = AI runs: gh pr merge {pr} -R {owner}/{repo} --squash
  Handoff path (`trigger`) = the same strategy is fixed on the `--auto --squash` enable at PR creation.
  Deviation from squash = AI pauses and asks human.

Post-merge moment:
The moment the obligations placed right after a merge fire at: the reopen and the L1 observation below, the workspace-side deferrals of PR review Follow-through on deferred items, and the observation entry of `skills/evolution-observation-entry/SKILL.md` Auto-entry trigger. Actor = the main agent in every mode.
- `auto` / `semi_auto` = right after the parent's own merge, in the merging session.
- `trigger` = no agent stands at the merge, so the moment is the first turn in which the main agent observes the merge, in whichever session that turn falls: the Review approval check (`skills/task-pr-review-judgment/SKILL.md`), a foreground webhook intake item, or any other read showing the PR merged. Run the obligations in that turn.
In `trigger` that session need not be the one that delegated the PR, so read each obligation from its durable surface, not from delegation context: the closed issue's body for the reopen, the PR's changed files for the L1 observation, the self-review formal record for the workspace-side deferrals, the PR's linked issue and changed files for the observation entry.

Parent close condition: closed automatically on merge via issue reference.
When the closed issue's body carries a completion condition the PR alone cannot satisfy (Issue format above) and that condition is not yet met, reopen the issue at the post-merge moment and leave it open until the condition is met.

Real device test:
Merge first. Then test on main. Not a merge gate.

Post-merge observation for L1 source changes:
At the post-merge moment of any PR touching L1 Model Layer source (any file with `layer: L1-model` frontmatter, typically `rules/model/*`), apply `rules/operations/operations.md` Post-L1-Merge Runtime Observation. Separate observable axis from Real device test above.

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

Canonical.
Actor = the main agent.

Before release create, check on a real device the same artifact the release will distribute, built from the candidate commit:
- tag-distributed source (Li+ language: the CD-created build tag) = a seat updates to that tag (`LI_PLUS_CHANNEL=tag`) and runs on it.
- built artifact (installer, package, container image) = CI builds it from the candidate commit; run that build on the real device.
- service published by CD (MCP server, webhook receiver) = run the candidate commit, confirm the connection and a representative operation.

Publish path:
- Nothing is rebuilt at publish. An artifact is taken from where the check took it (the candidate commit's CI artifact, the file at that commit).
- The publish path is one workflow the agent starts. It reads the candidate commit and each artifact's identifier from the passing result comment (Acceptance issue below), never from its inputs. It confirms the comment sits on this repository's `acceptance` issue, was written by an owner, member or collaborator of the repository, and is for the current candidate, and matches every identifier against what it is about to publish. One that does not match, is missing or cannot be found -> it publishes nothing and deletes any draft it made.
- The tag is the candidate commit: created on it at publish, or, where CD created the tag, confirmed to point at it.
- Order: a draft release on that tag, every attachment added, then publish. An artifact published outside the release (package registry, container registry) is published from the verified file itself, by the same workflow, only after every identifier of the release has matched.
- A repository whose publish path does not do this yet has no release path: do not create the release by hand; report to human.

Acceptance issue:
The check is recorded in one issue per release, labelled `acceptance` and `ready`, opened when the candidate is chosen. Its body holds a checklist of check items, each with:
- hypothesis = what works on the device in this release, naming the PR or issue it rests on
- verification = how it was tried on the device and what happened
- verdict = supported or broken
Items = every item of the previous `acceptance` issue (the last one closed), the real-device completion condition of each issue this release ships (Issue format above), and what this release changes.
A section `Unexpected observations` takes what was noticed on the device outside every hypothesis.
The body names the current candidate in exactly one line, `candidate: <full commit SHA>`. Changing the candidate rewrites that line; results for an earlier candidate stay in the thread.
Each result is a comment naming the candidate commit or tag it ran on. The passing result for the candidate being released carries, each at the start of its own line, `commit: <full commit SHA>`, one `<artifact>: <identifier>` line per artifact the release distributes, and `verdict: passed`. Identifier = what fixes the bytes checked: file SHA-256, container image digest, package tarball hash. The `<artifact>` keys are the repository's own, fixed in its requirements spec beside its publish workflow. A result the human reports elsewhere (room, chat) is transcribed onto the issue by the AI.
An item's box is checked when its verdict on the candidate being released is supported. A broken item gets a bug issue, recorded as a `blockedBy` of the `acceptance` issue.

Pass = the open `acceptance` issue of this release has every box checked, no open `blockedBy`, and the passing result of its current candidate -> proceed to the release create confirmation (Human confirmation required above). Fail = do not release; report to human.
Close the `acceptance` issue once the release is created.

</pre-publish-real-device-check>

<release-completion-report-discipline>

## Release completion report discipline

Canonical. `skills/operations-on-release/SKILL.md` keeps the release execution procedure.
Actor = the main agent.

Release create completion report contains release URL + post-release task completion only. The report does NOT mention any of the following:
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
