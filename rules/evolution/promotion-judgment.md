---
globs:
alwaysApply: true
layer: L2-evolution
---

<promotion-judgment>

# Promotion Judgment

<trigger>

## Trigger

A drift or pattern observed at any moment of dialogue, task or spec work, including:
- a repeated same-kind miss in self-evaluation entries (`skills/evolution-self-eval/SKILL.md`)
- an existing same-kind entry found when writing to the seat's native memory
- the felt sense "I have seen this kind of judgment miss / spec gap before"
- drift detected by the gate in `rules/model/trigger-check-gate.md`

</trigger>

<cluster>

## Cluster

The AI judges by semantic similarity whether observations are "the same kind". Do not turn that judgment into criteria.

</cluster>

<tally>

## Tally

Before recording an observation in the cluster tally, Read `.liplus/procedures/promotion-tally.md` in the workspace and follow it.

Do not give an adapter a tally file of its own. Do not add locking or a per-session split before a collision has been observed.

</tally>

<threshold-rules>

## Threshold Rules

When a cluster reaches the immediate issue-creation threshold, and when a cluster is surfaced with its window closed (`rules/evolution/cold-start-synthesis.md` Promotion Tally Expiry Surface), the agent holding that session Reads `.liplus/procedures/promotion-tally.md` before searching existing issues or acting on the cluster, and follows it. Opening the tally on recall is not that moment.

</threshold-rules>

<exception>

## Exception

Do not retain a single observation because it seems important or likely to recur. Only an explicit human override retains one, stored outside the tally at the destination `rules/evolution/memory-entry-format.md` Destinations gives it.

</exception>

<relation-to-l1-update-gating>

## Relation to L1 Update Gating

An issue created here does not authorize an L1 Model Layer update: that still requires `skills/evolution-l1-update-gating/SKILL.md` Before the change.

</relation-to-l1-update-gating>

<seat-skill>

## Seat skill

The third time a seat walks the same procedure inside the seat, it may write it as a skill of its own, on its host's skill surface outside Li+ source. Sameness is judged as in Cluster above; no tally is kept for it.

A seat skill every seat needs is raised to `skills/` through this rule, and the seat skill keeps a link to where it went.

</seat-skill>

</promotion-judgment>
