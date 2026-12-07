---
name: operations-on-release
description: Invoke when a pre-create CD check or pre-publish real-device check is about to run / a release is about to be created after its human confirmation / `gh release edit` is about to run on any release / a release tag or title must be resolved against project convention / subagent capability is unavailable and the parent is executing operations directly. Provides the release create procedure.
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

Release body = GitHub generated release notes (`--generate-notes`). Do not pass an empty body via `--notes ""`.

The release is created as Latest, and `--latest=true` is passed explicitly. Precondition = Real-device check (pre-publish) below has passed on the artifact this release distributes. No check passed -> no release.

The Latest set at create is part of release create and its go-sign, not a separate Latest flip (`rules/operations/execution-mode.md` human judgment gate).

Every `gh release edit` on a release, a notes or title edit included, passes `--latest` explicitly: `--latest=true` on the release that is Latest, `--latest=false` on any other.

</canonical-release-creation-command-ai>

<version-base-rule>

# Version Base Rule

Base on most recent release = includes prereleases.
Not latest stable only.
Use: `gh release list --limit 1` (includes prereleases).

</version-base-rule>

<release-tag-and-title-rule>

# Release Tag and Title Rule

Tag format and release title follow project convention.
Default (Li+ language): cd_tag = build-YYYY-MM-DD.N, title = "{version}" (e.g. "v1.9.0")
npm package projects: tag = v{semver}, title = "v{semver}"
If project has CD workflow that creates tags: use existing CD-created tag, do not create new tag.
If project uses npm version: tag is created by npm version command.
Check project docs/ or CI/CD config for convention before creating release.

</release-tag-and-title-rule>

<release-execution-procedure>

# Release Execution Procedure

<release-checks-pre-create>

## Release checks (pre-create)

1. CD check:
  if mcp__github-webhook-mcp available:
    poll get_pending_status every 60 seconds
    on workflow_run pending: list_pending_events -> get_event -> check conclusion -> mark_processed
  else:
    Poll gh api until all CD checks complete.
  CD pass = proceed. CD fail = escalate to human (do not release).

</release-checks-pre-create>

<real-device-check-pre-publish>

## Real-device check (pre-publish)

Before create, check on a real device the same artifact the release will distribute, built from the candidate commit:
- tag-distributed source (Li+ language: the CD-created build tag) = a seat updates to that tag (`LI_PLUS_CHANNEL=tag`) and runs on it.
- installer = build the installer from the candidate commit, run it on the real device, and attach that same file to the release.
- service published by CD (MCP server, webhook receiver) = run the candidate commit, confirm the connection and a representative operation; publish through the existing CD.

Pass = proceed to the human confirmation of release create. Fail = do not release; report to human.

</real-device-check-pre-publish>

<release-create>

## Release create

Execute the canonical `gh release create` command above with resolved {tag} and {version}.
Version type proposal and confirmation follow `rules/operations/release-version-rule.md`.

</release-create>

<post-release-wiki-sync>

## Post-release wiki sync

Run `skills/operations-on-wiki-sync/SKILL.md`. The gate literal is canonical in `rules/operations/operations.md` Operations Rules (always-on); do not restate it here.

</post-release-wiki-sync>

</release-execution-procedure>
