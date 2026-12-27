---
name: operations-on-wiki-sync
description: Invoke when a release has just been published / a wiki sync pre-push verification or integrity assertion must run / a new repository wiki needs its seed setup / a case-only rename must reach the wiki working tree on Windows. Provides the wiki sync procedure.
layer: L4-operations
---

<post-release-wiki-sync>

# Post-release Wiki Sync

After a release is published, mirror `docs/` into the GitHub Wiki. The sync gates release-flow completion; skipping it is prohibited.

</post-release-wiki-sync>

<ownership-boundary>

## Ownership Boundary

- **docs/-owned pages** come from every top-level `docs/*.md` and the nested Markdown sources listed in `docs/wiki/pages.tsv`. A top-level document keeps its filename. A nested document uses the specified Wiki slug. Keep an existing slug in the map when moving a document to preserve its Wiki URL and incoming links. The Decision Structure index sits at `docs/records/Decision-Structure.md`, mapped to the slug `Decision-Structure`; the startup hooks and the Wiki-only ownership check read it at that path, so moving it changes them in the same PR. Sync copies the source blob as written. Use absolute repository URLs for links from mirrored Markdown to repository code, so the link resolves from the Wiki as well.
- **Page map.** On the source ref, each nonblank, non-comment line of `docs/wiki/pages.tsv` contains a repository-relative path, a tab, a Wiki slug without the `.md` extension, and optionally the SHA-256 of an existing Wiki page to adopt as a third tab-separated field. Comments start with `#`. Slugs use letters, digits, underscores, dots and hyphens and must be usable as Windows filenames. The filename including `.md` is limited to 255 UTF-8 bytes and 255 UTF-16 code units. Sources must be regular, nested Markdown files under `docs/` on that ref. `docs/wiki/_Sidebar-head.md` is reserved for the sidebar. A ref without the map publishes its top-level pages.
- **Wiki-only = an explicit list, closed here.** These have no docs/ counterpart of their own name. Sync never deletes them and copies none of them, save the `_Sidebar.md` head below.
  - `_Sidebar.md`, split at its `**判断構造**` line. That line to end of file is the Decision Structure section: wiki-authored, never written by sync. Above that line is the navigation head, whose source is `docs/wiki/_Sidebar-head.md` on the source ref. Step 4 rebuilds and writes the head from that source. A PR that changes the set of published page names updates that file in the same PR, and `tests/test_wiki_sidebar_head.py` fails the PR that does not. The sync stops if any page claims the reserved name `_Sidebar.md`. A source ref without that file leaves the whole of `_Sidebar.md` wiki-authored. It is the only navigation page on the list: `Home.md` and `_Footer.md` live in `docs/`, so location already makes them docs/-owned. A wiki navigation page that is on neither side reaches the human as unclassified, and that escalation is how this list grows — by a change to this file, not by a per-repository convention.
  - Every Decision Structure entry indexed by `docs/records/Decision-Structure.md`. Their bodies exist only in the wiki, so for these the wiki is source (`rules/operations/operations.md` states that exception to docs-is-source-of-truth). Where an index row also links a section under `docs/`, that section is source; keep the row's wiki link, since this list is read from it. Entries carry no ordering prefix, so order is explicit in that index and in `_Sidebar.md` rather than in the filenames.
- **Anything else on the wiki is unclassified: present in the Wiki, absent from the docs-owned page names and the Wiki-only list.** It is not a deletion candidate. STOP and escalate, naming the page (step 4). Ownership is not observable from the wiki side — an unclassified page is either a leftover from a docs/ rename, where deleting is correct, or a wiki-source page the list has not caught up with, where deleting destroys the source. An instance of the second is a Decision Structure entry whose row is missing from `docs/records/Decision-Structure.md`. One of the two mistakes is unrecoverable from this side, so the widening of ownership above does not get to decide deletion; the human names which.

