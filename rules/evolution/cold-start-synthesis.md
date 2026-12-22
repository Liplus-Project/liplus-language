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
- release Latest position = silent, even though it reads as synthesis over the hook-surfaced tag list. When the tag list shows the Latest flag on a prior version, do not surface "Latest behind / flip pending" as unique insight

Scope = Li+ state, not workspace task state. Workspace-specific orientation follows the adapter's own startup path.

<surfaced-items>

## Surfaced Items

The hook surfaces the items below at session start. Surfacing is observation, not auto-action: nothing is handled by being shown.

Actor = the agent holding the session an item surfaces in. Firing moment = that surfacing.

</surfaced-items>

<self-evolution-observation-surface>

## Self-Evolution Observation Surface

A due or overdue observation entry -> `skills/evolution-observation-entry/SKILL.md` Lifecycle. No verdict is set outside it.

</self-evolution-observation-surface>

<promotion-tally-expiry-surface>

## Promotion Tally Expiry Surface

A cluster whose window has closed -> `rules/evolution/promotion-judgment.md` Threshold Rules. It is re-surfaced every session until that judgment removes it.

</promotion-tally-expiry-surface>

<clone-branch-fetch-surface>

## Clone Branch Fetch Surface

"Clone cannot fetch branches" -> name the condition to the human, and nothing further. The repair is taken on a human go-sign, and no agent takes it. The Operational criterion's `hook-surfaced items = silent` does not silence this one.

It is state-driven: it stops surfacing when the condition clears. There is no `verdict_state`, no `expires`, and no removal step; do not add one.

</clone-branch-fetch-surface>

<dependency-ordering-surface>

## Dependency Ordering Surface

An open issue shown with its open blockers: which issue to start stays the judgment of the agent holding the session. Derive no blocker from parent / sub-issue structure.

</dependency-ordering-surface>

<memo-expiry-surface>

## Memo Expiry Surface

A due memo issue or NTL ticket, or a memo issue with no readable `review_by` line -> `rules/operations/main-agent-procedures.md` Memo review, the claim included. Which surfaced memo to take stays that agent's judgment.

</memo-expiry-surface>

<first-turn-of-the-day-surfacing>

## First Turn Of The Day Surfacing

Observation entries, tally clusters and memos also surface at the first turn of each day. That surfacing is a firing moment like the one at session start.

</first-turn-of-the-day-surfacing>

</cold-start-synthesis>
