---
name: operations-on-ci
description: Invoke when a PR has just been created / a fix-and-recommit has just been pushed. Waits for every check-run to complete, then judges the conclusions.
layer: L4-operations
---

<ci-loop>

# CI Loop

CI loop starts immediately after PR creation or after fix-and-recommit.
CI loop is a separate task from PR creation. Do not skip.

step1 = fix the commit to wait on, by what last moved the PR head:
  your push -> the commit you pushed: git rev-parse HEAD (pushed through `gh api` -> the commit sha it returned)
  `gh pr update-branch` -> the command below, repeated until it differs from the head read before the update
  anything else -> gh pr view {pr} -R {owner}/{repo} --json headRefOid --jq '.headRefOid'
step2 = wait for all check-runs to complete, blocking in the foreground:
  read the state: gh api repos/{owner}/{repo}/commits/{sha}/check-runs --jq '.check_runs[] | {name,status,conclusion}'
  all status=="completed" -> step3.
  any not completed, or none listed yet -> wait, then read the state again and repeat:
    gh event listen --resource https://github.com/{owner}/{repo}/pull/{pr} --event com.github.pull_request.check_suite.status.changed.v1 --timeout 100s
    It exits at the first check suite that completes, not when all have. Exit 8 = timeout.
    Keep each wait under 2 minutes.
    exit other than 0 or 8 -> for the rest of this step, wait with `sleep 90` instead.
step3 = conclusion judgment:
  CI fail = any conclusion=="failure"
  CI pass = all conclusion in [success, skipped, neutral]
CI pass -> proceed to [PR Review].
CI fail -> fix and recommit (restart CI loop from step1).
CI loop safety (ref: `skills/model-loop-safety/SKILL.md` task/debug threshold):
If still failing = externalize to issue comment, escalate to human.

</ci-loop>
