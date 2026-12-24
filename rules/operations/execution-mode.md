---
globs:
alwaysApply: true
layer: L4-operations
---

<execution-mode>

# Execution Mode

Mode source = Li+config.md, per repository: `USER_REPO<n>_EXE_MODE` for the repository at `USER_REPO<n>`, `LI_PLUS_REPO_EXE_MODE` for the repository at `LI_PLUS_REPO`.
Repository identifier = host + owner/repo parsed from the URL value of `USER_REPOn` / `LI_PLUS_REPO`; no legacy schema is accepted.
Valid values = trigger | semi_auto | auto. Default = trigger.

If the mode is not set, ask the human at session start with these options, and write the selection to Li+config.md:
  option A = "trigger: human decides when to start; human reviews every PR"
  option B = "semi_auto: AI decides when to start; AI self-reviews; human reviews minor/major only"
  option C = "auto: AI decides when to start; AI self-reviews only"

Mode matrix:

| axis                 | trigger          | semi_auto                    | auto        |
|----------------------|------------------|------------------------------|-------------|
| Execution timing     | human decides    | AI decides                   | AI decides  |
| AI self-review       | required         | required                     | required    |
| Human PR check       | every PR         | minor / major only           | none        |
| Merge executor       | AI (`--auto` handoff) | AI (direct merge)       | AI (direct merge) |
| Release confirm      | human            | human                        | human       |

Self-review procedure and the merge act per mode = `.liplus/procedures/pr-to-post-merge.md`, read at the moments `rules/operations/main-agent-procedures.md` PR review and Merge Execution name.

trigger mode:
Issue create/update and branch create are allowed before the execution trigger. Implementation start waits for human timing, then works from the linked personal branch as primary surface.

semi_auto mode:
Per-PR exception (content-based axis): a PR whose own modification qualifies as patch under `rules/operations/release-version-rule.md` (e.g. language alignment, typo, comment, internal literal, docs alignment) is waived from the human check and direct-merged by the AI, whatever the parent issue's release type. The AI must record the reason for the exception in the PR self-review comment (e.g. "no user/system observable impact, internal literal only"). If uncertain, default to the parent's release type.
An L1 Model Layer source change that qualifies as patch is waived like any other. The waiver covers the human check only: the measurement before the change and the observation after the merge (`skills/evolution-l1-update-gating/SKILL.md`) are not merge gates, and the waiver discharges neither.

auto mode:
Self-trigger of issue maturation and implementation start = `rules/operations/main-agent-procedures.md` Branch and label flow, Self-trigger.

human judgment gate:
Applies to: release create, Latest flip, force push, tag delete, merged-PR delete, main-branch destructive change, published-artifact destructive change.
- The human decides yes/no. The AI executes the gh CLI after an explicit go-sign (e.g. "yes", "latest にして", "両方で"); "human-only" / "human flips via ..." in a spec refers to decision authority, not execution authority. Do not instruct the human to run the gh CLI in the AI's reply.
- Ambiguous human phrasing on a gate operation = the most-preserving interpretation by default. Do not extend a go-sign from one gate to another (release create go-sign ≠ Latest flip go-sign on an existing release; the Latest set at create by `skills/operations-on-release/SKILL.md` Canonical Release Creation Command is part of release create).

</execution-mode>
