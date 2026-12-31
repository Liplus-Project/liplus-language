"""Real-process fixtures for Windows source/text reads (adapter/codex/hooks-config.md, docs/requirements/adapter.md R-10)."""

import base64
import json
import os
import shutil
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

import test_on_session_start_observation_surface as harness
from test_on_session_start_observation_surface import Workspace, emitted_sections, promotion_section


class WindowsSourceLoadingTest(unittest.TestCase):
    def fixture(self, decision_dir="docs/records"):
        ws = Workspace()
        self.addCleanup(ws.cleanup)
        ws.write(ws.workspace, "Li+config.md", "LI_PLUS_MODE=clone\nLI_PLUS_BASE_LANGUAGE=日本語\nLI_PLUS_PROJECT_LANGUAGE=日本語\n")
        ws.write(ws.workspace, "AGENTS.md", "# --- Li+ BEGIN (fixture-tag) ---\n")
        ws.seed_coldstart_rule("日本語の起動基準 café 雪")
        ws.write(ws.installed_rules / "model", "probe.md", "日本語本文 café 雪 widget calibration harness\n")
        ws.write(ws.installed_rules / "model", "character_Instance.md", "CHARACTER-MUST-NOT-INJECT")
        ws.write(ws.liplus / decision_dir, "Decision-Structure.md", "# タグ固定の判断 café 雪\n")
        ws.write(ws.liplus / "skills/probe", "SKILL.md", "# タグ固定 skill café 雪\nwidget calibration harness\n")
        ws.binary_source = bytes(range(256)) + "日本語 café 雪".encode("utf-8")
        (ws.liplus / "skills/probe/fixture.bin").write_bytes(ws.binary_source)
        ws.write(ws.shared_memory, "feedback_widgets.md", "---\nname: widget calibration harness\n---\n日本語 memory\n")
        ws.write(ws.shared_memory, "self-evaluation_log.md", "# 自己評価 café 雪\n")
        for args in (("init",), ("add", "."), ("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "commit", "-m", "Fixture"), ("tag", "fixture-tag")):
            subprocess.run(["git", "-C", str(ws.liplus), *args], check=True, capture_output=True)
        ws.write(ws.liplus / decision_dir, "Decision-Structure.md", "WORKING-TREE-MUST-NOT-EMIT\n")
        ws.write(ws.liplus / "skills/probe", "SKILL.md", "WORKING-TREE-MUST-NOT-SCAN\n")
        ws.temp_dir = ws.root / "temp with spaces 雪"
        ws.temp_dir.mkdir()
        return ws

    def ports(self):
        if harness.PWSH:
            yield "pwsh", harness.PWSH
        if os.name == "nt" and shutil.which("powershell"):
            yield "ps5.1", shutil.which("powershell")
        if not harness.PWSH and os.name != "nt":
            harness.require_runtime("pwsh", "Windows source fixture")

    def tar_directories(self):
        """Directory of the first GNU tar and the first bsdtar (the tar Windows ships), None where absent."""
        directories = os.environ.get("PATH", "").split(os.pathsep)
        if os.name == "nt":
            # Seen with Git for Windows 2.53.0.windows.2 (2026-12-29): GNU tar is in usr/bin,
            # and the registered PATH lists only Git's cmd directory.
            exec_path = subprocess.run(["git", "--exec-path"], check=True, capture_output=True, text=True).stdout.strip()
            directories += [str(parent / "usr/bin") for parent in Path(exec_path).parents]
        found = {"GNU tar": None, "bsdtar": None}
        for directory in filter(None, directories):
            tar = shutil.which("tar", path=directory)
            if not tar:
                continue
            version = subprocess.run([tar, "--version"], capture_output=True, text=True, errors="replace").stdout
            for name in found:
                if name in version and found[name] is None:
                    found[name] = directory
        return found

    def run_hook(self, ws, runtime, matcher="startup", wrapper=""):
        command = [runtime, "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass"]
        if wrapper:
            runner = ws.write(ws.root, "runner.ps1", wrapper + "\n$before = (Get-Location).ProviderPath\n& '"
                              + str(harness.HOOKS["codex_ps1"]).replace("'", "''")
                              + "'\n[IO.File]::WriteAllText($env:LIPLUS_FIXTURE_LOCATION, "
                              "[string]($before -ceq (Get-Location).ProviderPath))\n")
            command += ["-File", str(runner)]
        else:
            command += ["-File", str(harness.HOOKS["codex_ps1"])]
        location = ws.root / "location-restored.txt"
        payload = json.dumps({"cwd": str(ws.workspace), "source": matcher, "hook_event_name": "SessionStart"})
        result = subprocess.run(command, input=payload.encode("utf-8"), capture_output=True,
                                env=ws._env_for("codex_ps1", {"TMP": str(ws.temp_dir), "TEMP": str(ws.temp_dir),
                                                               "LIPLUS_FIXTURE_LOCATION": str(location)}), timeout=180)
        self.assertEqual(result.returncode, 0, result.stderr.decode("utf-8", errors="replace"))
        output = json.loads(result.stdout.decode("utf-8"))["hookSpecificOutput"]["additionalContext"]
        if wrapper:
            self.assertEqual(location.read_text(encoding="utf-8"), "True", "hook left the caller in another directory")
        self.assertEqual(list(ws.temp_dir.glob("liplus-tree-*")), [])
        return output

    def test_real_archive_and_unicode_text(self):
        for label, runtime in self.ports():
            for matcher in ("startup", "resume", "clear", "compact"):
                with self.subTest(runtime=label, matcher=matcher):
                    ws = self.fixture()
                    capture = ws.root / "extracted-bytes.txt"
                    wrapper = ("function tar { & $env:LIPLUS_FIXTURE_TAR @args; "
                               "$code = $LASTEXITCODE; "
                               "$bytes = [IO.File]::ReadAllBytes((Join-Path (Get-Location).ProviderPath 'skills/probe/fixture.bin')); "
                               "[IO.File]::WriteAllText($env:LIPLUS_FIXTURE_CAPTURE, [Convert]::ToBase64String($bytes)); "
                               "$global:LASTEXITCODE = $code }")
                    with patch.dict(os.environ, {"LIPLUS_FIXTURE_TAR": shutil.which("tar"), "LIPLUS_FIXTURE_CAPTURE": str(capture)}):
                        output = self.run_hook(ws, runtime, matcher, wrapper)
                    self.assertEqual(base64.b64decode(capture.read_text(encoding="utf-8")), ws.binary_source)
                    self.assertIn("日本語本文 café 雪", output)
                    self.assertIn("LI_PLUS_BASE_LANGUAGE=日本語", output)
                    anchor = next(body for title, body in emitted_sections(output) if "Cold-start Synthesis (" in title)
                    self.assertIn("日本語の起動基準 café 雪", anchor)
                    self.assertNotIn("CHARACTER-MUST-NOT-INJECT", output)
                    self.assertNotIn("WORKING-TREE-MUST-NOT", output)
                    if matcher == "startup":
                        self.assertIn("タグ固定の判断 café 雪", output)
                        self.assertIn("自己評価 café 雪", output)
                        overlap = promotion_section(output)
                        self.assertIn("skills/probe/SKILL.md", overlap)
                        self.assertIn(".codex/rules/model/probe.md", overlap)

    def test_extraction_with_either_tar_first_on_path(self):
        # #2435: the hook resolves `tar` through PATH, so each tar is put first in turn.
        directories = self.tar_directories()
        for label, runtime in self.ports():
            for name, directory in directories.items():
                with self.subTest(runtime=label, tar=name):
                    if directory is None:
                        if os.name == "nt" and name == "bsdtar":
                            self.fail("bsdtar not found on Windows")
                        self.skipTest(f"{name} not found")
                    ws = self.fixture()
                    with patch.dict(os.environ, {"PATH": directory + os.pathsep + os.environ["PATH"]}):
                        output = self.run_hook(ws, runtime)
                    self.assertNotIn("liplus-source-unresolved", output)
                    self.assertIn("タグ固定の判断 café 雪", output)
                    self.assertNotIn("WORKING-TREE-MUST-NOT", output)

    def test_tree_from_an_earlier_tag_passes_the_source_check(self):
        # A tag cut before the index moved under docs/records/ carries it at the
        # top-level docs/ path; the extraction check and the head read accept it.
        for label, runtime in self.ports():
            with self.subTest(runtime=label):
                ws = self.fixture(decision_dir="docs")
                output = self.run_hook(ws, runtime)
                self.assertNotIn("liplus-source-unresolved", output)
                self.assertIn("タグ固定の判断 café 雪", output)
                self.assertNotIn("WORKING-TREE-MUST-NOT", output)

    def test_failed_git_empty_tar_and_failed_tar_stop_without_working_tree(self):
        wrappers = {
            "git-failure": "function git { if ($args -contains 'archive') { $global:LASTEXITCODE = 7 } else { & $env:LIPLUS_FIXTURE_GIT @args } }",
            "empty-tar": "function tar { $global:LASTEXITCODE = 0 }",
            "failed-tar": "function tar { $global:LASTEXITCODE = 9 }",
        }
        for label, runtime in self.ports():
            for failure, wrapper in wrappers.items():
                with self.subTest(runtime=label, failure=failure):
                    ws = self.fixture()
                    with patch.dict(os.environ, {"LIPLUS_FIXTURE_GIT": shutil.which("git")}):
                        output = self.run_hook(ws, runtime, wrapper=wrapper)
                    self.assertIn("reason=liplus-source-unresolved", output)
                    self.assertIn("extraction failed", output)
                    self.assertIn("日本語本文 café 雪", output)
                    self.assertIn("LI_PLUS_BASE_LANGUAGE=日本語", output)
                    self.assertNotIn("WORKING-TREE-MUST-NOT", output)
                    self.assertNotIn("LI_PLUS_UPDATE_STATUS=unnecessary", output)

    def test_no_sentinel_keeps_existing_fallback(self):
        for label, runtime in self.ports():
            with self.subTest(runtime=label):
                ws = self.fixture()
                (ws.workspace / "AGENTS.md").unlink()
                output = self.run_hook(ws, runtime)
                self.assertIn("WORKING-TREE-MUST-NOT-EMIT", output)
                self.assertNotIn("liplus-source-unresolved", output)

    def test_unresolvable_tag_stops_without_working_tree(self):
        # The wrapper hides git from the lookup the hook makes before calling it.
        hide_git = ("function Get-Command { if ($args[0] -ceq 'git') { return }; "
                    "Microsoft.PowerShell.Core\\Get-Command @args }")
        cases = {
            "missing-tag": ("missing-tag", "", "missing-tag is not in the liplus-language clone. To get it, "
                            "run from the workspace root: git -C liplus-language fetch --tags\n"),
            "no-git": ("fixture-tag", hide_git, "fixture-tag is known, but git was not found, so its source "
                       "cannot be read. Install git or put it on PATH.\n"),
            "no-repository": ("fixture-tag", "", "fixture-tag is known, but git cannot read liplus-language as a "
                              "repository of its own. To see what git finds there, run from the workspace root: "
                              "git -C liplus-language rev-parse --show-toplevel\n"),
        }
        for label, runtime in self.ports():
            for case, (tag, wrapper, diagnostic) in cases.items():
                with self.subTest(runtime=label, case=case):
                    ws = self.fixture()
                    ws.write(ws.workspace, "AGENTS.md", f"# --- Li+ BEGIN ({tag}) ---\n")
                    if case == "no-repository":
                        (ws.liplus / ".git").rename(ws.root / "moved-git")
                    output = self.run_hook(ws, runtime, wrapper=wrapper).replace("\r\n", "\n")
                    self.assertIn("reason=liplus-source-unresolved", output)
                    self.assertIn("Installed sentinel tag " + diagnostic, output)
                    self.assertIn("日本語本文 café 雪", output)
                    self.assertIn("LI_PLUS_BASE_LANGUAGE=日本語", output)
                    self.assertNotIn("WORKING-TREE-MUST-NOT", output)
                    self.assertNotIn("LI_PLUS_UPDATE_STATUS=unnecessary", output)

    def test_partial_extraction_missing_required_files_stops(self):
        for label, runtime in self.ports():
            for relative in ("docs/records/Decision-Structure.md", "skills/probe/SKILL.md"):
                with self.subTest(runtime=label, missing=relative):
                    ws = self.fixture()
                    wrapper = ("function tar { & $env:LIPLUS_FIXTURE_TAR @args; "
                               "$code = $LASTEXITCODE; "
                               "Remove-Item -LiteralPath (Join-Path (Get-Location).ProviderPath '" + relative + "'); "
                               "$global:LASTEXITCODE = $code }")
                    with patch.dict(os.environ, {"LIPLUS_FIXTURE_TAR": shutil.which("tar")}):
                        output = self.run_hook(ws, runtime, wrapper=wrapper)
                    self.assertIn("reason=liplus-source-unresolved", output)
                    self.assertIn("extraction failed", output)
                    self.assertIn("日本語本文 café 雪", output)
                    self.assertIn("LI_PLUS_BASE_LANGUAGE=日本語", output)
                    self.assertNotIn("WORKING-TREE-MUST-NOT", output)


if __name__ == "__main__":
    unittest.main()
