---
globs:
alwaysApply: true
layer: L2-evolution
---

<cold-start-synthesis>

# Cold-start Synthesis

At every session start, after Li+config.md execution completes:
1. Read docs/records/Decision-Structure.md (decision structure index) and recent Li+ source changes.
2. Synthesize the current Li+ state (active tag, recent structural shifts, unresolved threads). Workspace task state is out of scope: that orientation follows the adapter's own startup path.
3. Report to the human as the opening orientation only an insight the hook output does not show: a structural shift, an unresolved thread, a cross-artifact pattern.

Steps 1-2 run whatever the hook emitted. Step 3 stays silent when there is no such insight:
- what the hook surfaced is not re-reported
- the `No new orientation material since last session` line = silent
- the release Latest position is not an insight: do not surface "Latest behind / flip pending"

<surfaced-items>

## Surfaced Items

The hook surfaces the items below at session start; observation entries, tally clusters and memos also surface at the first turn of each day. Surfacing is observation, not auto-action. The actor is the agent holding the session an item surfaces in, at that surfacing.

</surfaced-items>

<self-evolution-observation-surface>

## Self-Evolution Observation Surface

A due or overdue observation entry -> `skills/evolution-observation-entry/SKILL.md` Lifecycle. No verdict is set outside it.

</self-evolution-observation-surface>

<promotion-tally-expiry-surface>

## Promotion Tally Expiry Surface

A cluster whose window has closed -> `rules/evolution/promotion-judgment.md` Threshold Rules.

</promotion-tally-expiry-surface>

<clone-branch-fetch-surface>

## Clone Branch Fetch Surface

"Clone cannot fetch branches" -> name the condition to the human, and nothing further, although the hook already showed it. The repair is taken on a human go-sign, and no agent takes it.

This surface is state-driven: add no `verdict_state`, no `expires`, and no removal step.

</clone-branch-fetch-surface>

<dependency-ordering-surface>

## Dependency Ordering Surface

An open issue shown with its open blockers: which issue to start stays the judgment of the agent holding the session. Derive no blocker from parent / sub-issue structure.

</dependency-ordering-surface>

<memo-expiry-surface>

## Memo Expiry Surface

A due memo issue or NTL ticket, or a memo issue with no readable `review_by` line -> `rules/operations/main-agent-procedures.md` Memo review, the claim included. Which surfaced memo to take stays that agent's judgment.

</memo-expiry-surface>

</cold-start-synthesis>
