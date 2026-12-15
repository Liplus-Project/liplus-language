---
name: operations-on-release
description: Invoke when a pre-create CD check is about to run / a release is about to be created after its human confirmation / `gh release edit` is about to run on any release / a release tag or title must be resolved against project convention / subagent capability is unavailable and the parent is executing operations directly. Provides the release create procedure.
layer: L4-operations
---

<canonical-release-creation-command-ai>

# Canonical Release Creation Command (AI)

Release create = start the repository's verified publish workflow, then wait on its run in the foreground:

```
gh workflow run {publish workflow} -R {owner}/{repo} -f {input}={value} ...
gh run watch {run id} -R {owner}/{repo} --exit-status
```

Inputs = the ones the workflow declares, the passing result comment (URL or id) among them. Li+ language: `{publish workflow}` = `liplus-release.yml`, inputs `tag`, `title` = {version}, `record`. What the workflow must check before it publishes = `rules/operations/main-agent-procedures.md` Pre-publish real-device check; it publishes the release as Latest. Run failed = read whether the release exists (`gh release view {tag} -R {owner}/{repo}`) and report that with the reason to human. Do not run `gh release create` directly, and do not pass `--target main`.

Release body = the generated notes. Do not publish an empty body.

Precondition = the pre-publish real-device check (`rules/operations/main-agent-procedures.md` Pre-publish real-device check) has passed on the artifact this release distributes.

`--latest` is never omitted on any `gh release edit` (a notes or title edit included): `--latest=true` on the release that is Latest, `--latest=false` on any other.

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
Project with a CD workflow that creates tags: use the existing CD-created tag that points at the candidate commit; do not create a new tag.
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

Execute the canonical release creation above with resolved {tag}, {version} and the passing result comment.

</release-create>

<post-release-wiki-sync>

## Post-release wiki sync

Run `skills/operations-on-wiki-sync/SKILL.md`.

</post-release-wiki-sync>

</release-execution-procedure>
