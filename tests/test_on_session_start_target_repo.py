"""Behavioural coverage for the repository the session-start hooks ask. Issue #2237.

Target = the three `adapter/*/hooks/on-session-start.*` implementations
(claude bash / codex bash / codex PowerShell).

What was observed: every GitHub call the hooks make -- the api-mode tarball, the
target tag per `LI_PLUS_CHANNEL`, and the cold-start releases / In progress
issues / dependency surface -- named `Liplus-Project/liplus-language` literally,
so a seat whose `LI_PLUS_REPO` points at a fork compared its sentinel tag
against the upstream's tags.

What is pinned:
- each `LI_PLUS_REPO` in `FORK_URLS` -- HTTPS bare, with a trailing `.git`,
  with a trailing `/`, with the host spelled `GitHub.com`, and git+ssh -- is the
  repository the `release` channel lookup and the cold-start releases / issue
  search / dependency query name (`Li+update.md` Phase 2.5 canonical comparison
  form). The `latest` channel lookup is observed with the bare HTTPS form, and
  the api-mode tarball with the git+ssh form.
- the `tag` channel lookup, for the values listed in its tests and in both modes,
  asks the URLs `docs/requirements/adapter.md` R-10 names. With real local
  repositories in clone mode, the tag of the clone's `origin` does not reach the
  output, and an absent configured repository gives `target=unknown` (#2447).
- the environment that lookup hands to git, with and without a configured ssh
  command. Whether a prompt appears is not observed.
- an unset key, a commented-out key, another host, a local path and a URL that
  does not reduce to `<owner>/<repo>` all leave the hooks on the upstream
  repository.
- the dependency surface treats the resolved repository as home: with the
  config spelling `Alice/LiPlus-Fork` and GitHub reporting `alice/liplus-fork`,
  a blocker there is named `#<n>`, and an upstream blocker from that fork seat
  keeps its `owner/repo`.

`gh` and, where a test asks for it, `git` are stubs that record their argument
vectors, so the run stays offline and the assertions read which repository each
call named, not what it returned. The remaining `tag` channel tests ask local
bare repositories through the real git.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import unittest
from pathlib import Path

from test_on_session_start_dependency_surface import (
    dependency_section,
    graphql_response,
    issue_node,
    surfaced,
)
from test_on_session_start_observation_surface import (
    ADAPTERS,
    NODE,
    Workspace,
    posix_path,
)


UPSTREAM = "Liplus-Project/liplus-language"
FORK = "alice/liplus-fork"
TAG = "build-2099-01-01.1"
OTHER_TAG = "build-2099-12-31.9"
REAL_GIT = shutil.which("git")
PROMPT_ENV = {
    "GIT_TERMINAL_PROMPT": "0",
    "GCM_INTERACTIVE": "never",
    "GIT_ASKPASS": "false",
    "SSH_ASKPASS": "false",
    "SSH_ASKPASS_REQUIRE": "force",
    "GIT_SSH_COMMAND": "ssh -o BatchMode=yes",
}

FORK_URLS = (
    "https://github.com/alice/liplus-fork",
    "https://github.com/alice/liplus-fork.git",
    "https://github.com/alice/liplus-fork/",
    "https://GitHub.com/alice/liplus-fork",
    "git@github.com:alice/liplus-fork.git",
)

UPSTREAM_FALLBACK_LINES = (
    None,  # no LI_PLUS_REPO line at all
    "# LI_PLUS_REPO=https://github.com/alice/liplus-fork",
    "LI_PLUS_REPO=",
    "LI_PLUS_REPO=https://gitlab.com/alice/liplus-fork",
    "LI_PLUS_REPO=/home/alice/liplus-fork",
    "LI_PLUS_REPO=file:///home/alice/liplus-fork",
    "LI_PLUS_REPO=https://github.com/alice",
    "LI_PLUS_REPO=https://github.com/alice/liplus-fork/tree/main",
)


class TargetRepoWorkspace(Workspace):
    """Workspace whose `gh` (and optionally `git`) records every call."""

    def __init__(self, stub_git: bool = False) -> None:
        super().__init__()
        self.gh_log = self.root / "gh-calls.jsonl"
        self.git_log = self.root / "git-calls.jsonl"
        self.response = self.root / "graphql.json"
        self._write_recording_stub(
            "gh",
            self.gh_log,
            "if argv[:2] == ['api', 'graphql'] and response.is_file():\n"
            "    sys.stdout.write(response.read_text(encoding='utf-8'))\n",
        )
        if stub_git:
            if not REAL_GIT:
                raise unittest.SkipTest("git is required to pass non-ls-remote calls through")
            self._write_recording_stub(
                "git",
                self.git_log,
                "if 'ls-remote' not in argv:\n"
                f"    sys.exit(subprocess.run([{REAL_GIT!r}] + argv).returncode)\n",
            )

    def _write_recording_stub(self, name: str, log: Path, tail: str) -> None:
        stub_py = self.stub_bin / f"{name}_stub.py"
        stub_py.write_text(
            "import json, os, subprocess, sys\n"
            "from pathlib import Path\n"
            "argv = sys.argv[1:]\n"
            f"response = Path({str(self.response)!r})\n"
            f"with open({str(log)!r}, 'a', encoding='utf-8') as handle:\n"
            "    handle.write(json.dumps(argv) + '\\n')\n"
            f"with open({str(log) + '.env'!r}, 'a', encoding='utf-8') as handle:\n"
            f"    handle.write(json.dumps({{k: os.environ.get(k) for k in {PROMPT_ENV!r}}}) + '\\n')\n"
            + tail,
            encoding="utf-8",
        )
        unix_stub = self.stub_bin / name
        unix_stub.write_text(
            "#!/bin/sh\n"
            f'exec "{posix_path(Path(sys.executable))}" "{posix_path(stub_py)}" "$@"\n',
            encoding="utf-8",
        )
        os.chmod(unix_stub, 0o755)
        (self.stub_bin / f"{name}.cmd").write_text(
            f'@"{sys.executable}" "{stub_py}" %*\r\n', encoding="ascii"
        )

    def configure(
        self,
        repo_line: str | None,
        channel: str = "release",
        mode: str = "clone",
        place_clone: bool = True,
    ) -> None:
        lines = [] if repo_line is None else [repo_line]
        # Clone mode looks for the clone under the LI_PLUS_REPO repository name
        # (#2250), so a fork seat holds its clone there. `liplus-language` stays
        # in place from the base fixture for the upstream fallbacks.
        named = re.search(r"github\.com[/:][^/]+/([^/]+?)(?:\.git)?/?$", repo_line or "", re.IGNORECASE)
        if place_clone and named:
            (self.workspace / named.group(1)).mkdir(parents=True, exist_ok=True)
        lines += [
            f"LI_PLUS_MODE={mode}",
            f"LI_PLUS_CHANNEL={channel}",
            "LI_PLUS_BASE_LANGUAGE=ja",
            "LI_PLUS_PROJECT_LANGUAGE=ja",
        ]
        self.write(self.workspace, "Li+config.md", "\n".join(lines) + "\n")
        sentinel = f"# --- Li+ BEGIN ({TAG}) ---\nbody\n# --- Li+ END ---\n"
        self.write(self.workspace / ".claude", "CLAUDE.md", sentinel)
        self.write(self.workspace, "AGENTS.md", sentinel)

    @staticmethod
    def _read(log: Path) -> list[list[str]]:
        if not log.is_file():
            return []
        return [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines() if line]

    def gh_calls(self) -> list[list[str]]:
        return self._read(self.gh_log)

    def git_calls(self) -> list[list[str]]:
        return self._read(self.git_log)

    def ls_remote_calls(self) -> list[tuple[list[str], dict[str, str]]]:
        """Argument vector and prompt-related environment of each `ls-remote`."""
        environments = self._read(self.root / f"{self.git_log.name}.env")
        return [(argv, env) for argv, env in zip(self.git_calls(), environments) if "ls-remote" in argv]


def repos_named(calls: list[list[str]]) -> dict[str, set[str]]:
    """Which repository each kind of GitHub call named.

    Kind -> set of `<owner>/<repo>` values read out of the argument vector, so a
    call that went to two repositories, or one that kept the literal, shows up
    as an extra member rather than passing a containment check.
    """
    found: dict[str, set[str]] = {}

    def add(kind: str, value: str) -> None:
        found.setdefault(kind, set()).add(value)

    for argv in calls:
        if argv[:1] == ["release"] and len(argv) > 1:
            for flag in ("--repo", "-R"):
                if flag in argv:
                    add(f"release {argv[1]}", argv[argv.index(flag) + 1])
        elif argv[:1] == ["api"] and len(argv) > 1:
            target = argv[1]
            if target == "graphql":
                fields = dict(
                    argv[i + 1].split("=", 1)
                    for i, arg in enumerate(argv[:-1])
                    if arg == "-f" and not argv[i + 1].startswith("query=")
                )
                add("graphql", f"{fields.get('owner')}/{fields.get('name')}")
            elif target.startswith("search/issues?q=repo:"):
                add("search", target[len("search/issues?q=repo:"):].split("+", 1)[0])
            elif target.startswith("repos/") and "/tarball/" in target:
                add("tarball", target[len("repos/"):].split("/tarball/", 1)[0])
    return found


class TargetRepoTestCase(unittest.TestCase):
    def new_workspace(self, stub_git: bool = False) -> TargetRepoWorkspace:
        ws = TargetRepoWorkspace(stub_git=stub_git)
        self.addCleanup(ws.cleanup)
        return ws

    def assert_every_call_names(self, ws: TargetRepoWorkspace, expected: str, kinds: tuple[str, ...]) -> None:
        named = repos_named(ws.gh_calls())
        for kind in kinds:
            self.assertEqual(named.get(kind), {expected}, f"{kind}: {named}")

    COLD_START_KINDS = ("release list", "search", "graphql")

    def test_fork_url_forms_resolve_to_the_fork(self) -> None:
        for url in FORK_URLS:
            for adapter in ADAPTERS:
                with self.subTest(url=url, adapter=adapter):
                    ws = self.new_workspace()
                    ws.configure(f"LI_PLUS_REPO={url}")
                    ws.run(adapter)
                    self.assert_every_call_names(ws, FORK, self.COLD_START_KINDS)

    def test_unresolvable_values_fall_back_to_upstream(self) -> None:
        for line in UPSTREAM_FALLBACK_LINES:
            for adapter in ADAPTERS:
                with self.subTest(line=line, adapter=adapter):
                    ws = self.new_workspace()
                    ws.configure(line)
                    ws.run(adapter)
                    self.assert_every_call_names(ws, UPSTREAM, self.COLD_START_KINDS)

    def test_latest_channel_asks_the_fork(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.new_workspace()
                ws.configure(f"LI_PLUS_REPO=https://github.com/{FORK}", channel="latest")
                ws.run(adapter)
                self.assert_every_call_names(ws, FORK, ("release view",))

    def test_api_mode_fetches_and_lists_tags_from_the_fork(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.new_workspace(stub_git=True)
                shutil.rmtree(ws.liplus)
                ws.configure(f"LI_PLUS_REPO=git@github.com:{FORK}.git", channel="tag", mode="api")
                ws.run(adapter)
                self.assert_every_call_names(ws, FORK, ("tarball",))
                self.assertEqual([argv[-1] for argv, _env in ws.ls_remote_calls()],
                                 [f"git@github.com:{FORK}.git", f"https://github.com/{FORK}"])

    def test_tag_channel_asks_the_configured_value_without_prompts(self) -> None:
        # Value -> what `ls-remote` is asked, in order, while nothing answers.
        cases = {
            None: [f"https://github.com/{UPSTREAM}"],
            "https://github.com/alice": [f"https://github.com/{UPSTREAM}"],
            f"https://GitHub.com/{FORK}.git": [f"https://github.com/{FORK}"],
            f"git@github.com:{FORK}.git": [f"git@github.com:{FORK}.git", f"https://github.com/{FORK}"],
            f"ssh://git@github.com/{FORK}.git": [f"ssh://git@github.com/{FORK}.git"],
            "https://gitlab.com/alice/liplus-fork": ["https://gitlab.com/alice/liplus-fork"],
            "git@git.example:alice/liplus-fork.git": ["git@git.example:alice/liplus-fork.git"],
        }
        for adapter in ADAPTERS:
            for mode in ("clone", "api"):
                for value, asked in cases.items():
                    with self.subTest(adapter=adapter, mode=mode, value=value):
                        ws = self.new_workspace(stub_git=True)
                        ws.configure(None if value is None else f"LI_PLUS_REPO={value}", channel="tag", mode=mode)
                        output = ws.run(adapter, extra_env={
                            name: "" for name in (*PROMPT_ENV, "GIT_SSH")} | {"GIT_CONFIG_GLOBAL": os.devnull})
                        self.assertIn("target=unknown", output)
                        calls = ws.ls_remote_calls()
                        self.assertEqual([argv[-1] for argv, _env in calls], asked)
                        for _argv, env in calls:
                            self.assertEqual(env, PROMPT_ENV)

    def test_tag_channel_keeps_a_configured_ssh_command(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.new_workspace(stub_git=True)
                ws.configure("LI_PLUS_REPO=git@git.example:alice/liplus-fork.git", channel="tag")
                for configured, passed in (("ssh -i deploy-key", "ssh -i deploy-key -o BatchMode=yes"),
                                           ("bin/ssh", "bin/ssh -o BatchMode=yes"),
                                           ('"D:/a b/ssh.exe" -i key', '"D:/a b/ssh.exe" -i key -o BatchMode=yes'),
                                           ("'a b/ssh' -i key", "'a b/ssh' -i key -o BatchMode=yes"),
                                           ("'D:\\a b\\ssh.exe'", "'D:\\a b\\ssh.exe' -o BatchMode=yes"),
                                           ('"a b/plink" -i ssh', '"a b/plink" -i ssh'),
                                           ("plink -i ssh deploy-key", "plink -i ssh deploy-key")):
                    ws.run(adapter, extra_env={"GIT_SSH_COMMAND": configured})
                    self.assertEqual(ws.ls_remote_calls()[-1][1]["GIT_SSH_COMMAND"], passed)

    def local_repositories(self, ws: TargetRepoWorkspace) -> Path:
        """`configured.git` tagged TAG; the clone and the workspace around it tagged otherwise."""
        def git(*args: str) -> None:
            subprocess.run(["git", *args], check=True, capture_output=True)

        for name, tag in (("configured", TAG), ("other", OTHER_TAG)):
            work = ws.root / f"{name}-work"
            git("init", str(work))
            ws.tag_clone(work, tag)
            git("clone", "--bare", str(work), str(ws.root / f"{name}.git"))
        shutil.rmtree(ws.liplus)
        git("clone", str(ws.root / "other.git"), str(ws.liplus))
        git("init", str(ws.workspace))
        git("-C", str(ws.workspace), "remote", "add", "origin", str(ws.root / "other.git"))
        return ws.root / "configured.git"

    def test_tag_channel_reads_the_configured_repository_not_origin(self) -> None:
        for adapter in ADAPTERS:
            for clone_state in ("own-git", "no-git-directory"):
                for form in ("file", "path", "home", "relative") if clone_state == "own-git" else ("file",):
                    with self.subTest(adapter=adapter, clone_state=clone_state, form=form):
                        ws = self.new_workspace()
                        configured = self.local_repositories(ws)
                        if clone_state == "no-git-directory":
                            (ws.liplus / ".git").rename(ws.root / "moved-git")
                        if form == "home":
                            configured.rename(ws.home / "configured.git")
                        value = {"file": configured.as_uri(), "path": configured.as_posix(),
                                 "home": "~/configured.git", "relative": "../configured.git"}[form]
                        ws.configure(f"LI_PLUS_REPO={value}", channel="tag")
                        output = ws.run(adapter)
                        self.assertNotIn(OTHER_TAG, output)
                        # The fixture's sentinel is TAG, so a target of TAG raises no tag reason.
                        self.assertNotIn("sentinel-tag(", output)

    def test_unanswered_tag_lookup_stays_unknown(self) -> None:
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                ws = self.new_workspace()
                self.local_repositories(ws)
                ws.configure(f"LI_PLUS_REPO={(ws.root / 'absent.git').as_uri()}", channel="tag")
                output = ws.run(adapter)
                self.assertIn(f"sentinel-tag(adapter={TAG},target=unknown)", output)
                self.assertNotIn(OTHER_TAG, output)

    def test_dependency_surface_reads_the_resolved_repository_as_home(self) -> None:
        nodes = [
            # blocker in the fork, reported by GitHub in its canonical case
            issue_node(101, "Waits in the fork", [(90, "OPEN", FORK)]),
            # blocker left in the upstream: another repository from a fork seat
            issue_node(102, "Waits upstream", [(91, "OPEN", UPSTREAM)]),
        ]
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter):
                if adapter != "codex_ps1" and not NODE:
                    if os.environ.get("CI"):
                        raise AssertionError("node is required for the bash dependency filter on CI")
                    self.skipTest("node not available on this host")
                ws = self.new_workspace()
                ws.response.write_text(json.dumps(graphql_response(nodes)), encoding="utf-8")
                ws.configure("LI_PLUS_REPO=https://github.com/Alice/LiPlus-Fork")
                body = dependency_section(ws.run(adapter))
                self.assertEqual(surfaced(body), {101: {"#90"}, 102: {f"{UPSTREAM}#91"}}, body)

    def test_clone_is_looked_up_under_the_repository_name(self) -> None:
        """#2250: clone mode finds the clone at `<workspace>/<repo name>`.

        A fork seat with only `liplus-language` present is told the fork-named
        clone is missing; with that directory present its source is read.
        """
        for adapter in ADAPTERS:
            with self.subTest(adapter=adapter, clone="fork-named"):
                ws = self.new_workspace()
                ws.configure("LI_PLUS_REPO=https://github.com/alice/liplus-fork")
                ws.tag_clone(ws.workspace / "liplus-fork", TAG)
                out = ws.run(adapter)
                self.assertNotIn("liplus-source-unresolved", out)
                self.assertIn("search", repos_named(ws.gh_calls()))
            with self.subTest(adapter=adapter, clone="upstream-named only"):
                ws = self.new_workspace()
                ws.configure("LI_PLUS_REPO=https://github.com/alice/liplus-fork", place_clone=False)
                self.assertIn("the liplus-fork clone was not found", ws.run(adapter))


if __name__ == "__main__":
    unittest.main()
