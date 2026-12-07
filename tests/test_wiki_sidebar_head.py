"""Observe the source navigation head and preservation of the Wiki sidebar tail."""

from __future__ import annotations

import re
import runpy
import subprocess
import tempfile
import unittest
from pathlib import Path

from test_wiki_sync_source_ref import (
    PAGE_MAP,
    ROOT,
    SYNC,
    _git,
    _write,
    run_sync,
)


DOCS = ROOT / "docs"
HEAD = DOCS / "wiki" / "_Sidebar-head.md"
NOT_IN_HEAD = {"_Footer", "Decision-Structure"}
MARKDOWN_LINK = re.compile(r"\]\(([^)\s]+)\)")
NATIVE_LINK = re.compile(r"\[\[([^\]]+)\]\]")


BOUNDARY = "**判断構造**"
strip_code_notation = runpy.run_path(str(SYNC))["strip_code_notation"]


def link_targets(text: str) -> set[str]:
    text = strip_code_notation(text)
    targets = set(MARKDOWN_LINK.findall(text))
    for inner in NATIVE_LINK.findall(text):
        targets.add(inner.split("|", 1)[-1])
    return {target.split("#", 1)[0] for target in targets}


class SidebarLinkTargetsTest(unittest.TestCase):
    def test_hidden_links_do_not_satisfy_sidebar_coverage(self) -> None:
        head = (
            "<!-- [Mapped](Mapped) -->\n"
            "```markdown\n[[Archived]]\n```\n"
            "- [Home](Home#intro)\n"
            "- [[Guide label|Guide#installation]]\n"
        )
        self.assertEqual(link_targets(head), {"Home", "Guide"})


class HeadSourceTest(unittest.TestCase):
    """The head source links the published navigation pages."""

    def setUp(self) -> None:
        self.assertTrue(HEAD.exists(), f"{HEAD.relative_to(ROOT)} is missing")
        self.text = HEAD.read_text(encoding="utf-8")
        self.pages = {path.stem for path in DOCS.glob("*.md")}
        page_map = ROOT / PAGE_MAP
        if page_map.exists():
            for row in page_map.read_text(encoding="utf-8").splitlines():
                if row.strip() and not row.startswith("#"):
                    _, slug, *_ = row.split("\t")
                    self.pages.add(slug)

    def test_every_published_page_is_in_the_head(self) -> None:
        missing = sorted(self.pages - NOT_IN_HEAD - link_targets(self.text))
        self.assertEqual(
            missing,
            [],
            "published pages absent from docs/wiki/_Sidebar-head.md "
            "(skills/operations-on-wiki-sync/SKILL.md Ownership Boundary, _Sidebar.md)",
        )

    def test_every_head_target_is_a_published_page(self) -> None:
        stray = sorted(link_targets(self.text) - self.pages)
        self.assertEqual(
            stray,
            [],
            "docs/wiki/_Sidebar-head.md links targets that are not published pages "
            "(skills/operations-on-wiki-sync/SKILL.md Ownership Boundary, _Sidebar.md)",
        )

    def test_the_head_does_not_carry_the_boundary_line(self) -> None:
        self.assertNotIn(
            BOUNDARY,
            [line.rstrip("\r") for line in self.text.splitlines()],
            "the rebuild would locate the wiki-authored part inside the copied head",
        )

    def test_the_head_ends_with_one_newline(self) -> None:
        """The rebuild adds one empty line; a missing newline would glue the heading to the last item."""
        self.assertTrue(self.text.endswith("\n"))
        self.assertFalse(self.text.endswith("\n\n"))


class SidebarRebuildBehaviourTest(unittest.TestCase):
    """Run the sync command against a synthetic repository and Wiki."""

    HEAD_V2 = "- [Home](Home)\n\n**Reference**\n\n- [A. Doc](A.-Doc)\n- [B. New](B.-New)\n"
    WIKI_HEAD = "- [Home](Home)\n\n**Reference**\n\n- [A. Doc](A.-Doc)\n"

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
        pages = {
            "Home.md": "home\n",
            "A.-Doc.md": "a\n",
            "B.-New.md": "b\n",
        }
        for name, body in pages.items():
            _write(self.clone / "docs" / name, body)
            _write(self.wiki / name, body)
        _write(self.clone / "docs" / "records" / "Decision-Structure.md", index)
        _write(self.clone / "docs" / "wiki" / "pages.tsv", "docs/records/Decision-Structure.md\tDecision-Structure\n")
        _write(self.clone / "docs" / "wiki" / "_Sidebar-head.md", self.HEAD_V2)
        _git(self.clone, "add", "-A")
        _git(self.clone, "commit", "-m", "rev1")
        _git(self.clone, "push", "origin", "main")
        _git(self.clone, "fetch", "origin")

        self.tail = (
            f"{BOUNDARY}\n\n"
            "- [Decision Structure](Decision-Structure)\n"
            "- [entry one](entry-one)\n"
        )
        _write(self.wiki / "entry-one.md", "entry one body\n")
        _write(self.wiki / "_Sidebar.md", f"{self.WIKI_HEAD}\n{self.tail}")

    def _run(self) -> "subprocess.CompletedProcess[str]":
        return run_sync(self.clone, self.wiki)

    def _sidebar(self) -> str:
        return (self.wiki / "_Sidebar.md").read_bytes().decode("utf-8")

    def test_the_head_is_copied_and_the_section_is_kept(self) -> None:
        run = self._run()
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertEqual(self._sidebar(), f"{self.HEAD_V2}\n{self.tail}")

    def test_a_second_run_writes_nothing(self) -> None:
        self._run()
        after_first = (self.wiki / "_Sidebar.md").stat().st_mtime_ns
        run = self._run()
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertEqual(self._sidebar(), f"{self.HEAD_V2}\n{self.tail}")
        self.assertEqual((self.wiki / "_Sidebar.md").stat().st_mtime_ns, after_first)

    def test_a_missing_boundary_stops_with_the_sidebar_untouched(self) -> None:
        before = "- [Home](Home)\n- [entry one](entry-one)\n"
        _write(self.wiki / "_Sidebar.md", before)
        run = self._run()
        self.assertNotEqual(run.returncode, 0, "the rebuild ran with no located section")
        self.assertIn("sidebar:", run.stderr)
        self.assertEqual(self._sidebar(), before)

    def test_a_ref_without_the_head_leaves_the_sidebar_alone(self) -> None:
        (self.clone / "docs" / "wiki" / "_Sidebar-head.md").unlink()
        _git(self.clone, "add", "-A")
        _git(self.clone, "commit", "-m", "rev2")
        _git(self.clone, "push", "origin", "main")
        _git(self.clone, "fetch", "origin")
        before = self._sidebar()
        run = self._run()
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertEqual(self._sidebar(), before)


if __name__ == "__main__":
    unittest.main()