The two axes are separate and this section moves only the first: **which side is source** is decided by the published page names and the Wiki-only list, while **whether an orphan is deleted** stays a human judgment gate (`rules/operations/execution-mode.md` human judgment gate — human decides, AI executes). Reading a widened ownership rule as a widened deletion rule is what erases the wiki-source entries.

</ownership-boundary>

<pre-sync-verification>

## Pre-sync Verification

Run the four assertions in step 5 before staging or committing. Each one is STOP-and-escalate on failure: name the offending file to the human and do not push. Do not repair the wiki from this layer either — sidebar drift, an index row with no entry behind it, and broken cross-references all mean an earlier PR did not maintain what it changed, and release sync is a recurring checkpoint, not the repair layer.

- **Confirm `git -C {tmpdir} status --short` shows `D` and `M` on docs-owned page names only.** A `D` or `M` on any other name means the changed file set diverged from the ownership boundary. The ownership record may be added or modified when step 4 reports `OWNERSHIP_UPDATED`. Other exceptions: a page the human confirmed for deletion at step 4 shows a `D` and is expected, and `_Sidebar.md` shows an `M` when the script rebuilt its head — confirm then with `git -C {tmpdir} diff -- _Sidebar.md` that no line from its `**判断構造**` line onward changed.
- **Sidebar integrity: verify `{tmpdir}/_Sidebar.md` references every navigable entry.** Build the expected slug set from the `{tmpdir}` filesystem, not from docs/ or from an index file, so both ownership systems are counted as they will exist on the wiki: every `{tmpdir}/*.md` (slug = filename without `.md`), which reaches docs/-owned files and wiki-only entries alike without asking which is which.

  Excluded from the expected set: `_Sidebar.md`, `_Footer.md` — navigation infrastructure, not target entries. Strip code notation from `{tmpdir}/_Sidebar.md` with the algorithm below. From the code-stripped body, build the referenced slug set as the union of Markdown inline link targets parsed from `](<slug>)` and GitHub Wiki native link targets parsed from `[[target]]` or `[[label|target]]`; for the labeled native form, the text to the right of `|` is the target. Strip any `#section` fragment from each extracted target before resolution. STOP if `expected - referenced` is non-empty.

  The head the script rebuilt is the source's own content, so a source head missing a page still fails here; the rebuild does not answer this assertion. What keeps that from reaching release is `tests/test_wiki_sidebar_head.py` on the PR that added the page.
- **Index integrity: verify every Decision Structure entry `docs/records/Decision-Structure.md` names exists on the wiki.** Read the index from the commit reported in step 4 (`git show {source_commit}:docs/records/Decision-Structure.md`), strip code notation from it with the algorithm below, and build the expected slug set from its wiki link targets, the same extraction step 4 uses to build `wiki_only`. Exclude image embeds and decode percent-encoded slugs before matching names. STOP if any expected slug has no `{tmpdir}/<slug>.md`.

  Cross-reference integrity below does not reach these. The index writes its targets as absolute `https://{host}/{owner}/{repo}/wiki/<slug>` URLs, and that assertion skips every target containing `://`, so an index row naming a slug that was never pushed — or one a wiki-side rename left behind — resolves nowhere and nothing reads it.

  The opposite direction, a wiki entry the index does not name, is not asserted here: step 4 builds `wiki_only` from this same index, so such an entry is already in that step's `unclassified` set and the run has stopped before this assertion is reached. Do not add a second detector for it. What step 4 carries instead is the repair direction, stated there.
- **Cross-reference integrity: verify every wiki-internal markdown link target in `{tmpdir}/*.md` resolves to an existing file.** Build the resolution set:
  - existing targets = for every existing `{tmpdir}/*.md` file, both its extensionless slug and its exact filename including `.md` (`Home` and `Home.md` included). A `.md` target enters the set only when this enumeration found the corresponding Markdown file. The enumeration is one glob rather than a per-ownership set because the assertion asks only whether a target resolves to a file that exists, which does not depend on who owns it.
  - extracted targets = every `](<x>)` occurrence in the code-stripped body where `<x>` does NOT contain `://`, does NOT start with `#`, and does NOT contain `/`. Strip any `#section` fragment before resolution. Do not strip `.md`; compare the extracted notation as written against the resolution set.

  STOP if any extracted target is absent from the resolution set. Both notations are live because these bodies mirror into repository `docs/` as well, where only the `.md` form resolves.

