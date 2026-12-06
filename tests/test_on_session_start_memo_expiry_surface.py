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

Issue #2292 layers a second store on the same surface: NTL tickets, read
through the NTL catalogue CLI (`ntlib list-tickets --due`, or the Windows
installer's `NTL.exe --list-tickets`). `ntlib` is a stub that answers with a
fixture catalogue, and `LOCALAPPDATA` points into the fixture, so no NTL
installed on the host is read. The ticket assertions read which ticket ids
surfaced and which state words each line carries (`DUE`, the claim owner); the
memo issue assertions above them are unchanged with tickets present or absent.
"""

from __future__ import annotations

import json
import os
import re
import shutil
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


def ticket(number: int, review_by: str | None, state: str = "active", owner: str | None = None) -> dict:
    return {
        "ticket_id": f"NTL-{number}",
        "title": f"Ticket {number}",
        "state": state,
        "review_by": review_by,
        "owner": owner,
    }


def catalogue(tickets: list[dict], remaining: int = 0) -> dict:
    """Shape of `ntlib list-tickets` output (NTL v0.5.0 `TicketBoard.list`)."""
    return {
        "database": "/fixture/knowledge.db",
        "database_source": "default",
        "next_page": 2 if remaining else None,
        "page": 1,
        "page_size": 20,
        "remaining": remaining,
        "tickets": tickets,
    }


MIXED_TICKETS = [
    ticket(1, iso(-2)),                          # past -> DUE
    ticket(2, iso(0)),                           # today -> DUE
    ticket(3, iso(-1), owner="seat-a"),          # claimed -> DUE, owner named
    ticket(4, iso(4)),                           # future -> silent (defensive)
    ticket(5, iso(-1), state="archived"),        # archived -> silent
    ticket(6, None),                             # no review_by -> not a memo
]


class MemoWorkspace(Workspace):
    def __init__(self) -> None:
        super().__init__()
        self.response = self.root / "memo-search.json"
        self.tickets = self.root / "ntl-tickets.json"
        self.ticket_args = self.root / "ntl-args.txt"
        self.localappdata = self.root / "localappdata"
        self.localappdata.mkdir()
        self._write_memo_gh_stub()
        self._write_ntlib_stub()

    def run(self, adapter: str, matcher: str = "startup", extra_env: dict[str, str] | None = None) -> str:
        env = {"LOCALAPPDATA": str(self.localappdata)}
        env.update(extra_env or {})
        return super().run(adapter, matcher, env)

    def set_tickets(self, payload: dict | str | None) -> None:
        if payload is None:
            if self.tickets.exists():
                self.tickets.unlink()
            return
        text = payload if isinstance(payload, str) else json.dumps(payload)
        self.tickets.write_text(text, encoding="utf-8")

    def remove_ntlib(self) -> None:
        for name in ("ntlib", "ntlib.cmd"):
            (self.stub_bin / name).unlink()

    def install_ntl_exe(self) -> None:
        """A stand-in for the installer's NTL.exe, answering `--list-tickets`."""
        target = self.localappdata / "Programs" / "Neuron Tickets Library" / "NTL.exe"
        target.parent.mkdir(parents=True)
        target.write_text(
            "#!/bin/sh\n"
            f'[ "$1" = --list-tickets ] && [ -f "{posix_path(self.tickets)}" ] && cat "{posix_path(self.tickets)}"\n'
            "exit 0\n",
            encoding="utf-8",
        )
        os.chmod(target, 0o755)

    def _write_ntlib_stub(self) -> None:
        stub_py = self.stub_bin / "ntlib_stub.py"
        stub_py.write_text(
            "import sys\n"
            "from pathlib import Path\n"
            f"tickets = Path({str(self.tickets)!r})\n"
            f"Path({str(self.ticket_args)!r}).write_text(chr(10).join(sys.argv[1:]), encoding='utf-8')\n"
            "if sys.argv[1:2] == ['list-tickets'] and tickets.is_file():\n"
            "    sys.stdout.write(tickets.read_text(encoding='utf-8'))\n",
            encoding="utf-8",
        )
        unix_stub = self.stub_bin / "ntlib"
        unix_stub.write_text(
            "#!/bin/sh\n"
            f'printf \'%s\\n\' "$@" > "{posix_path(self.ticket_args)}"\n'
            f'[ "$1" = list-tickets ] && [ -f "{posix_path(self.tickets)}" ] && cat "{posix_path(self.tickets)}"\n'
            "exit 0\n",
            encoding="utf-8",
        )
        os.chmod(unix_stub, 0o755)
        (self.stub_bin / "ntlib.cmd").write_text(
            f'@"{sys.executable}" "{stub_py}" %*\r\n', encoding="ascii"
        )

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


_TICKET_RE = re.compile(r"\b(NTL-\d+)\b(.*)$")


def surfaced_tickets(body: str | None) -> dict[str, str]:
    result: dict[str, str] = {}
    for line in (body or "").split("\n"):
        match = _TICKET_RE.search(line)
        if match and line.strip().startswith("-"):
            result[match.group(1)] = match.group(2)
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


class MemoTicketSurfaceTest(unittest.TestCase):
    """NTL tickets on the memo expiry surface (#2292)."""

    def new_workspace(self) -> MemoWorkspace:
        ws = MemoWorkspace()
        self.addCleanup(ws.cleanup)
        return ws

    def require_node(self, adapter: str) -> None:
        MemoExpirySurfaceTest.require_node(self, adapter)  # type: ignore[arg-type]

    def test_due_tickets_surface_beside_memo_issues(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                self.require_node(adapter)
                ws = self.new_workspace()
                ws.set_response(search_response(MIXED_ITEMS))
                ws.set_tickets(catalogue(MIXED_TICKETS))
                body = memo_section(ws.run(adapter))
                tickets = surfaced_tickets(body)
                self.assertEqual(set(tickets), {"NTL-1", "NTL-2", "NTL-3"}, body)
                for due in tickets.values():
                    self.assertIn("DUE", due, body)
                self.assertIn("seat-a", tickets["NTL-3"], body)
                self.assertNotIn("seat-a", tickets["NTL-1"], body)
                self.assertNotIn("more exist", body or "")
                self.assertEqual(
                    set(surfaced(body)), {201, 202, 204, 205, 206, 207, 209, 210}, body
                )

    def test_cli_reads_due_tickets_as_of_today(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                self.require_node(adapter)
                ws = self.new_workspace()
                ws.set_tickets(catalogue([ticket(1, iso(-1))]))
                ws.run(adapter)
                args = ws.ticket_args.read_text(encoding="utf-8").split()
                self.assertEqual(args[0], "list-tickets", args)
                self.assertIn("--due", args)
                self.assertEqual(args[args.index("--as-of") + 1], iso(0), args)

    def test_tickets_alone_surface_on_every_matcher(self) -> None:
        matchers = {
            "claude_sh": ("startup", "resume"),
            "codex_sh": ("startup", "resume"),
            "codex_ps1": ("startup", "resume"),
        }
        for adapter in ADAPTERS:
            self.require_node(adapter)
            ws = self.new_workspace()
            ws.set_response(None)
            ws.set_tickets(catalogue([ticket(7, iso(-1))]))
            for matcher in matchers[adapter]:
                with self.subTest(adapter=adapter, matcher=matcher):
                    body = memo_section(ws.run(adapter, matcher))
                    self.assertEqual(set(surfaced_tickets(body)), {"NTL-7"}, body)
                    self.assertEqual(surfaced(body), {}, body)

    def test_more_tickets_are_noted(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                self.require_node(adapter)
                ws = self.new_workspace()
                ws.set_tickets(catalogue([ticket(1, iso(-1))], remaining=3))
                self.assertIn("more exist", memo_section(ws.run(adapter)) or "")

    def test_failing_ticket_cli_leaves_memo_issues(self) -> None:
        for adapter in ADAPTERS:
            for payload in ("not json", catalogue([])):
                with self.subTest(adapter=adapter, payload=payload if isinstance(payload, str) else "empty"):
                    self.require_node(adapter)
                    ws = self.new_workspace()
                    ws.set_response(search_response(MIXED_ITEMS))
                    ws.set_tickets(payload)
                    body = memo_section(ws.run(adapter))
                    self.assertEqual(surfaced_tickets(body), {}, body)
                    self.assertIn(201, surfaced(body), body)
                    ws.set_response(None)
                    self.assertIsNone(memo_section(ws.run(adapter)))

    def test_no_ntl_installed_leaves_memo_issues(self) -> None:
        if shutil.which("ntlib"):
            self.skipTest("an ntlib on this host's PATH would be read")
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                self.require_node(adapter)
                ws = self.new_workspace()
                ws.remove_ntlib()
                ws.set_response(search_response(MIXED_ITEMS))
                body = memo_section(ws.run(adapter))
                self.assertEqual(surfaced_tickets(body), {}, body)
                self.assertEqual(
                    set(surfaced(body)), {201, 202, 204, 205, 206, 207, 209, 210}, body
                )

    def test_installer_location_is_read(self) -> None:
        if os.name == "nt":
            self.skipTest("the stand-in NTL.exe is a script; Windows runs only real executables")
        if shutil.which("ntlib"):
            self.skipTest("an ntlib on this host's PATH would be read first")
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                self.require_node(adapter)
                ws = self.new_workspace()
                ws.remove_ntlib()
                ws.install_ntl_exe()
                ws.set_tickets(catalogue([ticket(8, iso(-1))]))
                body = memo_section(ws.run(adapter))
                self.assertEqual(set(surfaced_tickets(body)), {"NTL-8"}, body)


if __name__ == "__main__":
    unittest.main()
