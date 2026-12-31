"""Behavioural coverage for the session-start hooks in api mode. Issue #2031.

Target = the three `adapter/*/hooks/on-session-start.*` implementations
(claude bash / codex bash / codex PowerShell).

What was observed: with `LI_PLUS_MODE=api` and no `liplus-language` clone in the
workspace, the claude hook exited before emitting anything, and the codex ports
emitted `LI_PLUS_UPDATE_STATUS=needed reason=liplus-source-unresolved` and
exited. Both treated the missing clone as "Li+ not installed yet", which it is
not in api mode.

What is pinned:
- api mode without a clone reaches the same emission as clone mode: the update
  status marker, the language contract block, and the material read out of the
  Li+ source (cold-start anchor, Decision-Structure head, and on codex the rules
  injection).
- that source is the adapter tag's tree fetched as a GitHub tarball through
  `gh`, kept at `.liplus-extract/<tag>/`, and read from there on a later run
  without fetching again.
- clone mode without a clone and without a sentinel exits early on every port,
  after the same update status and language contract lines (#2447); the claude
  port keeps its gh guidance there.
- a session whose rename loses the race to a peer's (the peer's `<tag>/` lands
  while this session is still fetching) keeps the peer's tree and leaves no
  partial directory behind, nested inside `<tag>/` or beside it. Issue #2033.

`gh` is a stub that serves one fixture tarball for the tarball endpoint and
returns nothing for every other call, so the run stays offline. The channel is
`release` so the target tag resolves through that stub and not over the
network.
"""

from __future__ import annotations

import io
import os
import shutil
import sys
import tarfile
import unittest
from pathlib import Path

from test_on_session_start_observation_surface import (
    ADAPTERS,
    Workspace,
    emitted_sections,
    posix_path,
)


TAG = "build-2099-01-01.1"
ANCHOR_TOKEN = "APIMODE-ANCHOR-TOKEN"
RULE_TOKEN = "APIMODE-RULE-TOKEN"
DECISION_TOKEN = "APIMODE-DECISION-TOKEN"
PEER_FILE = "peer-session-marker.md"


def fixture_tarball(path: Path, decision_index: str = "docs/records/Decision-Structure.md") -> None:
    """A GitHub-shaped source tarball: one top-level directory, then the tree."""
    top = "Liplus-Project-liplus-language-0000000"
    files = {
        "rules/evolution/cold-start-synthesis.md": (
            "---\nalwaysApply: true\n---\n\n# Cold-start Synthesis\n\n"
            f"{ANCHOR_TOKEN} anchor body.\n"
        ),
        "rules/model/probe.md": f"# Probe\n\n{RULE_TOKEN}\n",
        decision_index: f"# Decision Structure\n\n{DECISION_TOKEN}\n",
        "skills/probe/SKILL.md": "# Probe\n",
    }
    with tarfile.open(path, "w:gz") as archive:
        for name, text in files.items():
            data = text.encode("utf-8")
            info = tarfile.TarInfo(f"{top}/{name}")
            info.size = len(data)
            archive.addfile(info, io.BytesIO(data))