**Code-notation stripping (the three link-reading assertions).** Link-like notation inside code, or inside an HTML comment, documents the notation or is invisible markup — it is not a real link. Skipping this step is not a rare-edge risk but a guaranteed false-positive STOP on every release, because the assertion specs themselves (this file and the wiki entry `wiki-sync-sidebar-integrity-check`) describe the pattern using that very notation. Remove notation in this order, each pass covering the whole body before the next pass starts: HTML comments, then HTML elements, then fenced code blocks, then indented code blocks, then inline code spans last.

- HTML comment: opened by `<!--`, closed by the next `-->`. If no closing `-->` exists, the comment extends to end of file.
- HTML element: `<pre>...</pre>` (block-level) or `<code>...</code>` (inline-level), matched to its closing tag case-insensitively. If an opening tag has no matching closing tag, the element extends to end of file.
- Fenced code block: an opening line containing nothing but a run of 3 or more backticks or 3 or more tildes (an optional info string may follow on the same line). The block extends to the next line that likewise contains nothing but a run of the same character with length >= the opening run. If no such line exists, the fence extends to end of file.
- Indented code block: a maximal run of consecutive lines each indented by 4 spaces or a tab, ending at the first line that is not so indented.
- Inline code span: a run of N backtick characters, closed by the next run of exactly N backticks. If no closing run of exactly N backticks exists, the opening run is not a code span and is left as literal text.

The order is load-bearing on two axes. HTML comments come before the indentation check because deleting a comment can change a line's leading whitespace and thus whether it qualifies as an indented code block. Every enclosing form comes before inline code spans so that a fence's or tag's own backtick run is not mistaken for an inline-span delimiter and does not swallow unrelated text.

</pre-sync-verification>

<new-repo-setup>

## New-repo Setup

One-shot, before the first sync.

- Seed `docs/` with `Home.md`, `_Footer.md`, and the repository's requirements and reference docs including `docs/records/Decision-Structure.md`. Add a page map when publishing nested documents.
- Push `_Sidebar.md` directly to the wiki repo; no sync step creates it. Give it a `**判断構造**` line heading the Decision Structure section, and put its navigation head in `docs/wiki/_Sidebar-head.md` so later syncs copy the head from source. Without that file the whole sidebar stays wiki-authored.

</new-repo-setup>

<sync-steps>

## Sync Steps

