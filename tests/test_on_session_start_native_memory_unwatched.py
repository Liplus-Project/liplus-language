"""The cold-start hooks do not watch the seat's own memory index.

Target = the three `adapter/*/hooks/on-session-start.*` implementations
(claude bash / codex bash / codex PowerShell). Issue #2346.

The agent's native memory belongs to the seat (`rules/evolution/memory-entry-format.md`
Scope), and its upkeep is the seat's. The memory consolidate due surface (#2165)
read the head of the index `MEMORY.md` and surfaced a pass when no recent
`**Last consolidate run:**` line stood there; #2346 removed it, on every port.

What is observed: an index carrying no record line surfaces no consolidate
section on any port; it does not withhold the no-new-material marker on a second
run; and no memory file changes across a run. The fixture, the hook runner and
the workspace layout are reused from `test_on_session_start_observation_surface`.
"""

from __future__ import annotations

import unittest

from test_on_session_start_observation_surface import (
    ADAPTERS,
    FAIL_SAFE_MARK,
    NODE,
    ObservationSurfaceTestCase,
    emitted_sections,
    no_new_material_marker,
    require_runtime,
)


# An index as a seat that has never run a consolidate pass leaves it: entries,
# and no record line at its head.
UNRECORDED_INDEX = "- [Some entry](some-entry.md) - hook\n"


def consolidate_section(hook_output: str) -> str | None:
    """Body of a section whose banner names consolidate, or None."""
    for banner, body in emitted_sections(hook_output):
        if "consolidate" in banner.lower():
            return body
    return None


class NativeMemoryUnwatchedTest(ObservationSurfaceTestCase):
    def write_index(self, workspace=None) -> None:
        workspace = workspace if workspace is not None else self.ws
        workspace.write(workspace.shared_memory, "self-evaluation_log.md", "# log\n")
        workspace.write(workspace.shared_memory, "MEMORY.md", UNRECORDED_INDEX)

    def test_unrecorded_index_surfaces_nothing(self) -> None:
        self.write_index()
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                self.ws.clear_state()
                self.assertIsNone(consolidate_section(self.run_hook(adapter)))

    def test_unrecorded_index_leaves_the_marker_reachable(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                if adapter in ("claude_sh", "codex_sh") and not NODE:
                    require_runtime("node", "diff-only state handling in the shell hooks")
                workspace = self.new_workspace()
                self.write_index(workspace)
                first = self.run_hook(adapter, workspace)
                self.assertIn(FAIL_SAFE_MARK, first, "first run should be the fail-safe full emit")
                second = self.run_hook(adapter, workspace)
                self.assertNotIn(FAIL_SAFE_MARK, second)
                self.assertIsNone(consolidate_section(second))
                self.assertIsNotNone(
                    no_new_material_marker(second),
                    f"{adapter} withheld the no-new-material marker over an "
                    "index Li+ no longer reads",
                )

    def test_hook_writes_nothing_into_memory(self) -> None:
        """Every memory file is byte-identical after each port's run."""
        self.write_index()
        memory = self.ws.shared_memory
        before = {path.name: path.read_bytes() for path in memory.iterdir()}
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                self.ws.clear_state()
                self.run_hook(adapter)
                after = {path.name: path.read_bytes() for path in memory.iterdir()}
                self.assertEqual(after, before)


if __name__ == "__main__":
    unittest.main()