class ApiModeWorkspace(Workspace):
    """Host workspace in api mode: no clone, a gh stub serving the tarball."""

    def __init__(self) -> None:
        super().__init__()
        shutil.rmtree(self.liplus)
        self.tarball = self.root / "source.tar.gz"
        fixture_tarball(self.tarball)
        self.write(self.installed_rules / "evolution", "cold-start-synthesis.md",
                   f"---\nalwaysApply: true\n---\n\n# Cold-start Synthesis\n\n{ANCHOR_TOKEN} anchor body.\n")
        self.write(self.installed_rules / "model", "probe.md", f"# Probe\n{RULE_TOKEN}\n")
        # Present -> the stub plants a peer session's finished `<tag>/` before it
        # streams the tarball: the peer's rename lands mid-fetch, after this
        # session's existence gate and before its own rename.
        self.peer_flag = self.root / "peer-wins.flag"
        self._write_tarball_gh_stub()

    def _write_tarball_gh_stub(self) -> None:
        endpoint = f"repos/Liplus-Project/liplus-language/tarball/{TAG}"
        peer_rules = self.extract_root / TAG / "rules"
        stub_py = self.stub_bin / "gh_stub.py"
        stub_py.write_text(
            "import sys\n"
            "from pathlib import Path\n"
            f"tarball = Path({str(self.tarball)!r})\n"
            f"peer_flag = Path({str(self.peer_flag)!r})\n"
            f"peer_rules = Path({str(peer_rules)!r})\n"
            f"if sys.argv[1:3] == ['api', {endpoint!r}] and tarball.is_file():\n"
            "    if peer_flag.is_file():\n"
            "        peer_rules.mkdir(parents=True, exist_ok=True)\n"
            f"        (peer_rules / {PEER_FILE!r}).write_text('peer', encoding='utf-8')\n"
            "    sys.stdout.buffer.write(tarball.read_bytes())\n",
            encoding="utf-8",
        )
        unix_stub = self.stub_bin / "gh"
        unix_stub.write_text(
            "#!/bin/sh\n"
            f'if [ "$1" = api ] && [ "$2" = "{endpoint}" ] && [ -f "{posix_path(self.tarball)}" ]; then\n'
            f'  if [ -f "{posix_path(self.peer_flag)}" ]; then\n'
            f'    mkdir -p "{posix_path(peer_rules)}"\n'
            f'    printf peer > "{posix_path(peer_rules)}/{PEER_FILE}"\n'
            "  fi\n"
            f'  cat "{posix_path(self.tarball)}"\n'
            "fi\n"
            "exit 0\n",
            encoding="utf-8",
        )
        os.chmod(unix_stub, 0o755)
        (self.stub_bin / "gh.cmd").write_text(
            f'@"{sys.executable}" "{stub_py}" %*\r\n', encoding="ascii"
        )

    def configure(self, mode: str) -> None:
        self.write(
            self.workspace,
            "Li+config.md",
            "\n".join(
                [
                    "LI_PLUS_REPO=https://github.com/Liplus-Project/liplus-language",
                    f"LI_PLUS_MODE={mode}",
                    "LI_PLUS_CHANNEL=release",
                    "LI_PLUS_BASE_LANGUAGE=ja",
                    "LI_PLUS_PROJECT_LANGUAGE=ja",
                ]
            )
            + "\n",
        )
        sentinel = f"# --- Li+ BEGIN ({TAG}) ---\nbody\n# --- Li+ END ---\n"
        self.write(self.workspace / ".claude", "CLAUDE.md", sentinel)
        self.write(self.workspace, "AGENTS.md", sentinel)

    @property
    def extract_root(self) -> Path:
        return self.workspace / ".liplus-extract"


def has_marker(output: str) -> bool:
    return any(line.startswith("LI_PLUS_UPDATE_STATUS=") for line in output.splitlines())


def section_body(output: str, topic: str) -> str:
    for banner, body in emitted_sections(output):
        if topic in banner:
            return body
    return ""


