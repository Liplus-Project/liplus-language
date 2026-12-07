"""Observe the local Wiki sync against a stale checkout and nested page mappings."""

from __future__ import annotations

import hashlib
import re
import shutil
import subprocess
import tempfile
import sys
from urllib.parse import quote, urlsplit
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SKILL = ROOT / "skills" / "operations-on-wiki-sync" / "SKILL.md"
DOCS_MIRROR = ROOT / "docs" / "4.-Operations.md"
SOURCE_REF = "origin/main"


SYNC = ROOT / "scripts" / "wiki_sync.py"
PAGE_MAP = "docs/wiki/pages.tsv"
OWNERSHIP_FILE = ".wiki-sync-ownership.tsv"
DECISION_INDEX = "docs/records/Decision-Structure.md"
REV1_INDEX = "| [`entry-one`](https://github.com/o/r/wiki/entry-one) | first |\n"


def run_sync(source: Path, wiki: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        (sys.executable, "-X", "utf8", str(SYNC), str(wiki)),
        cwd=source,
        capture_output=True,
        text=True,
        encoding="utf-8",
    )


def _git(cwd: Path, *args: str) -> None:
    subprocess.run(
        ("git", *args),
        cwd=cwd,
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
    )


def _write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")


class SourceRefBehaviourTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        if shutil.which("git") is None:
            raise unittest.SkipTest("git is required")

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

        # Revision 1 — what the stale working tree will hold.
        _write(self.clone / "docs" / "Home.md", "home v1\n")
        _write(self.clone / "docs" / "Retired.md", "retired page\n")
        _write(self.clone / DECISION_INDEX, REV1_INDEX)
        _git(self.clone, "add", "-A")
        _git(self.clone, "commit", "-m", "rev1")
        _git(self.clone, "push", "origin", "main")
        self.rev1 = subprocess.run(
            ("git", "rev-parse", "HEAD"),
            cwd=self.clone,
            check=True,
            capture_output=True,
            text=True,
        ).stdout.strip()

        # Revision 2 — merged upstream, never checked out here.
        _write(self.clone / "docs" / "Home.md", "home v2\n")
        _write(self.clone / "docs" / "Added.md", "added upstream\n")
        (self.clone / "docs" / "Retired.md").unlink()
        _write(
            self.clone / DECISION_INDEX,
            REV1_INDEX + "| [`entry-two`](https://github.com/o/r/wiki/entry-two) | second |\n",
        )
        _git(self.clone, "add", "-A")
        _git(self.clone, "commit", "-m", "rev2")
        _git(self.clone, "push", "origin", "main")

        # The observed state: detached HEAD, behind origin/main, working tree clean.
        _git(self.clone, "checkout", "--detach", self.rev1)

        # The wiki side mirrors revision 1, plus its wiki-only pages. The index is
        # read from the ref; it reaches the wiki only where a test maps it.
        _write(self.wiki / "Home.md", "home v1\n")
        _write(self.wiki / "Retired.md", "retired page\n")
        _write(self.wiki / "_Sidebar.md", "sidebar\n")
        _write(self.wiki / "entry-one.md", "entry one body\n")
        _write(self.wiki / "entry-two.md", "entry two body\n")

    def _run_sync(self) -> tuple[int, list[str], list[str]]:
        run = run_sync(self.clone, self.wiki)
        to_copy = [
            line.split(" ", 1)[1]
            for line in run.stdout.splitlines()
            if line.startswith("TO_COPY ")
        ]
        unclassified = [
            line.split(" ", 1)[1].split(" (", 1)[0]
            for line in run.stdout.splitlines()
            if line.startswith("unclassified: ")
        ]
        return run.returncode, to_copy, unclassified

    def _withdraw_the_orphan(self) -> None:
        """Take `Retired.md` off the wiki so the run reaches the copy side.

        One fixture serves both halves. `Retired.md` is upstream-removed, so it is
        exactly what the step-4 guard stops on; the assertions about where a copied
        byte came from need the run to continue past step 4, and withdrawing the
        page is the fixture change that lets it.
        """
        (self.wiki / "Retired.md").unlink()

    def test_the_working_tree_really_is_stale(self) -> None:
        """Without this, every assertion below could pass on a current tree."""
        self.assertEqual(
            (self.clone / "docs" / "Home.md").read_text(encoding="utf-8"), "home v1\n"
        )
        self.assertFalse((self.clone / "docs" / "Added.md").exists())
        self.assertTrue((self.clone / "docs" / "Retired.md").exists())
        head = subprocess.run(
            ("git", "symbolic-ref", "-q", "HEAD"),
            cwd=self.clone,
            capture_output=True,
            text=True,
        )
        self.assertNotEqual(head.returncode, 0, "HEAD is expected to be detached")

    def test_content_is_mirrored_from_the_ref_not_the_stale_tree(self) -> None:
        self._withdraw_the_orphan()
        code, to_copy, _ = self._run_sync()
        self.assertEqual(code, 0)
        self.assertIn("Home.md", to_copy)
        self.assertFalse((self.wiki / OWNERSHIP_FILE).exists())
        self.assertEqual(
            (self.wiki / "Home.md").read_text(encoding="utf-8"),
            "home v2\n",
            "the wiki was written from the working tree, rolling the page back",
        )

    def test_enumeration_comes_from_the_ref(self) -> None:
        code, _, unclassified = self._run_sync()
        self.assertNotEqual(code, 0, "the guard let the upstream-removed page through")
        self.assertIn(
            "Retired.md",
            unclassified,
            "a page removed upstream must reach the human, not stay docs/-owned",
        )
        self._withdraw_the_orphan()
        _, to_copy, _ = self._run_sync()
        self.assertIn(
            "Added.md",
            to_copy,
            "a page added upstream was missed because the tree has never seen it",
        )

    def test_the_decision_structure_index_is_read_from_the_ref(self) -> None:
        _, _, unclassified = self._run_sync()
        self.assertNotIn(
            "entry-two.md",
            unclassified,
            "the wiki-only list was built from the stale index",
        )
        self.assertNotIn("entry-one.md", unclassified)
        self.assertNotIn("_Sidebar.md", unclassified)


    def test_reported_commit_can_verify_the_index_after_the_ref_advances(self) -> None:
        self._withdraw_the_orphan()
        self._publish({PAGE_MAP: f"{DECISION_INDEX}\tDecision-Structure\n"})
        run = run_sync(self.clone, self.wiki)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        source_commit = next(
            line.split()[1] for line in run.stdout.splitlines() if line.startswith("SOURCE_COMMIT ")
        )
        index = DECISION_INDEX
        self._publish({index: "# Updated index\n"})
        wiki_index = (self.wiki / "Decision-Structure.md").read_bytes()
        pinned_index = subprocess.check_output(
            ("git", "show", f"{source_commit}:{index}"), cwd=self.clone
        )
        current_index = subprocess.check_output(
            ("git", "show", f"{SOURCE_REF}:{index}"), cwd=self.clone
        )
        self.assertEqual(wiki_index, pinned_index)
        self.assertNotEqual(wiki_index, current_index)
        self.assertIn(b"/wiki/entry-two", pinned_index)

    def _publish(self, files: dict[str, str], removed: tuple[str, ...] = ()) -> None:
        _git(self.clone, "checkout", "main")
        for path in removed:
            (self.clone / path).unlink()
        for path, content in files.items():
            _write(self.clone / path, content)
        _git(self.clone, "add", "-A")
        _git(self.clone, "commit", "-m", "update source ref")
        _git(self.clone, "push", "origin", "main")
        _git(self.clone, "checkout", "--detach", self.rev1)

    def _wiki_bytes(self) -> dict[str, bytes]:
        return {path.name: path.read_bytes() for path in self.wiki.iterdir() if path.is_file()}

    def test_f5_pages_and_links_resolve_in_a_local_wiki(self) -> None:
        self._withdraw_the_orphan()
        repo = "https://github.com/example/webhook"
        target = "mcp-server/server/index.js"
        files = {
            target: "// fixture\n",
            "docs/requirements/unlisted.md": "Private draft\n",
        }
        rows = []
        legacy_paths = []
        for suffix, title in (("", "Channel notification"), (".ja", "チャンネル通知")):
            source = f"docs/requirements/channel-notification{suffix}.md"
            slug = f"F5-channel-notification{suffix}"
            index = f"0-requirements{suffix}.md"
            adoption = hashlib.sha256(b"Previously published at this URL\n").hexdigest()
            rows.append(f"{source}\t{slug}\t{adoption}\n")
            files[source] = f"# {title}\n\n[Bridge]({repo}/blob/main/{target})\n"
            files[f"docs/{index}"] = f"### F5\n\n[Requirements]({repo}/wiki/{slug})\n"
            _write(self.wiki / index, "### F5\n\nPrevious requirements\n")
            legacy = f"docs/{slug}.md"
            legacy_paths.append(legacy)
            self._publish({legacy: "Previously published at this URL\n"})
            _write(self.wiki / f"{slug}.md", "Previously published at this URL\n")

        head = "".join(f"- [{slug}]({slug})\n" for slug in (
            "Home", "Added", "0-requirements", "0-requirements.ja",
            "F5-channel-notification", "F5-channel-notification.ja",
        ))
        files["docs/wiki/_Sidebar-head.md"] = head
        files[PAGE_MAP] = "".join(rows) + f"{DECISION_INDEX}\tDecision-Structure\n"
        tail = "**判断構造**\n- [Index](Decision-Structure)\n- [One](entry-one)\n- [Two](entry-two)\n"
        _write(self.wiki / "_Sidebar.md", tail)
        self._publish(files, tuple(legacy_paths))

        run = run_sync(self.clone, self.wiki)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertFalse((self.wiki / "unlisted.md").exists())
        self.assertIn("OWNERSHIP_UPDATED", run.stdout)
        for suffix in ("", ".ja"):
            index = (self.wiki / f"0-requirements{suffix}.md").read_text(encoding="utf-8")
            link = re.search(r"\]\(([^)]+)\)", index).group(1)
            self.assertEqual(link, f"{repo}/wiki/F5-channel-notification{suffix}")
            slug = urlsplit(link).path.rsplit("/", 1)[1]
            page = (self.wiki / f"{slug}.md").read_text(encoding="utf-8")
            self.assertEqual(page, files[f"docs/requirements/channel-notification{suffix}.md"])
            link = re.search(r"\]\(([^)]+)\)", page).group(1)
            self.assertEqual(link, f"{repo}/blob/main/{target}")
            repo_path = urlsplit(link).path.split("/blob/main/", 1)[1]
            _git(self.clone, "cat-file", "-e", f"{SOURCE_REF}:{repo_path}")
        sidebar = (self.wiki / "_Sidebar.md").read_text(encoding="utf-8")
        self.assertEqual(sidebar, f"{head}\n{tail}")
        for slug in re.findall(r"\]\(([^)]+)\)", sidebar):
            self.assertTrue((self.wiki / f"{slug}.md").is_file(), slug)

    def test_map_errors_leave_the_wiki_unchanged(self) -> None:
        self._withdraw_the_orphan()
        source = "docs/requirements/page.md"
        other = "docs/guides/other.md"
        cases = (
            (f"{source}\tHOME\n", "docs/Home.md", source),
            (f"{source}\tPage\n{other}\tpage\n", source, other),
            (f"{source}\tEntry-Two\n", DECISION_INDEX, source),
            (f"{source}\t_SIDEBAR\n", "Wiki sidebar", source),
            ("docs/requirements/missing.md\tMissing\n", "invalid or missing", "missing.md"),
            ("docs/requirements/../Home.md\tNested\n", "invalid or missing", "../Home.md"),
            ("code/README.md\tOutside\n", "invalid or missing", "code/README.md"),
            ("docs/wiki/_Sidebar-head.md\tHead\n", "invalid or missing", "_Sidebar-head.md"),
            ("docs/Home.md\tRenamed\n", "invalid or missing", "docs/Home.md"),
            (f"{source}\tGuide.md\n", "invalid Wiki slug", "Guide.md"),
            (f"{source}\tGuide.MD\n", "invalid Wiki slug", "Guide.MD"),
            (f"{source}\tGuide\tinvalid\n", "invalid adoption SHA-256", PAGE_MAP),
        )
        before = self._wiki_bytes()
        for row, first, second in cases:
            with self.subTest(row=row):
                self._publish({
                    source: "nested body\n",
                    other: "other body\n",
                    "code/README.md": "outside body\n",
                    "docs/wiki/_Sidebar-head.md": "sidebar head\n",
                    PAGE_MAP: row,
                })
                run = run_sync(self.clone, self.wiki)
                self.assertNotEqual(run.returncode, 0)
                self.assertIn(first, run.stderr)
                self.assertIn(second, run.stderr)
                self.assertEqual(before, self._wiki_bytes())

    def test_a_long_mapped_filename_stops_before_any_writes(self) -> None:
        self._withdraw_the_orphan()
        source = "docs/requirements/page.md"
        before = self._wiki_bytes()
        for slug in ("A" * 253, "日" * 85):
            with self.subTest(first_character=slug[0]):
                self._publish({
                    source: "nested body\n",
                    PAGE_MAP: f"{source}\tValid\n{source}\t{slug}\n",
                })
                run = run_sync(self.clone, self.wiki)
                self.assertNotEqual(run.returncode, 0)
                self.assertIn(f"{PAGE_MAP}:2", run.stderr)
                self.assertIn("Wiki filename exceeds 255", run.stderr)
                self.assertIn(f"{slug}.md", run.stderr)
                self.assertEqual(before, self._wiki_bytes())

    def test_a_map_cannot_take_over_an_unknown_existing_page(self) -> None:
        self._withdraw_the_orphan()
        _write(self.wiki / "Published.md", "independent Wiki content\n")
        self._publish({
            "docs/requirements/page.md": "nested body\n",
            PAGE_MAP: "docs/requirements/page.md\tPublished\n",
        })
        before = self._wiki_bytes()
        run = run_sync(self.clone, self.wiki)
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("ownership conflict", run.stderr)
        self.assertIn("Published.md", run.stderr)
        self.assertIn("docs/requirements/page.md", run.stderr)
        self.assertEqual(before, self._wiki_bytes())

    def test_an_identical_wiki_body_still_requires_explicit_adoption(self) -> None:
        self._withdraw_the_orphan()
        source = "docs/requirements/page.md"
        _write(self.wiki / "Published.md", "same body\n")
        self._publish({source: "same body\n", PAGE_MAP: f"{source}\tPublished\n"})
        before = self._wiki_bytes()

        run = run_sync(self.clone, self.wiki)
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("requires explicit SHA-256 adoption", run.stderr)
        self.assertEqual(before, self._wiki_bytes())

    def test_adoption_checks_the_destination_and_then_records_ownership(self) -> None:
        self._withdraw_the_orphan()
        source = "docs/requirements/page.md"
        _write(self.wiki / "Published.md", "Wiki body\n")
        self._publish({source: "first published body\n", PAGE_MAP: f"{source}\tPublished\t{'0' * 64}\n"})
        before = self._wiki_bytes()

        wrong = run_sync(self.clone, self.wiki)
        self.assertNotEqual(wrong.returncode, 0)
        self.assertIn("adoption SHA-256 does not match", wrong.stderr)
        self.assertEqual(before, self._wiki_bytes())

        digest = hashlib.sha256(b"Wiki body\n").hexdigest()
        self._publish({PAGE_MAP: f"{source}\tPublished\t{digest}\n"})
        adopted = run_sync(self.clone, self.wiki)
        self.assertEqual(adopted.returncode, 0, adopted.stderr)

        self._publish({source: "updated published body\n"})
        updated = run_sync(self.clone, self.wiki)
        self.assertEqual(updated.returncode, 0, updated.stderr)
        self.assertEqual((self.wiki / "Published.md").read_bytes(), b"updated published body\n")
        recorded = hashlib.sha256(b"updated published body\n").hexdigest()
        self.assertEqual((self.wiki / OWNERSHIP_FILE).read_bytes(), f"Published.md\t{recorded}\n".encode())

    def test_a_recorded_page_with_independent_changes_stops_even_if_source_matches(self) -> None:
        self._withdraw_the_orphan()
        source = "docs/requirements/page.md"
        self._publish({source: "initial body\n", PAGE_MAP: f"{source}\tPublished\n"})
        self.assertEqual(run_sync(self.clone, self.wiki).returncode, 0)
        self._publish({source: "independent Wiki edit\n"})
        _write(self.wiki / "Published.md", "independent Wiki edit\n")
        before = self._wiki_bytes()

        run = run_sync(self.clone, self.wiki)
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("changed since the recorded sync", run.stderr)
        self.assertEqual(before, self._wiki_bytes())

    def test_git_rules_block_incomplete_or_transformed_publication(self) -> None:
        self._withdraw_the_orphan()
        _git(self.wiki, "init", "--initial-branch=main")
        source = "docs/requirements/page.md"
        self._publish({source: "new body\n", PAGE_MAP: f"{source}\tPublished\n"})
        cases = (
            (".gitignore", "Published.md\n", "Mapped Wiki pages ignored by Git", "Published.md"),
            (".gitattributes", "*.md text eol=crlf\n", "Wiki byte conversion configured", "Published.md"),
            (".gitattributes", f"{OWNERSHIP_FILE} ident\n", "Wiki byte conversion configured", OWNERSHIP_FILE),
        )
        for filename, rule, message, name in cases:
            with self.subTest(rule=rule):
                config = self.wiki / filename
                _write(config, rule)
                before = self._wiki_bytes()
                run = run_sync(self.clone, self.wiki)
                self.assertNotEqual(run.returncode, 0)
                self.assertIn(message, run.stderr)
                self.assertIn(name, run.stderr)
                self.assertEqual(before, self._wiki_bytes())
                config.unlink()

    def test_a_mapped_page_can_be_updated_from_a_fresh_wiki_clone(self) -> None:
        self._withdraw_the_orphan()
        source = "docs/requirements/page.md"
        self._publish({source: "first body\n", PAGE_MAP: f"{source}\tPublished\n"})
        _git(self.wiki, "init", "--initial-branch=main")
        _git(self.wiki, "config", "user.name", "test")
        _git(self.wiki, "config", "user.email", "test@example.invalid")
        first_run = run_sync(self.clone, self.wiki)
        self.assertEqual(first_run.returncode, 0, first_run.stderr)
        _git(self.wiki, "add", "-A")
        _git(self.wiki, "commit", "-m", "Mirror page and ownership record")

        self._publish({source: "new body\n"})
        fresh_wiki = self.base / "fresh-wiki"
        _git(self.base, "clone", "--config", "core.autocrlf=false", str(self.wiki), str(fresh_wiki))
        second_run = run_sync(self.clone, fresh_wiki)
        self.assertEqual(second_run.returncode, 0, second_run.stderr)
        self.assertEqual((fresh_wiki / "Published.md").read_bytes(), b"new body\n")

    def test_a_mapped_page_keeps_its_wiki_name_after_a_nested_move(self) -> None:
        self._withdraw_the_orphan()
        original = "docs/guides/guide.md"
        destination = "docs/requirements/guide.md"
        self._publish({original: "initial body\n", PAGE_MAP: f"{original}\tGuide\n"})
        self._publish({original: "previously synced body\n"})
        first = run_sync(self.clone, self.wiki)
        self.assertEqual(first.returncode, 0, first.stdout + first.stderr)
        self._publish({original: "intermediate body before the move\n"})
        self._publish(
            {destination: "updated body\n", PAGE_MAP: f"{destination}\tGuide\n"},
            (original,),
        )

        second = run_sync(self.clone, self.wiki)
        self.assertEqual(second.returncode, 0, second.stdout + second.stderr)
        self.assertEqual((self.wiki / "Guide.md").read_bytes(), b"updated body\n")

    def test_a_previous_mapped_path_cannot_claim_content_written_after_the_move(self) -> None:
        self._withdraw_the_orphan()
        original = "docs/guides/guide.md"
        destination = "docs/requirements/guide.md"
        self._publish({original: "old body\n", PAGE_MAP: f"{original}\tGuide\n"})
        self._publish({
            original: "unrelated Wiki body\n",
            destination: "new body\n",
            PAGE_MAP: f"{destination}\tGuide\n",
        })
        _write(self.wiki / "Guide.md", "unrelated Wiki body\n")
        before = self._wiki_bytes()

        run = run_sync(self.clone, self.wiki)
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("ownership conflict", run.stderr)
        self.assertEqual(before, self._wiki_bytes())

    def test_a_previous_map_collision_cannot_prove_ownership(self) -> None:
        self._withdraw_the_orphan()
        original = "docs/guides/guide.md"
        destination = "docs/requirements/guide.md"
        index = self._decision_index()
        self._publish({
            original: "Wiki-owned body\n",
            PAGE_MAP: f"{original}\tGuide\n",
            DECISION_INDEX: index + "[Guide](https://github.com/o/r/wiki/Guide)\n",
        })
        _write(self.wiki / "Guide.md", "Wiki-owned body\n")
        first = run_sync(self.clone, self.wiki)
        self.assertNotEqual(first.returncode, 0)
        self.assertIn("Wiki page collision", first.stderr)

        self._publish(
            {
                destination: "new body\n",
                PAGE_MAP: f"{destination}\tGuide\n",
                DECISION_INDEX: index,
            },
            (original,),
        )
        before = self._wiki_bytes()
        second = run_sync(self.clone, self.wiki)
        self.assertNotEqual(second.returncode, 0)
        self.assertIn("ownership conflict", second.stderr)
        self.assertIn("Guide.md", second.stderr)
        self.assertEqual(before, self._wiki_bytes())

    def test_an_index_collision_cannot_prove_ownership_at_the_same_source_path(self) -> None:
        self._withdraw_the_orphan()
        original = "docs/guides/guide.md"
        index = self._decision_index()
        self._publish({
            original: "Wiki-owned body\n",
            PAGE_MAP: f"{original}\tGuide\n",
            DECISION_INDEX: index + "[Guide](https://github.com/o/r/wiki/Guide)\n",
        })
        _write(self.wiki / "Guide.md", "Wiki-owned body\n")
        first = run_sync(self.clone, self.wiki)
        self.assertNotEqual(first.returncode, 0)
        self.assertIn("Wiki page collision", first.stderr)

        self._publish(
            {
                original: "new body\n",
                DECISION_INDEX: index,
            },
        )
        before = self._wiki_bytes()
        second = run_sync(self.clone, self.wiki)
        self.assertNotEqual(second.returncode, 0)
        self.assertIn("ownership conflict", second.stderr)
        self.assertIn("Guide.md", second.stderr)
        self.assertEqual(before, self._wiki_bytes())

    def test_the_index_preserves_unicode_wiki_entries(self) -> None:
        self._withdraw_the_orphan()
        slugs = ("ガイド", "資料")
        targets = (slugs[0], quote(slugs[1]))
        links = "".join(f"[Entry](https://github.com/o/r/wiki/{target})\n" for target in targets)
        self._publish({DECISION_INDEX: self._decision_index() + links})
        for slug in slugs:
            _write(self.wiki / f"{slug}.md", "Wiki-owned body\n")

        run = run_sync(self.clone, self.wiki)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        for slug in slugs:
            self.assertEqual((self.wiki / f"{slug}.md").read_bytes(), b"Wiki-owned body\n")

    def test_a_unicode_index_entry_collides_with_the_map_before_copying(self) -> None:
        self._withdraw_the_orphan()
        source = "docs/requirements/page.md"
        slug = "ガイド"
        index = self._decision_index()
        before = self._wiki_bytes()
        for target in (slug, quote(slug)):
            with self.subTest(target=target):
                self._publish({
                    DECISION_INDEX: index + f"[Entry](https://github.com/o/r/wiki/{target})\n",
                    source: "nested body\n",
                    PAGE_MAP: f"{source}\t{slug}\n",
                })
                run = run_sync(self.clone, self.wiki)
                self.assertNotEqual(run.returncode, 0)
                self.assertIn("Wiki page collision", run.stderr)
                self.assertIn(DECISION_INDEX, run.stderr)
                self.assertIn(source, run.stderr)
                self.assertIn(slug, run.stderr)
                self.assertEqual(before, self._wiki_bytes())

    def _decision_index(self) -> str:
        return REV1_INDEX + "[Two](https://github.com/o/r/wiki/entry-two)\n"

    def test_index_image_embeds_do_not_claim_wiki_names(self) -> None:
        self._withdraw_the_orphan()
        source = "docs/requirements/guide.md"
        index = self._decision_index() + (
            "![Guide](https://github.com/o/r/wiki/Guide)\n"
            "[![Thumbnail](https://example.invalid/thumb.png)](https://github.com/o/r/wiki/Illustrated)\n"
        )
        self._publish({
            DECISION_INDEX: index,
            source: "Guide body\n",
            PAGE_MAP: f"{source}\tGuide\n",
        })
        _write(self.wiki / "Illustrated.md", "Wiki-owned body\n")

        run = run_sync(self.clone, self.wiki)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertEqual((self.wiki / "Guide.md").read_bytes(), b"Guide body\n")
        self.assertEqual((self.wiki / "Illustrated.md").read_bytes(), b"Wiki-owned body\n")

    def test_index_code_and_comments_do_not_claim_wiki_names(self) -> None:
        self._withdraw_the_orphan()
        wiki = "https://github.com/o/r/wiki"

        def link(slug: str) -> str:
            return f"[{slug}]({wiki}/{slug})"

        index = "\n".join((
            f"| [`entry-one`]({wiki}/entry-one#detail) | first |",
            f'| [entry two](<{wiki}/entry-two> "title") | second |',
            f"<!-- {link('comment')} -->",
            f"<PRE>\n{link('pre')}\n</PRE>",
            f"<code>{link('html-code')}</code>",
            f"~~~text\n{link('fenced-tilde')}\n~~~~",
            f"````md\n{link('fenced-backticks')}\n```\n{link('short-fence')}\n````",
            f"    {link('indented')}",
            f"`{link('inline-code')}`",
            f"{wiki}/bare-url",
            "",
        ))
        source = "docs/requirements/page.md"
        slugs = (
            "comment", "pre", "html-code", "fenced-tilde", "fenced-backticks",
            "short-fence", "indented", "inline-code", "bare-url",
        )
        self._publish({
            DECISION_INDEX: index,
            source: "nested body\n",
            PAGE_MAP: "".join(f"{source}\t{slug}\n" for slug in slugs),
        })

        run = run_sync(self.clone, self.wiki)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        for slug in slugs:
            self.assertEqual((self.wiki / f"{slug}.md").read_bytes(), b"nested body\n")

    def test_an_index_comment_does_not_classify_an_orphan(self) -> None:
        self._withdraw_the_orphan()
        _write(self.wiki / "orphan.md", "independent Wiki content\n")
        self._publish({
            DECISION_INDEX: REV1_INDEX
            + "| [entry two](https://github.com/o/r/wiki/entry-two) | second |\n"
            + "<!-- [orphan](https://github.com/o/r/wiki/orphan) -->\n",
        })
        before = self._wiki_bytes()
        run = run_sync(self.clone, self.wiki)
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("unclassified: orphan.md", run.stdout)
        self.assertEqual(before, self._wiki_bytes())

    def test_the_moved_index_keeps_its_wiki_page_by_adoption(self) -> None:
        # The index once published flat from docs/Decision-Structure.md; mapped from
        # its records/ path, it keeps the Decision-Structure page and its links.
        self._withdraw_the_orphan()
        _write(self.wiki / "Decision-Structure.md", REV1_INDEX)
        without_row = self._run_sync()
        self.assertNotEqual(without_row[0], 0)
        self.assertIn("Decision-Structure.md", without_row[2])

        digest = hashlib.sha256(REV1_INDEX.encode("utf-8")).hexdigest()
        self._publish({PAGE_MAP: f"{DECISION_INDEX}\tDecision-Structure\t{digest}\n"})
        run = run_sync(self.clone, self.wiki)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        published = subprocess.check_output(("git", "show", f"{SOURCE_REF}:{DECISION_INDEX}"), cwd=self.clone)
        self.assertEqual((self.wiki / "Decision-Structure.md").read_bytes(), published)
        recorded = hashlib.sha256(published).hexdigest()
        self.assertEqual(
            (self.wiki / OWNERSHIP_FILE).read_bytes(), f"Decision-Structure.md\t{recorded}\n".encode()
        )

    def test_the_repository_map_publishes_the_index_under_its_wiki_name(self) -> None:
        rows = [
            row.split("\t")[:2]
            for row in (ROOT / PAGE_MAP).read_text(encoding="utf-8").splitlines()
            if row.strip() and not row.startswith("#")
        ]
        self.assertIn([DECISION_INDEX, "Decision-Structure"], rows)
        self.assertTrue((ROOT / DECISION_INDEX).is_file())
        self.assertFalse((ROOT / "docs" / "Decision-Structure.md").exists())

    def test_existing_case_alias_stops_before_any_copy(self) -> None:
        self._withdraw_the_orphan()
        _write(self.wiki / "published.md", "existing Wiki file\n")
        self._publish({
            "docs/requirements/page.md": "nested body\n",
            PAGE_MAP: "docs/requirements/page.md\tPublished\n",
        })
        before = self._wiki_bytes()
        run = run_sync(self.clone, self.wiki)
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("'Published.md'", run.stderr)
        self.assertIn("'published.md'", run.stderr)
        self.assertEqual(before, self._wiki_bytes())


class FetchGateTest(unittest.TestCase):
    """Observe the documented order of fetch and the local write command."""

    def test_fetch_precedes_sync_and_failure_stops(self) -> None:
        steps = SKILL.read_text(encoding="utf-8").split("## Sync Steps", 1)[1]
        self.assertLess(steps.index("git fetch origin"), steps.index('python3 -X utf8 "{wiki_sync_script}"'))
        first = steps.split("  1. ", 1)[1].split("  2. ", 1)[0]
        self.assertIn("STOP", first)
        mirror = DOCS_MIRROR.read_text(encoding="utf-8").split("#### リリース後の Wiki 同期", 1)[1]
        self.assertLess(mirror.index("git fetch origin"), mirror.index('python3 -X utf8 "{wiki_sync_script}"'))


if __name__ == "__main__":
    unittest.main()
