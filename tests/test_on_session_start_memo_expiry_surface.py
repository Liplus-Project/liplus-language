"""Behavioural coverage for the cold-start memo expiry surface.

Target = the three `adapter/*/hooks/on-session-start.*` implementations
(claude bash / codex bash / codex PowerShell). Issue #2279.

The contract is `rules/evolution/cold-start-synthesis.md` Memo Expiry Surface:
an open `memo` issue of the Li+ repository surfaces when its `review_by` date
is today or earlier, or when it carries no readable `review_by` line; a memo
labelled `blocked` or at status `In progress` surfaces with that state named.
The hook side (`docs/2.-Evolution.md` Cold-start Synthesis, hook output
contract) adds that the surface sits outside the diff-only set and is emitted
on every matcher, `resume` included.

The assertions read which issue numbers surfaced and which state words each
line carries (`DUE`, `no readable review_by`, `blocked`, `In progress`); they
do not match the banner wording or line order.

`gh` is a stub that answers the memo search with a fixture response and
returns nothing for every other call, so the run stays offline.
"""

from __future__ import annotations

import json
import os
import re
import sys
import unittest

from test_on_session_start_observation_surface import (
    ADAPTERS,
    NO_NEW_MATERIAL,
    NODE,
    Workspace,
    emitted_sections,
    iso,
    posix_path,
)


def item(number: int, body: str | None, labels=("spec", "memo"), status: str | None = None) -> dict:
    return {
        "number": number,
        "title": f"Memo {number}",
        "body": body,
        "labels": [{"name": name} for name in labels],
        "status": {"name": status} if status else None,
    }


def search_response(items: list[dict], total: int | None = None) -> dict:
    return {
        "total_count": len(items) if total is None else total,
        "incomplete_results": False,
        "items": items,
    }


MIXED_ITEMS = [
    item(201, f"review_by: {iso(-3)}\n\nobservation"),          # past -> DUE
    item(202, f"note\r\nreview_by: {iso(0)}\r\nmore"),           # today, CRLF -> DUE
    item(203, f"review_by: {iso(5)}\n"),                          # future -> silent
    item(204, "no deadline here"),                                # no line
    item(205, "review_by: 2026-02-30"),                           # not a calendar date
    item(206, f"review_by: {iso(-1)}", labels=("memo", "blocked")),
    item(207, f"review_by: {iso(-1)}", status="In progress"),
    item(208, f"review_by: {iso(-1)}", labels=("spec", "ready")),  # not memo -> ignored
    item(209, None),                                              # null body
    item(210, f" review_by: {iso(-1)}"),                          # leading space -> no line
]


class MemoWorkspace(Workspace):
    def __init__(self) -> None:
        super().__init__()
        self.response = self.root / "memo-search.json"
        self._write_memo_gh_stub()

    def set_response(self, payload: dict | None) -> None:
        if payload is None:
            if self.response.exists():
                self.response.unlink()
            return
        self.response.write_text(json.dumps(payload), encoding="utf-8")

    def _write_memo_gh_stub(self) -> None:
        stub_py = self.stub_bin / "gh_stub.py"
        stub_py.write_text(
            "import sys\n"
            "from pathlib import Path\n"
            f"response = Path({str(self.response)!r})\n"
            "args = sys.argv[1:]\n"
            "if len(args) >= 2 and args[0] == 'api' and 'label:memo' in args[1] and response.is_file():\n"
            "    sys.stdout.write(response.read_text(encoding='utf-8'))\n",
            encoding="utf-8",
        )
        unix_stub = self.stub_bin / "gh"
        unix_stub.write_text(
            "#!/bin/sh\n"
            'case "$2" in\n'
            f'  *label:memo*) [ "$1" = api ] && [ -f "{posix_path(self.response)}" ] && cat "{posix_path(self.response)}" ;;\n'
            "esac\n"
            "exit 0\n",
            encoding="utf-8",
        )
        os.chmod(unix_stub, 0o755)
        (self.stub_bin / "gh.cmd").write_text(
            f'@"{sys.executable}" "{stub_py}" %*\r\n', encoding="ascii"
        )


