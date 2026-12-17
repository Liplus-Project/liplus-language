"""Behavioural coverage for the date-driven surfaces at the first turn of a day.

Target = the three `adapter/*/hooks/on-user-prompt.*` implementations (claude
bash / codex bash / codex PowerShell) and the day record the three
`on-session-start.*` implementations write. Issue #2325.

The contract is `rules/evolution/cold-start-synthesis.md` First Turn Of The Day
Surfacing; the hook side, with the record file, its line shape and the
`LI_PLUS_DAY_BOUNDARY` default, is `docs/requirements/adapter.md` R-6.

What is observed: whether a turn ran the three date-driven surfaces, read off the
presence of the self-evolution observation section for a fixture entry that is
due, and what the record file holds afterwards. Which items a run lists is the
session-start suites' subject (`test_on_session_start_*_surface.py`); here only
cross-port agreement on one fixture is asserted.

The hooks read their own clock. Record times are written relative to the test's
clock, and the expected judgment is computed by `day_of` below from the
day-mapping R-6 fixes. A case whose boundary falls within GUARD_MINUTES of the
test's clock is skipped, since the test's and the hook's clock readings could
fall on either side of it.
"""

from __future__ import annotations

import json
import subprocess
import unittest
from datetime import datetime, timedelta

from test_on_session_start_memo_expiry_surface import (
    MemoWorkspace,
    catalogue,
    item,
    memo_section,
    search_response,
    surfaced,
    surfaced_tickets,
    ticket,
)
from test_on_session_start_observation_surface import (
    ADAPTERS,
    BASH,
    HOOK_TIMEOUT,
    PWSH,
    ROOT,
    emitted_sections,
    iso,
    observation_section,
    posix_path,
    require_runtime,
    slash_path,
)

PROMPT_HOOKS = {
    "claude_sh": ROOT / "adapter" / "claude" / "hooks" / "on-user-prompt.sh",
    "codex_sh": ROOT / "adapter" / "codex" / "hooks" / "on-user-prompt.sh",
    "codex_ps1": ROOT / "adapter" / "codex" / "hooks" / "on-user-prompt.ps1",
}

RECORD_RELATIVE = {
    "claude_sh": ".claude/state/date-surfaces-last-run.txt",
    "codex_sh": ".codex/state/date-surfaces-last-run.txt",
    "codex_ps1": ".codex/state/date-surfaces-last-run.txt",
}

BOUNDARY_KEY = "LI_PLUS_DAY_BOUNDARY"
DEFAULT_START = 7 * 60  # docs/requirements/adapter.md R-6: default 07:00
STAMP = "%Y-%m-%dT%H:%M"
GUARD_MINUTES = 3

DUE_DESCRIPTOR = "fixture-due-entry"


def day_of(moment: datetime, start: int):
    """Day of a local time under a boundary `start` minutes after midnight (R-6)."""
    return (moment - timedelta(minutes=start)).date()


def near_boundary(now: datetime, start: int) -> bool:
    minute = now.hour * 60 + now.minute
    distance = abs(minute - start)
    return min(distance, 24 * 60 - distance) <= GUARD_MINUTES


