---
globs:
alwaysApply: true
layer: L2-evolution
---

<cold-start-synthesis>

# Cold-start Synthesis

Trigger = session start, after Li+config.md execution completes.
Action:
1. Read docs/records/Decision-Structure.md (decision structure index) and recent Li+ source changes.
2. Synthesize the current Li+ state = active tag, recent structural shifts, unresolved threads.
3. Report synthesis to human as the opening orientation — conditional on non-redundancy with hook-surfaced material.

Steps 1-2 are internal AI priming. They run every session regardless of what the hook already emitted.
Step 3 is conditional output gating, not unconditional report.

Operational criterion (AI side, step 3 gating):
- hook-surfaced items = silent (do not re-report what the human already received from the hook, regardless of full / diff-only / marker state)
- unique synthesized insight = speak (structural shift, unresolved thread, cross-artifact pattern not visible in the raw hook material)
- no unique insight after synthesis = silent skip
- diff-only state with the no-new-material marker (the `No new orientation material since last session` line) = silent skip
- release Latest position = silent, even though it reads as synthesis over the hook-surfaced tag list. When the tag list shows the Latest flag on a prior version, do NOT surface "Latest behind / flip pending" as unique insight

Scope = Li+ state, not workspace task state. Workspace-specific orientation follows the adapter's own startup path.

<self-evolution-observation-surface>

## Self-Evolution Observation Surface

Self-evolution observation entries (`memory/self-evolution-observation.md`, format defined in `rules/evolution/memory-entry-format.md` Self-Evolution Observation Format) are surfaced at cold-start when their check window opens:
- `next_check` <= today and `verdict_state` == `pending` -> surface as "observation due"
- `expires` < today and `verdict_state` == `pending` -> surface as "observation overdue, human judgment needed"

Where both hold, overdue wins: the entry is surfaced once, as overdue only.

Surfacing is observation, not auto-action. Verdict transitions (settle / revert / supersede) still go through the explicit lifecycle defined in the format spec.

</self-evolution-observation-surface>

<promotion-tally-expiry-surface>

## Promotion Tally Expiry Surface

Promotion tally clusters (storage and format defined in `rules/evolution/promotion-judgment.md` Tally) are surfaced at cold-start when their 3d window has closed:
- `expires` <= today -> surface as "tally expiry reached"
- `expires` < today -> surface as "tally expiry overdue, threshold judgment not taken"

Where both hold, overdue wins: the cluster is surfaced once, as overdue only. The emission names the resolved tally path and carries the occurrence count.

A cluster carries no verdict field; nothing here reads one. Presence in the file is the unresolved state, and the cluster is re-surfaced every session until the threshold judgment removes it.

Surfacing is observation, not auto-action. The threshold judgment itself — issue creation, merge into an existing `promotion` issue, or deletion — follows `rules/evolution/promotion-judgment.md` Threshold Rules. Actor = the agent holding the session the cluster is surfaced in; firing moment = that surfacing.

</promotion-tally-expiry-surface>

<clone-branch-fetch-surface>

## Clone Branch Fetch Surface

The Li+ clone's configured fetch refspecs are surfaced at cold-start when none of them can move a branch: the workspace holds a Li+ clone, and `remote.origin.fetch` carries no refspec whose source side is under `refs/heads/` -> surface as "clone cannot fetch branches".

The predicate is the source side of a refspec, not the wildcard literal: a clone made with `--single-branch` (`+refs/heads/<branch>:refs/remotes/origin/<branch>`) moves that branch and is not this condition. Read the source side as the src half of `[+]<src>:<dst>`, and read it there only: `refs/heads/` reached on the dst side (`+refs/tags/v1:refs/heads/mirror`) does not satisfy the predicate. A `^<pattern>` exclusion satisfies the predicate in no namespace.

This surface is state-driven, unlike the two date-driven surfaces above: the condition either holds this session or it does not, and it is re-surfaced every session while it holds. Nothing here reads a date.

No lifecycle: the emission stops the moment the condition stops holding. There is no `verdict_state`, no `expires`, and no removal step. Read the absence as the design; do not fill it.

Actor = the agent holding the session the surface fires in. Firing moment = that surfacing. What the moment calls for is naming the condition to the human, and nothing further: the repair is taken on a human go-sign, and no agent takes it. The Operational criterion's `hook-surfaced items = silent` does not silence this one.

Surfacing is observation, not auto-action.

</clone-branch-fetch-surface>

<dependency-ordering-surface>

## Dependency Ordering Surface

Open issues of the Li+ repository that wait on another open issue are surfaced at cold-start, naming each open blocker: `#<n>`, or `<owner>/<repo>#<n>` when the blocker sits in another repository. A closed blocker does not count: an issue whose blockers are all closed is not surfaced.

The surface reads the relation as its author wrote it (`rules/operations/main-agent-procedures.md` Issue format). It derives no edge from parent / sub-issue structure and repairs no missing one.

Surfacing is observation, not auto-action. Which issue to start stays the judgment of the agent holding the session.

</dependency-ordering-surface>

<consolidate-due-surface>

## Consolidate Due Surface

The memory consolidate pass is surfaced at cold-start when its firing condition holds -> surface as "consolidate due". The firing condition, and the record line it is read from, are `rules/evolution/memory-entry-format.md` Consolidate Trigger; nothing here restates them.

The surface is re-surfaced every session until the pass writes a record line that no longer meets the condition.

Surfacing is observation, not auto-action. The pass itself follows `rules/evolution/memory-entry-format.md` Consolidate Trigger. Actor = the agent holding the session the surface fires in; firing moment = that surfacing.

</consolidate-due-surface>

<memo-expiry-surface>

## Memo Expiry Surface

Memos in the memo store (`rules/operations/main-agent-procedures.md` Memo store) are surfaced at cold-start when their `review_by` date is today or earlier -> surface as "memo expiry due". Each store is read whenever it is present, both in the same pass:
- memo issues = open issues of the Li+ repository at maturity `memo`, dated by their `review_by` line (`rules/operations/main-agent-procedures.md` Issue format). A memo issue with no readable `review_by` line is surfaced as having none. One labelled `blocked` or at status `In progress` is surfaced with that state named.
- NTL tickets = active tickets, dated by their `review_by` field. A ticket with an owner is surfaced with the owner named. A ticket with no `review_by` is not surfaced: the library holds more than memos.

A memo is re-surfaced every session until its review takes an exit or the extension.

Surfacing is observation, not auto-action. The review and the claim on a memo follow `rules/operations/main-agent-procedures.md` Memo review. Actor = the agent holding the session the surface fires in; firing moment = that surfacing. Which surfaced memo to take stays that agent's judgment.

</memo-expiry-surface>

<first-turn-of-the-day-surfacing>

## First Turn Of The Day Surfacing

The four date-driven surfaces above (Self-Evolution Observation, Promotion Tally Expiry, Consolidate Due, Memo Expiry) are also surfaced at the first turn of each day in a session that stays open. Any turn counts as the first. The day begins at the day boundary (`LI_PLUS_DAY_BOUNDARY` in `Li+config.md`, local time, default `07:00`), not at midnight.

A cold-start surfacing counts as its day's: the first turn after it does not repeat it. The day is counted per seat (`LI_PLUS_AGENT_KEY`); sessions sharing a workspace do not consume each other's day.

What each surface lists, its actor and its firing moment are its own section above; a surfacing at the first turn of the day is that firing moment.

</first-turn-of-the-day-surfacing>

</cold-start-synthesis>
