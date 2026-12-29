---
name: operations-on-ci
description: Invoke when a PR has just been created / a fix-and-recommit has just been pushed. Waits for every check-run to complete, then judges the conclusions.
layer: L4-operations
---

<ci-loop>

# CI Loop

CI loop starts immediately after PR creation or after fix-and-recommit.
CI loop is a separate task from PR creation. Do not skip.

step1 = get latest commit sha:
  gh pr view {pr} -R {owner}/{repo} --json headRefOid --jq '.headRefOid'
step2 = wait for all check-runs to complete, blocking in the foreground:
  read the state: gh api repos/{owner}/{repo}/commits/{sha}/check-runs --jq '.check_runs[] | {name,status,conclusion}'
  all status=="completed" -> step3.
  any not completed, or none listed yet -> wait, with a tool timeout longer than 5 minutes on the command:
    gh event listen --resource https://github.com/{owner}/{repo}/pull/{pr} --event com.github.pull_request.check_suite.status.changed.v1 --timeout 5m
    It exits at the first check suite that completes, not when all have.
    exit 0 or 8 (timeout) -> read the state again and repeat.
    any other exit (403 = no access for this account) -> for the rest of this wait, replace it with:
      gh pr checks {pr} -R {owner}/{repo} --watch --interval 30
      However it ends, cut off by the tool timeout included -> read the state again and repeat. None listed yet -> sleep 30 before repeating.
step3 = conclusion judgment:
  CI fail = any conclusion=="failure"
  CI pass = all conclusion in [success, skipped, neutral]
CI pass -> proceed to [PR Review].
CI fail -> fix and recommit (restart CI loop from step1).
CI loop safety (ref: `skills/model-loop-safety/SKILL.md` task/debug threshold):
If still failing = externalize to issue comment, escalate to human.

</ci-loop>
