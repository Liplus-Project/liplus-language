---
name: operations-on-sub-issue
description: Invoke when a subagent has pushed the first commit on a parent branch with sub-issues and per-commit CI is wanted / per-sub-issue PRs are being considered for CI visibility / the parent executes operations directly for lack of subagent capability. Provides the early draft PR pattern.
layer: L4-operations
---

<ci-visibility-single-parent-pr-with-draft-early-open>

# CI visibility — single parent PR with draft early open

Open the parent PR as a draft right after the first commit is pushed to the parent branch, and read each later push's CI on that PR.
Per-commit CI visibility is not a reason to split into per-sub-issue PRs.

</ci-visibility-single-parent-pr-with-draft-early-open>
