"""Observe the Wiki sync STOP and its report for unclassified pages."""

from __future__ import annotations

import re
import subprocess
import tempfile
import unittest
from pathlib import Path

from test_wiki_sync_source_ref import (
    DOCS_MIRROR,
    SKILL,
    _git,
    _write,
    run_sync,
)


class UnclassifiedGuardBehaviourTest(unittest.TestCase):
    """Run the sync against a Git-tracked Wiki holding both kinds of orphan."""

    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.base = Path(self._tmp.name)
        self.addCleanup(self._tmp.cleanup)

        upstream = self.base / "upstream.git"
        self.clone = self.base / "clone"
        self.wiki = self.base / "wiki"
        self.wiki.mkdir()

        _git(self.base, "init", "--bare", "--initial-branch=main", str(upstream))
        _git(self.base, "clone", str(upstream), str(self.clone))
        _git(self.clone, "config", "user.name", "test")
        _git(self.clone, "config", "user.email", "test@example.invalid")

        index = "| [`entry-one`](https://github.com/o/r/wiki/entry-one) | first |\n"

        # Revision 1 — `Leftover-Rename.md` exists under docs/ here and nowhere later,
        # so the ref carries an A and a D for it: the history-present branch.
        _write(self.clone / "docs" / "Home.md", "home\n")
        _write(self.clone / "docs" / "Leftover-Rename.md", "old name\n")
        _write(self.clone / "docs" / "records" / "Decision-Structure.md", index)
        _git(self.clone, "add", "-A")
        _git(self.clone, "commit", "-m", "rev1")

        # Revision 2 — the rename lands; the old docs/ name is gone from the tree.
        _write(self.clone / "docs" / "New-Name.md", "new name\n")
        (self.clone / "docs" / "Leftover-Rename.md").unlink()
        _git(self.clone, "add", "-A")
        _git(self.clone, "commit", "-m", "rev2")
        _git(self.clone, "push", "origin", "main")
        _git(self.clone, "fetch", "origin")

        # The wiki: docs/-owned pages, a wiki-only entry the index names, and the two
        # orphans. The index itself is read from the ref and left unpublished here. `unmerged-entry.md` is the benign case — a Decision Structure entry
        # pushed to the wiki before its index row merged — and has never been a docs/
        # file, so it takes the history-absent branch.
        _write(self.wiki / "Home.md", "home\n")
        _write(self.wiki / "New-Name.md", "new name\n")
        _write(self.wiki / "_Sidebar.md", "sidebar\n")
        _write(self.wiki / "entry-one.md", "entry one body\n")
        _write(self.wiki / "Leftover-Rename.md", "old name\n")
        _write(self.wiki / "unmerged-entry.md", "entry pushed ahead of its index row\n")

        _git(self.wiki, "init", "--initial-branch=main")
        _git(self.wiki, "config", "user.name", "test")
        _git(self.wiki, "config", "user.email", "test@example.invalid")
        _git(self.wiki, "add", "-A")
        _git(self.wiki, "commit", "-m", "Wiki clone state")
        self.pages_before = sorted(p.name for p in self.wiki.glob("*.md"))

    def _run_guard(self) -> "subprocess.CompletedProcess[str]":
        return run_sync(self.clone, self.wiki)

    def _reported(self) -> dict:
        """name -> the parenthesised reading the guard printed for it."""
        run = self._run_guard()
        found = {}
        for line in run.stdout.splitlines():
            match = re.match(r"unclassified: (?P<name>\S+) \((?P<reading>.+)\)$", line)
            if match:
                found[match.group("name")] = match.group("reading")
        return found

    def test_a_non_empty_unclassified_set_exits_non_zero(self) -> None:
        run = self._run_guard()
        self.assertNotEqual(
            run.returncode,
            0,
            "the block returned success with unclassified pages standing: "
            f"stdout={run.stdout!r} stderr={run.stderr!r}",
        )

    def test_every_escalated_page_is_named(self) -> None:
        self.assertEqual(
            sorted(self._reported()), ["Leftover-Rename.md", "unmerged-entry.md"]
        )

    def test_nothing_on_the_wiki_is_deleted(self) -> None:
        self._run_guard()
        self.assertEqual(
            sorted(p.name for p in self.wiki.glob("*.md")), self.pages_before
        )

    def test_docs_history_present_and_absent_are_told_apart(self) -> None:
        reported = self._reported()
        self.assertIn("history present", reported["Leftover-Rename.md"])
        self.assertIn("no docs/ history", reported["unmerged-entry.md"])

    def test_detects_an_unknown_wiki_case_alias_present_only_in_the_index(self) -> None:
        name = "Leftover-Rename.md"
        alias = "leftover-rename.md"
        blob = subprocess.check_output(
            ("git", "rev-parse", f"HEAD:{name}"), cwd=self.wiki, text=True
        ).strip()
        _git(self.wiki, "-c", "core.ignorecase=false", "update-index", "--add",
             "--cacheinfo", f"100644,{blob},{alias}")
        _write(self.wiki / "Home.md", "before sync\n")
        before = {path.name: path.read_bytes() for path in self.wiki.glob("*.md")}
        self.assertNotIn(alias, before)

        run = self._run_guard()
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("Wiki page collision", run.stderr)
        self.assertIn(name, run.stderr)
        self.assertIn(alias, run.stderr)
        self.assertEqual(before, {path.name: path.read_bytes() for path in self.wiki.glob("*.md")})

    def test_reports_name_the_index_row_as_the_repair_for_decision_entries(self) -> None:
        reported = self._reported()
        for name in ("Leftover-Rename.md", "unmerged-entry.md"):
            self.assertIn(
                "for a Decision Structure entry, repair its missing row in docs/records/Decision-Structure.md",
                reported[name],
            )

    def test_an_unstaged_orphan_removal_passes_and_remains_a_pending_delete(self) -> None:
        (self.wiki / "Leftover-Rename.md").unlink()
        (self.wiki / "unmerged-entry.md").unlink()
        run = self._run_guard()
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertIn("No page copies", run.stdout)
        status = subprocess.check_output(
            ("git", "status", "--short"), cwd=self.wiki, text=True
        ).splitlines()
        self.assertEqual(status, [" D Leftover-Rename.md", " D unmerged-entry.md"])


