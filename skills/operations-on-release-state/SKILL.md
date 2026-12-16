---
name: operations-on-release-state
description: Invoke when a release state flag (prerelease or latest) is about to be changed on an existing GitHub release / a Latest flip on an existing release is being executed after its human go-sign / an existing prerelease is about to be promoted to stable / several existing releases need their state normalized in bulk / subagent capability is unavailable and the parent is executing operations directly. Provides the release state rule and the Latest flip procedure.
layer: L4-operations
---

<release-state-rule>

# Release State Rule

Independent axis from version type. Version type criteria (patch / minor / major) live in `rules/operations/release-version-rule.md` (always-on) and are not restated here.

default = latest=true, prerelease=false. A release is created as Latest once the real-device check of the artifact it distributes has passed (`skills/operations-on-release/SKILL.md` Canonical Release Creation Command, `rules/operations/main-agent-procedures.md` Pre-publish real-device check), for any version type.
prerelease = not created. A new release comes only from the verified publish workflow, as Latest (`skills/operations-on-release/SKILL.md` Canonical Release Creation Command). A prerelease that already exists is kept, not deleted. Promotion of one = strip flag (`gh release edit {tag} --prerelease=false --latest=false`), keep the same tag; moving Latest to it is a Latest flip (below).
latest on an existing release = human-only. Moving Latest to a release other than the one being created is a Latest flip: `gh release edit {tag} --latest=true`.
Every `gh release edit` passes `--latest` explicitly (`skills/operations-on-release/SKILL.md` Canonical Release Creation Command).

**Authority axis**: "human-only" refers to decision authority, not execution authority — human decides, AI executes `gh release edit ... --latest=true` after explicit go-sign. See `rules/operations/execution-mode.md` human judgment gate for the full gate list and axis definition.

</release-state-rule>

<latest-anchor-requirement>

# Latest Anchor Requirement

The repository must always hold one explicit Latest release (`make_latest=true`): the newest release whose real-device check passed. This release is the Latest anchor.
When the anchor is absent, `--latest=false` on a release is overridden by the legacy default and that release is promoted to Latest against intent.
Treat the anchor as repo-wide persistent state, not a per-release attribute.

</latest-anchor-requirement>

<latest-flip-procedure-human-go-sign>

# Latest Flip Procedure (human go-sign)

```
gh release edit {tag} --repo {owner}/{repo} --latest=true
```

GitHub enforces a single Latest per repo, so the previous anchor automatically loses its Latest badge. The flipped release becomes the Latest anchor.
Tag names remain unchanged across the flip; only the Latest state moves.

</latest-flip-procedure-human-go-sign>

<bulk-state-normalization>

# Bulk State Normalization

To normalize multiple existing releases to the no-state form, first pin one release as the anchor with `--latest=true`, then PATCH the remaining releases with `--latest=false`. Reversing the order leaves the repo anchorless, so `--latest=false` is silently overridden by the legacy default and one of the target releases ends up Latest again.

</bulk-state-normalization>