def day_start(now: datetime, start: int) -> datetime:
    """The most recent boundary instant at or before `now`."""
    candidate = now.replace(hour=start // 60, minute=start % 60, second=0, microsecond=0)
    return candidate if candidate <= now else candidate - timedelta(days=1)


class DayWorkspace(MemoWorkspace):
    def __init__(self) -> None:
        super().__init__()
        self.write(self.shared_memory, "self-evaluation_log.md", "# log\n")
        self.write(
            self.shared_memory,
            "self-evolution-observation.md",
            f"## observation: {DUE_DESCRIPTOR}\n"
            "pr: 1\n"
            f"expires: {iso(30)}\n"
            f"next_check: {iso(-1)}\n"
            "verdict_state: pending\n",
        )
        self.set_boundary(None)

    def set_boundary(self, value: str | None) -> None:
        lines = [
            "# Li+ Config",
            "LI_PLUS_REPO=https://github.com/Liplus-Project/liplus-language",
            "LI_PLUS_MODE=clone",
        ]
        if value is not None:
            lines.append(f"{BOUNDARY_KEY}={value}")
        (self.workspace / "Li+config.md").write_text("\n".join(lines) + "\n", encoding="utf-8")

    def record_file(self, adapter: str):
        return self.workspace / RECORD_RELATIVE[adapter]

    def write_record(self, adapter: str, text: str | None) -> None:
        path = self.record_file(adapter)
        if text is None:
            if path.exists():
                path.unlink()
            return
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(text.encode("utf-8"))

    def record_lines(self, adapter: str) -> dict[str, str]:
        path = self.record_file(adapter)
        if not path.exists():
            return {}
        result: dict[str, str] = {}
        for line in path.read_text(encoding="utf-8").split("\n"):
            if line:
                key, _, stamp = line.partition("\t")
                result[key] = stamp
        return result

    def run_prompt(self, adapter: str, key: str | None = None) -> str:
        """Run one on-user-prompt hook and return the context text it injects."""
        if adapter in ("claude_sh", "codex_sh") and not BASH:
            require_runtime("bash", "claude / codex shell hooks")
        if adapter == "codex_ps1" and not PWSH:
            require_runtime("pwsh", "codex PowerShell hook")
        extra = {"LOCALAPPDATA": str(self.localappdata)}
        if key is not None:
            extra["LI_PLUS_AGENT_KEY"] = key
        env = self._env_for(adapter, extra)
        payload = {"session_id": "test-session", "hook_event_name": "UserPromptSubmit", "prompt": "x"}
        hook = PROMPT_HOOKS[adapter]
        if adapter == "codex_ps1":
            payload["cwd"] = slash_path(self.workspace)
            env["CODEX_PROJECT_DIR"] = slash_path(self.workspace)
            command = [PWSH, "-NoProfile", "-NonInteractive", "-File", str(hook)]
        else:
            payload["cwd"] = posix_path(self.workspace)
            if adapter == "codex_sh":
                env["CODEX_PROJECT_DIR"] = posix_path(self.workspace)
            command = [BASH, posix_path(hook)]
        completed = subprocess.run(
            command,
            input=json.dumps(payload).encode("utf-8"),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
            timeout=HOOK_TIMEOUT,
        )
        stdout = completed.stdout.decode("utf-8", errors="replace")
        if adapter == "claude_sh":
            return stdout
        try:
            return json.loads(stdout)["hookSpecificOutput"]["additionalContext"]
        except (json.JSONDecodeError, KeyError) as error:
            raise AssertionError(
                f"{adapter} did not emit the JSON envelope: {error}\nstdout={stdout!r}\n"
                f"stderr={completed.stderr.decode('utf-8', errors='replace')!r}"
            ) from error


def ran(output: str) -> bool:
    body = observation_section(output)
    return body is not None and DUE_DESCRIPTOR in body


def unrecognized_section(output: str) -> str | None:
    for banner, body in emitted_sections(output):
        if "unrecognized" in banner.lower() and BOUNDARY_KEY in body:
            return body
    return None


class DateSurfacesTestCase(unittest.TestCase):
    def new_workspace(self) -> DayWorkspace:
        ws = DayWorkspace()
        self.addCleanup(ws.cleanup)
        return ws

    def skip_if_near(self, now: datetime, start: int) -> None:
        if near_boundary(now, start):
            self.skipTest(f"test clock {now:%H:%M} is within {GUARD_MINUTES} min of the boundary")


class BoundaryJudgmentTest(DateSurfacesTestCase):
    def test_recorded_day_decides_against_the_boundary(self) -> None:
        """Run iff the recorded time falls in an earlier day than now.

        Boundaries: the key absent (07:00), `00:00`, and one three hours after
        the test's clock, which puts the current time before that day's
        boundary. Records sit on both sides of the most recent boundary instant.
        """
        now = datetime.now()
        later = (now.hour * 60 + now.minute + 180) % (24 * 60)
        boundaries = [(None, DEFAULT_START), ("00:00", 0), (f"{later // 60:02d}:{later % 60:02d}", later)]
        for adapter in ADAPTERS:
            ws = self.new_workspace()
            for value, start in boundaries:
                if near_boundary(now, start):
                    continue
                ws.set_boundary(value)
                begun = day_start(now, start)
                records = [
                    begun,
                    begun - timedelta(minutes=1),
                    begun - timedelta(days=1),
                    now - timedelta(minutes=1),
                    now + timedelta(days=1),
                ]
                expected_values = {day_of(r, start) < day_of(now, start) for r in records}
                self.assertEqual(expected_values, {True, False}, "fixture must cover both verdicts")
                for record in records:
                    with self.subTest(adapter=adapter, boundary=value, record=record.strftime(STAMP)):
                        ws.write_record(adapter, f"default\t{record.strftime(STAMP)}\n")
                        expected = day_of(record, start) < day_of(now, start)
                        self.assertEqual(ran(ws.run_prompt(adapter)), expected)

    def test_unparseable_record_runs(self) -> None:
        now = datetime.now()
        self.skip_if_near(now, DEFAULT_START)
        for adapter in ADAPTERS:
            ws = self.new_workspace()
            for text in ("default\t2026-02-30T10:00\n", "default\tgarbage\n", "default\n",
                         "default\t" + now.strftime(STAMP) + " \n"):
                with self.subTest(adapter=adapter, record=text):
                    ws.write_record(adapter, text)
                    self.assertTrue(ran(ws.run_prompt(adapter)))
                    self.assertEqual(
                        day_of(datetime.strptime(ws.record_lines(adapter)["default"], STAMP), DEFAULT_START),
                        day_of(now, DEFAULT_START),
                        "the run rewrites the unreadable line",
                    )


class DayRunTest(DateSurfacesTestCase):
    def test_first_turn_of_a_new_day_runs_and_records_once(self) -> None:
        now = datetime.now()
        self.skip_if_near(now, DEFAULT_START)
        previous = day_start(now, DEFAULT_START) - timedelta(minutes=1)
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.new_workspace()
                ws.write_record(adapter, f"default\t{previous.strftime(STAMP)}\n")
                self.assertTrue(ran(ws.run_prompt(adapter)), "first turn of the day")
                stamp = ws.record_lines(adapter).get("default")
                self.assertIsNotNone(stamp)
                self.assertEqual(day_of(datetime.strptime(stamp, STAMP), DEFAULT_START), day_of(now, DEFAULT_START))
                self.assertFalse(ran(ws.run_prompt(adapter)), "second turn of the same day")

    def test_each_seat_keeps_its_own_day(self) -> None:
        now = datetime.now()
        self.skip_if_near(now, DEFAULT_START)
        begun = day_start(now, DEFAULT_START)
        current = begun.strftime(STAMP)
        stale = (begun - timedelta(days=1)).strftime(STAMP)
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.new_workspace()
                ws.write_record(adapter, f"seat-a\t{current}\nseat-b\t{stale}\n")
                self.assertFalse(ran(ws.run_prompt(adapter, key="seat-a")))
                self.assertEqual(ws.record_lines(adapter), {"seat-a": current, "seat-b": stale})
                self.assertTrue(ran(ws.run_prompt(adapter, key="seat-b")))
                lines = ws.record_lines(adapter)
                self.assertEqual(lines["seat-a"], current, "another seat's line is kept as written")
                self.assertNotEqual(lines["seat-b"], stale)
                self.assertEqual(set(lines), {"seat-a", "seat-b"})

    def test_session_start_counts_as_the_days_run(self) -> None:
        now = datetime.now()
        self.skip_if_near(now, DEFAULT_START)
        for adapter in ADAPTERS:
            for matcher in ("startup", "resume"):
                with self.subTest(adapter=adapter, matcher=matcher):
                    ws = self.new_workspace()
                    output = ws.run(adapter, matcher, {"LI_PLUS_AGENT_KEY": "seat-x"})
                    self.assertTrue(ran(output), "session start emits the due entry")
                    stamp = ws.record_lines(adapter).get("seat-x")
                    self.assertIsNotNone(stamp, "session start records the seat's run")
                    self.assertEqual(day_of(datetime.strptime(stamp, STAMP), DEFAULT_START), day_of(now, DEFAULT_START))
                    self.assertFalse(ran(ws.run_prompt(adapter, key="seat-x")))

    def test_seat_without_a_line_runs_once(self) -> None:
        now = datetime.now()
        self.skip_if_near(now, DEFAULT_START)
        current = (now - timedelta(minutes=1)).strftime(STAMP)
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter, record="no file"):
                ws = self.new_workspace()
                self.assertTrue(ran(ws.run_prompt(adapter)))
                self.assertEqual(set(ws.record_lines(adapter)), {"default"})
                self.assertFalse(ran(ws.run_prompt(adapter)), "second turn of the same day")
            with self.subTest(adapter=adapter, record="another seat's line only"):
                ws = self.new_workspace()
                ws.write_record(adapter, f"someone-else\t{current}\n")
                self.assertTrue(ran(ws.run_prompt(adapter)))
                lines = ws.record_lines(adapter)
                self.assertEqual(lines["someone-else"], current)
                self.assertEqual(set(lines), {"someone-else", "default"})


