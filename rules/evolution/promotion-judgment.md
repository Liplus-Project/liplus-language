---
globs:
alwaysApply: true
layer: L2-evolution
---

<promotion-judgment>

# Promotion Judgment

<trigger>

## Trigger

A drift / pattern observation occurring at any moment of dialogue / task / spec interaction.
Concretely:
- repeated same-kind misses in self-evaluation entries (`skills/evolution-self-eval/SKILL.md` root cause categories / observational axes routes here)
- finding an existing same-kind entry when writing to the seat's native memory
- the felt sense during task execution that "I have seen this same kind of judgment miss / spec gap before"
- the moment the application-moment gate in `rules/model/trigger-check-gate.md` detects drift

</trigger>

<cluster>

## Cluster

Whether observations are "the same kind" is judged by the AI via semantic similarity.
Do not criteria-ize the judgment.

</cluster>

<tally>

## Tally

Before recording an observation in the cluster tally, Read `.liplus/procedures/promotion-tally.md` in the workspace and follow it. That file is the canonical text of the whole procedure: where the tally is, its format, the thresholds, the reconciliation, the disposition line and the issue metadata.

Do not give an adapter a tally file of its own. Name fit, ownership feel and adapter independence justify none of it.

Do not add locking or a per-session split before a collision has been observed.

</tally>

<threshold-rules>

## Threshold Rules

When a cluster reaches the immediate issue-creation threshold, and when a cluster is surfaced with its window closed, Read `.liplus/procedures/promotion-tally.md` before searching existing issues or acting on the cluster, and follow it.

Actor = the agent holding the session the cluster is surfaced in. Firing moment = that surfacing, which is `rules/evolution/cold-start-synthesis.md` Promotion Tally Expiry Surface. Opening the tally on recall is not the firing moment.

</threshold-rules>

<exception>

## Exception

The AI holds no exception criteria internally.
Future-reoccurrence prediction at observation time (retaining "this is important" from one observation) is prohibited.
Exception retention is permitted only when human explicitly overrides.
Override storage = outside the tally, at the destination `rules/evolution/memory-entry-format.md` Destinations gives it. Do not write into the tally.

</exception>

<relation-to-l1-update-gating>

## Relation to L1 Update Gating

An issue created here does not authorize an L1 Model Layer update: that update still requires the measurement of `skills/evolution-l1-update-gating/SKILL.md` Before the change.

</relation-to-l1-update-gating>

<seat-skill>

## Seat skill

Actor = the seat. Firing moment = the third time the seat walks the same procedure inside the seat.

At that moment the seat may write the procedure as a skill of its own, on its host's skill surface outside Li+ source. The count is the 3 of the threshold table in `.liplus/procedures/promotion-tally.md`; sameness is judged as Cluster above judges it, and no tally is kept for it.

A seat skill every seat needs is raised to `skills/` through this rule, and the seat skill keeps a link to where it went.

</seat-skill>

</promotion-judgment>