class GuardSpecTextTest(unittest.TestCase):
    """The two literals around the guard, on both surfaces."""

    def setUp(self) -> None:
        self.skill = SKILL.read_text(encoding="utf-8")
        self.steps = self.skill[self.skill.index("## Sync Steps") :]
        mirror = DOCS_MIRROR.read_text(encoding="utf-8")
        section = mirror[mirror.index("#### リリース後の Wiki 同期") :]
        self.mirror = section[: section.index("**Windows 固有")]

    def test_mirrors_document_the_stop(self) -> None:
        self.assertIn("Unclassified Wiki pages stop the sync", self.steps)
        self.assertIn("非ゼロ終了", self.mirror)
        self.assertIn("--diff-filter=AD", self.mirror)


    def test_no_op_requires_verification_and_clean_git_status(self) -> None:
        english = self.steps.split("  5. ", 1)[1].split("  6. ", 1)[0]
        self.assertLess(english.index("Pre-sync Verification"), english.index("go to cleanup"))
        self.assertIn("`git -C {tmpdir} status --short --untracked-files=all` succeeds with empty output", english)
        japanese = self.mirror.split("\n5. ", 1)[1].split("\n6. ", 1)[0]
        self.assertLess(japanese.index("push 前検証を実施"), japanese.index("手順 9 へ進み"))
        self.assertIn("git -C {tmpdir} status --short --untracked-files=all", japanese)
        self.assertIn("承認済みの削除だけが残る場合", japanese)
        self.assertIn("変更なしを報告する", japanese)


if __name__ == "__main__":
    unittest.main()
