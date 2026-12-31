"""Session-start hooks when the installed tag's source tree cannot be read. Issue #2441.

Claim source: docs/requirements/adapter.md R-10. Target = the three
`adapter/*/hooks/on-session-start.*` implementations. The Windows-specific
extraction failures of the PowerShell port are in
test_codex_windows_source_loading.py; here it is run on the tag whose own tree
lacks a required file, and in api mode.

The failing `git archive` and `tar` are stubs placed first on the hook's PATH,
so these cases observe the bash ports only.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import unittest

from test_on_session_start_api_mode import TAG, ApiModeWorkspace
from test_on_session_start_observation_surface import (
    ADAPTERS,
    Workspace,
    anchor_section,
    no_new_material_marker,
    posix_path,
)


BASH_ADAPTERS = ("claude_sh", "codex_sh")
REASON = "LI_PLUS_UPDATE_STATUS=needed reason=liplus-source-unresolved"
WORKING_TREE = "WORKING-TREE-MUST-NOT-EMIT"
TAGGED = "TAGGED-TREE-TOKEN"
RULE_TOKEN = "INSTALLED-RULE-TOKEN"
ANCHOR_TOKEN = "INSTALLED-ANCHOR-TOKEN"
SELF_EVAL_TOKEN = "SELF-EVAL-TOKEN"
CONFIG = (
    "LI_PLUS_MODE={mode}\nLI_PLUS_CHANNEL=release\n"
    "LI_PLUS_BASE_LANGUAGE=ja\nLI_PLUS_PROJECT_LANGUAGE=ja\n"
)
OBSERVATION = (
    "## observation: source-failure-probe\npr: 1\nexpires: 2099-01-01\n"
    "next_check: 2020-01-01\nverdict_state: pending\n"
)
MATCHERS = {
    "claude_sh": ("startup", "resume", "clear", "compact", "fork"),
    "codex_sh": ("startup", "resume", "clear", "compact"),
    "codex_ps1": ("startup", "resume", "clear", "compact"),
}


def write_source(ws: Workspace, token: str) -> None:
    ws.write(ws.liplus / "rules/evolution", "cold-start-synthesis.md",
             f"---\nalwaysApply: true\n---\n\n# Cold-start Synthesis\n\n{token} anchor\n")
    ws.write(ws.liplus / "docs/records", "Decision-Structure.md", f"# Decision Structure\n\n{token} index\n")
    ws.write(ws.liplus / "skills/probe", "SKILL.md", f"# Probe\n\n{token} skill\n")


class SourceFailureTestCase(unittest.TestCase):
    def clone_workspace(self, *, tagged_index: bool = True) -> Workspace:
        ws = Workspace()
        self.addCleanup(ws.cleanup)
        write_source(ws, TAGGED)
        if not tagged_index:
            (ws.liplus / "docs/records/Decision-Structure.md").unlink()
            ws.write(ws.liplus / "docs/records", "other.md", "other\n")
        for args in (("init",), ("add", "."),
                     ("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                      "commit", "-m", "Fixture"), ("tag", TAG)):
            subprocess.run(["git", "-C", str(ws.liplus), *args], check=True, capture_output=True)
        write_source(ws, WORKING_TREE)
        self.configure(ws, "clone")
        return ws

    def configure(self, ws: Workspace, mode: str, tag: str = TAG) -> None:
        ws.write(ws.workspace, "Li+config.md", CONFIG.format(mode=mode))
        sentinel = f"# --- Li+ BEGIN ({tag}) ---\nbody\n# --- Li+ END ---\n"
        ws.write(ws.workspace / ".claude", "CLAUDE.md", sentinel)
        ws.write(ws.workspace, "AGENTS.md", sentinel)
        # Written after the source fixture, which mirrors its rules into this tree.
        for rules in (ws.installed_rules, ws.workspace / ".claude/rules"):
            ws.write(rules / "evolution", "cold-start-synthesis.md",
                     f"---\nalwaysApply: true\n---\n\n# Cold-start Synthesis\n\n{ANCHOR_TOKEN}\n")
        ws.write(ws.installed_rules / "model", "probe.md", f"# Probe\n\n{RULE_TOKEN}\n")
        for directory in (ws.claude_primary, ws.shared_memory):
            ws.write(directory, "self-evolution-observation.md", OBSERVATION)
            ws.write(directory, "self-evaluation_log.md", f"# Log\n\n{SELF_EVAL_TOKEN}\n")

    def stub(self, ws: Workspace, name: str, body: str) -> None:
        path = ws.stub_bin / name
        path.write_text("#!/bin/sh\n" + body, encoding="utf-8")
        os.chmod(path, 0o755)

    def assert_stopped(self, ws: Workspace, adapter: str, output: str, matcher: str = "startup") -> None:
        self.assertIn(REASON, output)
        self.assertIn("source tree is missing" if "LI_PLUS_MODE=api" in
                      (ws.workspace / "Li+config.md").read_text(encoding="utf-8") else "extraction failed", output)
        self.assertNotIn(WORKING_TREE, output)
        self.assertNotIn("LI_PLUS_UPDATE_STATUS=unnecessary", output)
        self.assertNotIn(TAGGED, output, "a partly extracted tree is not read")
        self.assertNotIn("Decision structure", output)
        self.assertIn(ANCHOR_TOKEN, anchor_section(output) or "", "the anchor comes out on every run")
        self.assertIn("LI_PLUS_BASE_LANGUAGE=ja", output)
        self.assertIn("LI_PLUS_PROJECT_LANGUAGE=ja", output)
        self.assertIn("source-failure-probe", output, "a due observation entry does not come from the source")
        if adapter != "claude_sh":
            self.assertIn(RULE_TOKEN, output, "the installed rules do not come from the source")
        if matcher == "startup":
            self.assertIn(SELF_EVAL_TOKEN, output, "the self-evaluation head does not come from the source")

    def test_failed_extraction_stops_without_the_working_tree(self) -> None:
        real_git = posix_path(shutil.which("git"))
        failures = {
            "git-failure": ("git", f'for a in "$@"; do [ "$a" = archive ] && exit 7; done\nexec "{real_git}" "$@"\n'),
            "empty-tar": ("tar", "cat >/dev/null\nexit 0\n"),
            "failed-tar": ("tar", "cat >/dev/null\nexit 9\n"),
        }
        for adapter in BASH_ADAPTERS:
            for failure, (name, body) in failures.items():
                for matcher in MATCHERS[adapter] if failure == "failed-tar" else ("startup",):
                    with self.subTest(adapter=adapter, failure=failure, matcher=matcher):
                        ws = self.clone_workspace()
                        self.stub(ws, name, body)
                        self.assert_stopped(ws, adapter, ws.run(adapter, matcher=matcher), matcher)

    def test_tagged_tree_without_a_required_file_stops(self) -> None:
        for adapter in ADAPTERS:
            for matcher in MATCHERS[adapter] if adapter == "codex_ps1" else ("startup",):
                with self.subTest(adapter=adapter, matcher=matcher):
                    ws = self.clone_workspace(tagged_index=False)
                    self.assert_stopped(ws, adapter, ws.run(adapter, matcher=matcher), matcher)

    def test_clone_fetch_surface_survives_the_stop(self) -> None:
        # The fixture clone has no remote, which is the condition of that surface.
        ws = self.clone_workspace(tagged_index=False)
        self.assertIn("Clone cannot fetch branches", ws.run("claude_sh"))

    def test_session_after_the_repair_emits_the_material(self) -> None:
        for adapter in BASH_ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.clone_workspace()
                self.stub(ws, "tar", "cat >/dev/null\nexit 9\n")
                ws.run(adapter)
                (ws.stub_bin / "tar").unlink()
                output = ws.run(adapter)
                self.assertNotIn("liplus-source-unresolved", output)
                self.assertIn(f"{TAGGED} index", output)
                self.assertNotIn(WORKING_TREE, output)

    def test_stopped_run_does_not_claim_nothing_changed(self) -> None:
        for adapter in BASH_ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.clone_workspace()
                subprocess.run(["git", "-C", str(ws.liplus), "config", "remote.origin.fetch",
                                "+refs/heads/*:refs/remotes/origin/*"], check=True, capture_output=True)
                for directory in (ws.claude_primary, ws.shared_memory):
                    (directory / "self-evolution-observation.md").unlink()
                ws.run(adapter)
                self.assertIsNotNone(no_new_material_marker(ws.run(adapter)))
                self.stub(ws, "tar", "cat >/dev/null\nexit 9\n")
                self.assertIsNone(no_new_material_marker(ws.run(adapter)))

    def test_unresolved_tag_keeps_the_working_tree(self) -> None:
        for adapter in BASH_ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.clone_workspace()
                self.configure(ws, "clone", tag="missing-tag")
                output = ws.run(adapter)
                self.assertIn(f"{WORKING_TREE} index", output)
                self.assertNotIn("liplus-source-unresolved", output)

    def test_api_mode_without_a_readable_tree_stops(self) -> None:
        # A clone directory is present beside api mode, so a switch to it shows.
        for adapter in ADAPTERS:
            for case in ("fetch-failure", "incomplete-cache"):
                for matcher in MATCHERS[adapter] if case == "fetch-failure" else ("startup",):
                    with self.subTest(adapter=adapter, case=case, matcher=matcher):
                        ws = ApiModeWorkspace()
                        self.addCleanup(ws.cleanup)
                        write_source(ws, WORKING_TREE)
                        self.configure(ws, "api")
                        if case == "fetch-failure":
                            ws.tarball.unlink()
                        else:
                            ws.write(ws.extract_root / TAG / "rules/model", "probe.md", "partial\n")
                        self.assert_stopped(ws, adapter, ws.run(adapter, matcher=matcher), matcher)


if __name__ == "__main__":
    unittest.main()
