"""The four cold-start surfaces outside the diff-only set reach every matcher.

Target = the three `adapter/*/hooks/on-session-start.*` implementations
(claude bash / codex bash / codex PowerShell). Issue #2280.

A seat that restarts itself reopens the same conversation, so its SessionStart
arrives as `resume`. The self-evolution observation, promotion tally expiry,
memory consolidate due and clone branch fetch surfaces used to sit past the
non-startup exit, so a restarted seat received none of them. They now sit ahead
of that exit, as the memo expiry surface does (#2279).

What is pinned: on every non-startup matcher each of the four surfaces is
emitted, and its body is the one the `startup` run emits for the same fixture
(the move changed the position, not the content). The diff-only baseline still
does not move on a non-startup matcher. Each surface is located by topic, as
the per-surface modules do, and its content is judged there, not here.
"""

from __future__ import annotations

import shutil
import unittest

from test_clone_refspec_branch_check import TAG_ONLY, make_clone
from test_on_session_start_observation_surface import (
    ADAPTERS,
    Workspace,
    emitted_sections,
    iso,
    require_runtime,
)


GIT = shutil.which("git")

NON_STARTUP = {
    "claude_sh": ("resume", "clear", "compact", "fork"),
    "codex_sh": ("resume", "clear", "compact"),
    "codex_ps1": ("resume", "clear", "compact"),
}

# Banner topic word per surface. Each is the word the surface's own test module
# locates it by.
TOPICS = ("observation", "tally", "consolidate", "clone")


def surface_bodies(hook_output: str) -> dict[str, str]:
    found: dict[str, str] = {}
    for banner, body in emitted_sections(hook_output):
        lowered = banner.lower()
        for topic in TOPICS:
            if topic in lowered and topic not in found:
                found[topic] = body
    return found


class ResumeSurfacesTest(unittest.TestCase):
    def new_workspace(self) -> Workspace:
        if not GIT:
            require_runtime("git", "clone branch fetch surface on resume")
        ws = Workspace()
        self.addCleanup(ws.cleanup)
        ws.seed_coldstart_rule("RESUME-SURFACES-FIXTURE")
        # Observation: one entry whose check window opened yesterday. The
        # self-evaluation log makes the shared memory directory resolve.
        ws.write(ws.shared_memory, "self-evaluation_log.md", "# log\n")
        ws.write(
            ws.shared_memory,
            "self-evolution-observation.md",
            "\n".join(
                [
                    "## observation: resume-reachable",
                    "pr: 2280",
                    f"expires: {iso(7)}",
                    f"next_check: {iso(-1)}",
                    "verdict_state: pending",
                    "",
                ]
            ),
        )
        # Consolidate: no MEMORY.md in the resolved memory directory, so the
        # no-line arm fires.
        # Tally: one cluster whose 3d window closed two days ago.
        ws.write(
            ws.tally_dir,
            "promotion_tally.md",
            "\n".join(
                [
                    "## cluster: resume-reachable",
                    f"first_observation: {iso(-5)}",
                    f"expires: {iso(-2)}",
                    "occurrences:",
                    f"  - {iso(-5)} self-eval#1 axis=frame",
                    "",
                ]
            ),
        )
        # Clone: tags resolve, no branch mapping exists.
        make_clone(ws.liplus, TAG_ONLY)
        return ws

    def test_every_non_startup_matcher_carries_the_four_surfaces(self) -> None:
        for adapter in ADAPTERS:
            ws = self.new_workspace()
            startup = surface_bodies(ws.run(adapter))
            self.assertEqual(
                set(startup),
                set(TOPICS),
                f"{adapter} startup run must emit all four surfaces, otherwise "
                "the non-startup comparison below is vacuous",
            )
            state = ws.state_file(adapter)
            before = state.read_bytes() if state.is_file() else None
            for matcher in NON_STARTUP[adapter]:
                with self.subTest(adapter=adapter, matcher=matcher):
                    emitted = surface_bodies(ws.run(adapter, matcher))
                    for topic in TOPICS:
                        self.assertIn(
                            topic,
                            emitted,
                            f"{adapter} dropped the {topic} surface on matcher {matcher!r}",
                        )
                        self.assertEqual(
                            emitted[topic],
                            startup[topic],
                            f"{adapter} {topic} surface differs between startup "
                            f"and {matcher!r}; only its position was meant to move",
                        )
                    after = state.read_bytes() if state.is_file() else None
                    self.assertEqual(
                        before,
                        after,
                        f"{adapter} moved the diff-only baseline on matcher {matcher!r}",
                    )


if __name__ == "__main__":
    unittest.main()