def memo_section(hook_output: str) -> str | None:
    for banner, body in emitted_sections(hook_output):
        if "memo" in banner.lower():
            return body
    return None


_LINE_RE = re.compile(r"#(\d+)\b(.*)$")


def surfaced(body: str | None) -> dict[int, str]:
    result: dict[int, str] = {}
    for line in (body or "").split("\n"):
        match = _LINE_RE.search(line)
        if match and line.strip().startswith("-"):
            result[int(match.group(1))] = match.group(2)
    return result


class MemoExpirySurfaceTest(unittest.TestCase):
    def new_workspace(self) -> MemoWorkspace:
        ws = MemoWorkspace()
        self.addCleanup(ws.cleanup)
        return ws

    def require_node(self, adapter: str) -> None:
        if adapter != "codex_ps1" and not NODE:
            if os.environ.get("CI"):
                raise AssertionError("node is required for the bash memo filter on CI")
            self.skipTest("node not available on this host")

    def test_due_and_undated_memos_surface(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                self.require_node(adapter)
                ws = self.new_workspace()
                ws.set_response(search_response(MIXED_ITEMS))
                body = memo_section(ws.run(adapter))
                lines = surfaced(body)
                self.assertEqual(set(lines), {201, 202, 204, 205, 206, 207, 209, 210}, body)
                for due in (201, 202, 206, 207):
                    self.assertIn("DUE", lines[due], body)
                for undated in (204, 205, 209, 210):
                    self.assertIn("no readable review_by", lines[undated], body)
                    self.assertNotIn("DUE", lines[undated], body)
                self.assertIn("blocked", lines[206], body)
                self.assertIn("In progress", lines[207], body)
                self.assertNotIn("blocked", lines[201], body)
                self.assertNotIn("more exist", body or "")

    def test_resume_carries_the_surface(self) -> None:
        resume_matchers = {
            "claude_sh": ("resume", "clear", "compact", "fork"),
            "codex_sh": ("resume", "clear", "compact"),
            "codex_ps1": ("resume", "clear", "compact"),
        }
        for adapter in ADAPTERS:
            self.require_node(adapter)
            ws = self.new_workspace()
            ws.set_response(search_response(MIXED_ITEMS))
            for matcher in resume_matchers[adapter]:
                with self.subTest(adapter=adapter, matcher=matcher):
                    self.assertIn(201, surfaced(memo_section(ws.run(adapter, matcher))))

    def test_nothing_due_is_silent(self) -> None:
        items = [item(203, f"review_by: {iso(5)}"), item(208, "x", labels=("ready",))]
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                self.require_node(adapter)
                ws = self.new_workspace()
                ws.set_response(search_response(items))
                self.assertIsNone(memo_section(ws.run(adapter)))

    def test_query_failure_is_silent(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                self.require_node(adapter)
                ws = self.new_workspace()
                ws.set_response(None)
                self.assertIsNone(memo_section(ws.run(adapter)))

    def test_scan_cap_is_noted(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                self.require_node(adapter)
                ws = self.new_workspace()
                ws.set_response(search_response(MIXED_ITEMS, total=150))
                self.assertIn("more exist", memo_section(ws.run(adapter)) or "")

    def test_outside_diff_only_set_and_suppresses_marker(self) -> None:
        """An unchanged due list is emitted again, and no marker sits beside it."""
        if not NODE:
            if os.environ.get("CI"):
                raise AssertionError("node is required for diff-only state on CI")
            self.skipTest("node not available on this host")
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.new_workspace()
                ws.write_fresh_memory_index()
                ws.set_response(search_response(MIXED_ITEMS))
                ws.run(adapter)
                second = ws.run(adapter)
                self.assertIn(201, surfaced(memo_section(second)))
                self.assertNotIn(NO_NEW_MATERIAL, second)


if __name__ == "__main__":
    unittest.main()
