---
name: operations-on-release
description: Invoke when a pre-create CD check is about to run / a release is about to be created after its human confirmation / `gh release edit` is about to run on any release / a release tag or title must be resolved against project convention / subagent capability is unavailable and the parent is executing operations directly. Provides the release create procedure.
layer: L4-operations
---

<canonical-release-creation-command-ai>

# Canonical Release Creation Command (AI)

```
gh release create {tag} \
  --target main \
  --title {version} \
  --generate-notes \
  --latest=true
```

Release body = the generated notes. Do not pass an empty body via `--notes ""`.

Precondition = the pre-publish real-device check (`rules/operations/main-agent-procedures.md` Pre-publish real-device check) has passed on the artifact this release distributes.

`--latest` is never omitted, on create or on any `gh release edit` (a notes or title edit included): `--latest=true` on the release that is Latest, `--latest=false` on any other.

</canonical-release-creation-command-ai>

<version-base-rule>

# Version Base Rule

Base the version on the most recent release, prereleases included (`gh release list --limit 1`), not on the latest stable.

</version-base-rule>

<release-tag-and-title-rule>

# Release Tag and Title Rule

Tag format and release title follow the project's convention: read it from the project's docs/ or CI/CD config before creating the release.
Default (Li+ language): tag = CD-created build-YYYY-MM-DD.N, title = "{version}" (e.g. "v1.9.0").
npm package projects: tag = v{semver}, title = "v{semver}".
Project with a CD workflow that creates tags: use the existing CD-created tag; do not create a new tag.
Project using npm version: the tag is the one the npm version command creates.

</release-tag-and-title-rule>

<release-execution-procedure>

# Release Execution Procedure

<release-checks-pre-create>

## Release checks (pre-create)

CD check:
  if mcp__github-webhook-mcp available:
    poll get_pending_status every 60 seconds
    on workflow_run pending: list_pending_events -> get_event -> check conclusion -> mark_processed
  else:
    Poll gh api until all CD checks complete.
  CD pass = proceed. CD fail = escalate to human (do not release).

</release-checks-pre-create>

<release-create>

## Release create

Execute the canonical `gh release create` command above with resolved {tag} and {version}.

</release-create>

<post-release-wiki-sync>

## Post-release wiki sync

Run `skills/operations-on-wiki-sync/SKILL.md`.

</post-release-wiki-sync>

</release-execution-procedure>