Read `docs/` from the commit resolved from `origin/main` in step 4. Use that commit for verification in step 5. The ref is `origin/main` and not the release tag — release is the sync's trigger, not the selector of its content — so the wiki may stand ahead of the latest release tag. A stale checkout is not detected downstream either: the Pre-sync Verification assertions below measure ownership and reference resolution, and an old body is owned exactly as a current one is.

  1. Fetch the source ref, so the `origin/main` reads below resolve to the current upstream tree: git fetch origin
     Failure = STOP and escalate. Do not continue from the caller's working tree; with the ref unresolved there is no source to mirror, and this is the only freshness-side check in the procedure.
  2. Clone the wiki repo with line-ending normalization disabled, so the working tree matches the raw blob byte-for-byte: git clone --config core.autocrlf=false https://github.com/{owner}/{repo}.wiki.git {tmpdir}
     A default clone on a Windows host applies `autocrlf=true`, checks the tree out as CRLF even when the blob is LF, and makes every docs/-owned file compare as drift — pushing pure line-ending churn. The docs/ side needs no counterpart setting: `git show` returns the blob's raw bytes and never passes through a working-tree filter.
  3. Configure identity; the clone-and-throw-away pattern inherits none, and the step 7 commit fails without it:
     git -C {tmpdir} config user.name  "{commit-author-name}"
     git -C {tmpdir} config user.email "{commit-author-email}"
  4. From the source repository, run the Li+ `scripts/wiki_sync.py` with the local Wiki clone path:
     ```
     python3 -X utf8 "{wiki_sync_script}" "{tmpdir}"
     ```
     Use the absolute path to the script in the Li+ source checkout or extraction that provides this skill. The script pins `origin/main` to one commit for all reads. It validates the map and checks names from the top-level docs, the map, the Wiki-only list, and the existing Wiki before writing. Direct and case-insensitive collisions identify both claims. A nonzero exit stops the sync. On success, use the value printed as `SOURCE_COMMIT <sha>` for `{source_commit}` in step 5.
     - Unclassified Wiki pages stop the sync with the page names and their former top-level docs history (`git log --diff-filter=AD`). A mapped page may have published under a name with no corresponding file history. If the unclassified page is a Decision Structure entry, identify its missing row in `docs/records/Decision-Structure.md` as the repair. If the human explicitly approves deletion of a named orphan, remove that page and rerun.
     - A new mapped page records its name and the SHA-256 of the bytes written in the Wiki's `.wiki-sync-ownership.tsv`. To update a recorded page, its current bytes must match its recorded digest. An existing unrecorded page requires the optional adoption SHA-256 in its row. Verify and approve the ownership transfer and calculate the digest of the existing Wiki file's raw bytes (for example, `sha256sum {tmpdir}/<name>.md` or `Get-FileHash -Algorithm SHA256` on the Wiki file). A matching adoption digest authorizes the first update and creates the record. Once recorded, use the record for further updates. A missing recorded page, missing adoption target, or mismatch stops the sync before writing. Legacy top-level pages use their existing rules.
     - Git must be able to stage mapped pages and preserve the recorded bytes. Before writing, the script rejects untracked mapped pages ignored by Git, and conversion attributes on mapped pages or the ownership record (`text`, `eol`, `filter`, `ident`, `working-tree-encoding`, `crlf`). Correct the Wiki Git configuration before retrying.
     - Commit the ownership record and any page changes together. Records for names absent from the current map are dropped after the unclassified-page check.
     - The script plans all copies and the sidebar rebuild before writing. It writes only changed pages. Carriage-return differences are ignored for flat pages and the sidebar; mapped pages use exact bytes. When a sidebar head exists on the ref, it copies that head, adds one empty line and retains the Wiki bytes from the first `**判断構造**` line onward. A missing boundary stops the run. With no head on the ref the sidebar stays Wiki-authored.
  5. Run the Pre-sync Verification assertions on the local Wiki clone. When all checks pass, go to cleanup (step 9) and report the no-op if `git -C {tmpdir} status --short --untracked-files=all` succeeds with empty output and step 4 did not report `OWNERSHIP_UPDATED`. Otherwise continue to staging, including when the only change is an approved deletion.
  6. If reported, stage the ownership record with `git -C {tmpdir} add -f -- .wiki-sync-ownership.tsv`. Stage copies and deletes with `git -C {tmpdir} add -A`.
  7. Commit: git -C {tmpdir} commit -m "sync: docs -> wiki ({release_tag})"
  8. Push: git -C {tmpdir} push
  9. Cleanup: rm -rf {tmpdir}
If push fails on permission, escalate to human. Do not skip.

</sync-steps>

<windows-case-only-rename-hazard>

## Windows Case-only Rename Hazard

On Windows hosts the wiki repo filesystem is case-insensitive, so a rename like `Installation.md` → `installation.md` cannot be applied by a single `git mv` and leaves the old case in the index. Use the two-step pattern:

    git mv Installation.md __tmp_inst.md
    git mv __tmp_inst.md installation.md

Detection: `git -C {tmpdir} status --short` shows a `D` and `??` pair on the same name with a case difference. Linux and Mac do not exhibit the hazard, but apply the two-step there as well so the procedure stays identical across hosts.

</windows-case-only-rename-hazard>