class BoundaryValueTest(DateSurfacesTestCase):
    def test_unrecognized_boundary_is_named_and_defaults(self) -> None:
        now = datetime.now()
        self.skip_if_near(now, DEFAULT_START)
        record = day_start(now, DEFAULT_START)  # current day under the default
        for adapter in ADAPTERS:
            ws = self.new_workspace()
            for value in ("7:00", "24:00", "07:60", " 07:00", "07:00 ", "0700"):
                with self.subTest(adapter=adapter, value=value):
                    ws.set_boundary(value)
                    ws.write_record(adapter, f"default\t{record.strftime(STAMP)}\n")
                    output = ws.run_prompt(adapter)
                    named = unrecognized_section(output)
                    self.assertIsNotNone(named, "an off-format value is named")
                    self.assertIn(value, named)
                    self.assertFalse(ran(output), "the default boundary judged the record current")
            for value in ("00:00", "23:59", "07:00"):
                with self.subTest(adapter=adapter, value=value):
                    ws.set_boundary(value)
                    self.assertIsNone(unrecognized_section(ws.run_prompt(adapter)))


class PortParityTest(DateSurfacesTestCase):
    def test_ports_agree_on_the_surfaced_items(self) -> None:
        """One fixture, three ports: the same memo issues, tickets and entries."""
        stale = (datetime.now() - timedelta(days=2)).strftime(STAMP)
        results = {}
        for adapter in ADAPTERS:
            ws = self.new_workspace()
            ws.set_response(search_response([
                item(301, f"review_by: {iso(-1)}\n"),
                item(302, f"review_by: {iso(3)}\n"),
                item(303, "no date"),
            ]))
            ws.set_tickets(catalogue([ticket(7, iso(-1)), ticket(8, iso(2))]))
            ws.write_record(adapter, f"default\t{stale}\n")
            output = ws.run_prompt(adapter)
            memo = memo_section(output)
            results[adapter] = (
                ran(output),
                sorted(surfaced(memo)),
                sorted(surfaced_tickets(memo)),
            )
        for adapter, result in results.items():
            with self.subTest(adapter=adapter):
                self.assertEqual(result, (True, [301, 303], ["NTL-7"]))


if __name__ == "__main__":
    unittest.main()
