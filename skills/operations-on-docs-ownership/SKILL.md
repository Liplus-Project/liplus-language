---
name: operations-on-docs-ownership
description: Invoke when a behavior or spec change is about to be committed / a normative sentence or parity block duplicated across files is about to be edited / a docstring or comment in a `tests/**` file of the Li+ repository is about to be written. Provides the same-PR docs rule, the pre- and post-edit grep-sweep pair, and what test prose may state.
layer: L4-operations
---

<docs-and-requirement-ownership>

# Docs And Requirement Ownership

Distribution projects must have requirements spec as minimum docs.
New or small projects: one requirements spec file is minimum acceptable form.
Larger projects may split requirements spec across multiple docs when it improves readability.
Requirements spec fixes what must be satisfied, from the accepted purpose, premise, and constraints of issues.
For behavior change, bug fix, or spec change:
  update requirements spec first
  then update code and tests to implement and verify that spec delta

Which source holds what (requirements spec / implementation) = `rules/operations/operations.md` Operations Rules, source-of-truth split.
Standalone memo or experiment log may exist, but it is source of truth for neither.

Docs check on commit:
If this commit changes behavior = verify `docs/` carries the requirement it serves and how that requirement is verified.
If not yet updated = add docs update before push. Do not defer to a separate PR.

<detection-signs>

## Detection signs

When editing a member of a set that must stay synchronized, run a grep-sweep pair around the edit:

- Before editing a source normative sentence or a parity block, grep the full set it belongs to and enumerate every member. Set the edit target from that enumeration, not from memory.
- After editing, re-grep the same set and confirm zero remaining members carry the old form. Pre-grep (enumerate the set) and post-grep (confirm zero misses) are run as a pair.

Sets that must be swept this way (typical):

- docs mirror sync targets — the same normative content carried in `docs/` (and its wiki mirror).
- parity blocks — every adapter / host block that must hold the same content (e.g. claude `CLAUDE.md` ↔ codex `AGENTS.md`).
- all occurrences of one normative sentence — the same statement repeated across multiple files or multiple lines in one file.

Tell that the pair is being skipped:

- Edited one member of a known mirror / parity set and pushed without re-grepping the rest.
- Deleted or rewrote a normative sentence in one location while other occurrences of the same sentence remain in their old form.
- Assumed the set is fully covered from recall instead of re-grepping after the edit.

</detection-signs>

<prose-in-tests>

## Prose in tests

Binds every line of prose — docstring, comment — in a `tests/**` file of the `LI_PLUS_REPO` repository. What such prose may state is what that test observes, and where the claim it tests is fixed; a norm of its own it may not state. Where a norm is needed, point at the surface that holds it (`rules/**`, `skills/**`) instead of restating it.

A statement about system behavior carries the conditions it was observed under. A word reaching past them — `permanently`, `always`, `never`, `any` — is written out, or the conditions are written in beside it.

Out of scope: the test's intent, reproduction steps, and references to a prior issue / PR / commit. This states nothing about them.

</prose-in-tests>

</docs-and-requirement-ownership>