class ApiModeSessionStartTestCase(unittest.TestCase):
    def new_workspace(self, mode: str) -> ApiModeWorkspace:
        ws = ApiModeWorkspace()
        self.addCleanup(ws.cleanup)
        ws.configure(mode)
        return ws

    def test_api_mode_without_clone_emits_the_full_startup_material(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.new_workspace("api")
                output = ws.run(adapter)
                self.assertTrue(has_marker(output), "update status marker must be emitted")
                self.assertIn("LI_PLUS_BASE_LANGUAGE=ja", output)
                self.assertIn(ANCHOR_TOKEN, section_body(output, "Cold-start Synthesis ("))
                self.assertIn(DECISION_TOKEN, section_body(output, "Decision structure"))
                self.assertIn(("rules/model/probe.md" if adapter == "claude_sh" else ".codex/rules/model/probe.md"), section_body(output, "Rules tree"))
                if adapter != "claude_sh":
                    self.assertIn(RULE_TOKEN, output, "codex rules injection reads the installed tree")
                self.assertNotIn("liplus-source-unresolved", output)

    def test_tree_from_an_earlier_tag_still_emits_the_decision_index(self) -> None:
        # A tag cut before the index moved under docs/records/ carries it at the
        # top-level docs/ path; a hook from a later tag still reads it there.
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.new_workspace("api")
                fixture_tarball(ws.tarball, "docs/Decision-Structure.md")
                output = ws.run(adapter)
                self.assertIn(DECISION_TOKEN, section_body(output, "Decision structure"))

    def test_fetched_tree_is_cached_per_tag_and_reused(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.new_workspace("api")
                ws.run(adapter)
                cached = ws.extract_root / TAG
                self.assertTrue((cached / "rules" / "model" / "probe.md").is_file())
                leftovers = [p.name for p in ws.extract_root.iterdir() if p.name != TAG]
                self.assertEqual(leftovers, [], "no partial extraction may be left behind")

                # The stub can no longer serve the tarball: a second run that
                # still carries the anchor read it from the cache.
                ws.tarball.unlink()
                ws.clear_state()
                output = ws.run(adapter, matcher="resume")
                self.assertIn(ANCHOR_TOKEN, output)

    def test_losing_the_rename_race_leaves_no_partial_behind(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.new_workspace("api")
                ws.peer_flag.write_text("", encoding="utf-8")
                ws.run(adapter)
                cached = ws.extract_root / TAG
                self.assertTrue(
                    (cached / "rules" / PEER_FILE).is_file(),
                    "the peer's tree stays in place",
                )
                nested = [p.name for p in cached.iterdir() if p.name.startswith(".partial-")]
                self.assertEqual(nested, [], "no partial may be nested inside the tag directory")
                leftovers = [p.name for p in ws.extract_root.iterdir() if p.name != TAG]
                self.assertEqual(leftovers, [], "no partial extraction may be left behind")

    def pre_bootstrap_workspace(self) -> ApiModeWorkspace:
        ws = self.new_workspace("clone")
        (ws.workspace / ".claude/CLAUDE.md").unlink()
        (ws.workspace / "AGENTS.md").unlink()
        return ws

    def test_clone_mode_without_clone_or_sentinel_emits_status_and_language(self) -> None:
        for adapter in ADAPTERS:
            for matcher in ("startup", "resume"):
                with self.subTest(adapter=adapter, matcher=matcher):
                    ws = self.pre_bootstrap_workspace()
                    sections = emitted_sections(ws.run(adapter, matcher=matcher))
                    self.assertEqual([banner for banner, _body in sections],
                                     ["Li+ update status", "Li+ language contract"])
                    status = [line for line in sections[0][1].strip().splitlines()
                              if not (adapter == "claude_sh" and line.startswith("Emitted at "))]
                    self.assertEqual(status, [
                        "LI_PLUS_UPDATE_STATUS=needed reason=liplus-source-unresolved",
                        "liplus-language clone not found under workspace root. "
                        "Run the Li+config / Li+update walkthrough.",
                    ])
                    self.assertEqual(sections[1][1].strip().splitlines()[:2],
                                     ["LI_PLUS_BASE_LANGUAGE=ja", "LI_PLUS_PROJECT_LANGUAGE=ja"])
                    self.assertFalse(ws.extract_root.exists(), "clone mode fetched no tarball")

    def test_pre_bootstrap_exit_keeps_the_gh_guidance(self) -> None:
        ws = self.pre_bootstrap_workspace()
        # Darwin: the branch that names the missing gh without installing it.
        no_gh = ws.write(ws.root, "no-gh.sh",
                         'command() { if [ "$1" = -v ] && [ "$2" = gh ]; then return 1; fi; builtin command "$@"; }\n'
                         "uname() { echo Darwin; }\n")
        output = ws.run("claude_sh", extra_env={"BASH_ENV": posix_path(no_gh)})
        self.assertEqual([banner for banner, _body in emitted_sections(output)],
                         ["Li+ update status", "Li+ language contract", "gh install"])
        self.assertIn("brew install gh", output)


if __name__ == "__main__":
    unittest.main()
