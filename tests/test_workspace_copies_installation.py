"""Fixtures for the workspace copies specified in Li+update.md 4c.0 / 4x.0c.

Runs the installer on temporary directories; whether an agent following
Li+update.md calls it is not observed here.
"""

from pathlib import Path
import json
import os
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import install_workspace_copies as copies
from install_workspace_copies import RECORD, STATE, InstallationBlocked, install


def owned(body):
    return ("---\nname: x\nlayer: L4-operations\n---\n" + body).encode("utf-8")


USER = b"---\nname: mine\n---\nuser text\n"
RULE = ".claude/rules/model/absolute.md"
SKILL = ".claude/skills/task-a/SKILL.md"
PROCEDURE = ".liplus/procedures/memo.md"


class WorkspaceCopiesTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name)
        self.source = self.base / "source"
        self.workspace = self.base / "work space"
        self.workspace.mkdir()
        self.seed("rules/model/absolute.md", "rule 1")
        self.seed("rules/model/character_Instance.md", "character")
        self.seed("skills/task-a/SKILL.md", "a 1")
        self.seed("skills/task-b/SKILL.md", "b 1")
        self.seed("procedures/memo.md", "memo 1")

    def seed(self, relative, body):
        self.put(self.source / relative, owned(body))

    def put(self, path, content):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)

    def user(self, relative, content):
        self.put(self.workspace / relative, content)

    def run_install(self, host="claude", tag="t1", approve=()):
        return install(self.source, self.workspace, host, tag, approve)

    def bytes_of(self, relative):
        return (self.workspace / relative).read_bytes()

    def snapshot(self):
        return {p.relative_to(self.workspace).as_posix(): p.read_bytes() if p.is_file() else None
                for p in self.workspace.rglob("*")}

    def assert_blocked(self, expected, **kwargs):
        before = self.snapshot()
        with self.assertRaises(InstallationBlocked) as caught:
            self.run_install(**kwargs)
        self.assertEqual({f["path"]: f["kind"] for f in caught.exception.files}, expected)
        self.assertEqual(self.snapshot(), before)

    def test_fresh_install_is_byte_identical_recorded_and_repeatable(self):
        self.assertEqual(self.run_install()["status"], "installed")
        self.assertEqual(self.bytes_of(RULE), owned("rule 1"))
        self.assertEqual(self.bytes_of(SKILL), owned("a 1"))
        self.assertEqual(self.bytes_of(PROCEDURE), owned("memo 1"))
        self.assertFalse((self.workspace / ".claude/rules/model/character_Instance.md").exists())
        roots = json.loads(self.bytes_of(STATE + "/" + RECORD))["roots"]
        self.assertEqual(roots[".claude/skills"]["tag"], "t1")
        self.assertEqual(roots[".claude/skills"]["files"]["task-a/SKILL.md"],
                         copies.digest(owned("a 1")))
        before = self.snapshot()
        self.assertEqual(self.run_install()["status"], "unchanged")
        self.assertEqual(self.snapshot(), before)

    def test_update_replaces_unedited_copies_and_removes_retired_ones(self):
        self.run_install()
        self.user(".claude/skills/task-b/notes.txt", b"user note")
        self.user(".claude/skills/mine/SKILL.md", USER)
        self.user(".claude/rules/mine.md", owned("placed by the user after the record"))
        (self.source / "skills/task-b/SKILL.md").unlink()
        self.seed("skills/task-a/SKILL.md", "a 2")
        (self.source / "rules/model/absolute.md").unlink()
        self.seed("rules/task/task.md", "task")
        report = self.run_install(tag="t2")
        self.assertEqual(self.bytes_of(SKILL), owned("a 2"))
        self.assertFalse((self.workspace / ".claude/rules/model").exists())
        self.assertEqual(sorted(p.name for p in (self.workspace / ".claude/skills/task-b").iterdir()),
                         ["notes.txt"])
        self.assertEqual(self.bytes_of(".claude/skills/mine/SKILL.md"), USER)
        self.assertTrue((self.workspace / ".claude/rules/mine.md").exists())
        self.assertEqual((Path(report["backup"]) / "claude/skills/task-a/SKILL.md").read_bytes(),
                         owned("a 1"))
        self.assertEqual(report["overwritten_without_record"], [])

    def test_an_edited_copy_stops_everything_until_approved(self):
        for path in (RULE, SKILL, PROCEDURE):
            with self.subTest(path):
                self.run_install()
                self.user(path, owned("edited"))
                for source in ("rules/model/absolute.md", "skills/task-a/SKILL.md", "procedures/memo.md"):
                    self.seed(source, "new " + path)
                self.assert_blocked({path: "edited"}, tag="t2")
                report = self.run_install(tag="t2", approve=(path,))
                self.assertEqual(self.bytes_of(path), owned("new " + path))
                self.assertEqual((Path(report["backup"]) / path.lstrip(".")).read_bytes(), owned("edited"))

    def test_an_edited_retired_copy_stops_and_approval_leaves_it_to_the_user(self):
        self.run_install()
        path = ".claude/skills/task-b/SKILL.md"
        self.user(path, owned("edited"))
        (self.source / "skills/task-b/SKILL.md").unlink()
        self.assert_blocked({path: "edited"})
        self.assertEqual(self.run_install(approve=(path,))["released"], [path])
        self.assertEqual(self.bytes_of(path), owned("edited"))
        self.assertEqual(self.run_install()["status"], "unchanged")

    def test_first_run_without_a_record_backs_up_and_reports_what_differed(self):
        self.user(SKILL, owned("older or edited"))
        self.user(PROCEDURE, owned("memo 1"))
        self.user(".claude/skills/retired/SKILL.md", owned("retired"))
        self.user(".claude/rules/old/retired.md", owned("retired"))
        self.user(".claude/rules/mine.md", USER)
        self.user(".claude/skills/mine/SKILL.md", USER)
        character = ".claude/rules/model/character_Instance.md"
        self.user(character, owned("custom character"))
        report = self.run_install()
        self.assertEqual(self.bytes_of(SKILL), owned("a 1"))
        self.assertEqual(report["overwritten_without_record"], [SKILL])
        self.assertEqual(report["removed"],
                         [".claude/rules/old/retired.md", ".claude/skills/retired/SKILL.md"])
        backup = Path(report["backup"])
        self.assertEqual((backup / "claude/skills/task-a/SKILL.md").read_bytes(), owned("older or edited"))
        self.assertEqual((backup / "claude/skills/retired/SKILL.md").read_bytes(), owned("retired"))
        self.assertFalse((self.workspace / ".claude/skills/retired").exists())
        self.assertFalse((self.workspace / ".claude/rules/old").exists())
        for path in (".claude/rules/mine.md", ".claude/skills/mine/SKILL.md"):
            self.assertEqual(self.bytes_of(path), USER)
        self.assertEqual(self.bytes_of(character), owned("custom character"))

    def test_a_same_name_file_that_is_not_ours_stops(self):
        self.user(SKILL, USER)
        self.assert_blocked({SKILL: "unowned"})
        (self.workspace / SKILL).unlink()
        self.run_install()
        self.user(".claude/skills/task-c/SKILL.md", owned("placed by the user after the record"))
        self.seed("skills/task-c/SKILL.md", "c 1")
        self.assert_blocked({".claude/skills/task-c/SKILL.md": "unowned"})

    def test_both_hosts_share_the_procedure_record(self):
        self.run_install("claude")
        self.user(PROCEDURE, owned("edited"))
        self.seed("procedures/memo.md", "memo 2")
        self.assert_blocked({PROCEDURE: "edited"}, host="codex", tag="t2")
        self.run_install("codex", "t2", (PROCEDURE,))
        self.assertEqual(self.bytes_of(".agents/skills/task-a/SKILL.md"), owned("a 1"))
        roots = json.loads(self.bytes_of(STATE + "/" + RECORD))["roots"]
        self.assertEqual({name: entry["tag"] for name, entry in roots.items()},
                         {".claude/rules": "t1", ".claude/skills": "t1",
                          ".agents/skills": "t2", ".liplus/procedures": "t2"})
        self.assertEqual(self.run_install("claude", "t2")["written"], [])

    def test_a_failed_write_restores_every_byte(self):
        self.run_install()
        for source in ("rules/model/absolute.md", "skills/task-a/SKILL.md", "procedures/memo.md",
                       "skills/new/SKILL.md"):
            self.seed(source, "next")
        (self.source / "skills/task-b/SKILL.md").unlink()
        before = self.snapshot()
        genuine = Path.replace

        def fail(path, target):
            if Path(target).name == RECORD:
                raise OSError("disk full")
            return genuine(path, target)

        with patch.object(Path, "replace", fail), self.assertRaises(OSError):
            self.run_install(tag="t2")
        after = {key: value for key, value in self.snapshot().items()
                 if "/workspace-copies-backup-" not in key}
        self.assertEqual(after, before)

    def test_an_unreadable_record_or_empty_source_stops(self):
        self.run_install()
        (self.source / "procedures/memo.md").unlink()
        self.assert_blocked({})
        self.seed("procedures/memo.md", "memo 1")
        for broken in (b"{", b'{"version": 1, "roots": {".claude/rules": {"tag": "t", "files": '
                             b'{"../../x.md": "' + b"0" * 64 + b'"}}}}'):
            self.user(STATE + "/" + RECORD, broken)
            self.assert_blocked({})

    def link(self, path, target):
        path.parent.mkdir(parents=True, exist_ok=True)
        if os.name == "nt":
            subprocess.run(["cmd", "/c", "mklink", "/J", str(path), str(target)],
                           check=True, capture_output=True)
        else:
            path.symlink_to(target, target_is_directory=True)

    def test_links_are_not_followed(self):
        outside = self.base / "outside"
        self.put(outside / "SKILL.md", owned("outside"))
        self.link(self.workspace / ".claude/skills/mine", outside)
        self.run_install()  # a linked skill of another name is the user's
        self.assertEqual((outside / "SKILL.md").read_bytes(), owned("outside"))
        self.seed("skills/mine/SKILL.md", "now also distributed")
        self.assert_blocked({".claude/skills/mine/SKILL.md": "linked"})
        self.link(self.workspace / ".agents/skills", outside)
        self.assert_blocked({".agents/skills": "linked"}, host="codex")
        self.assertEqual([p.name for p in outside.iterdir()], ["SKILL.md"])

    def test_command_line_names_the_edited_file(self):
        self.run_install()
        self.user(SKILL, owned("edited"))
        self.seed("skills/task-a/SKILL.md", "a 2")
        command = [sys.executable, str(ROOT / "scripts/install_workspace_copies.py"),
                   "--source", str(self.source), "--workspace", str(self.workspace),
                   "--host", "claude", "--tag", "t2"]
        blocked = subprocess.run(command, capture_output=True, text=True)
        self.assertEqual(blocked.returncode, 1)
        self.assertEqual(json.loads(blocked.stdout)["files"], [{"path": SKILL, "kind": "edited"}])
        done = subprocess.run(command + ["--approve", SKILL], capture_output=True, text=True)
        self.assertEqual((done.returncode, json.loads(done.stdout)["written"]), (0, [SKILL]))

    def test_the_distributed_source_installs_for_both_hosts(self):
        for host in ("claude", "codex"):
            install(ROOT, self.workspace, host, "t1")
        for name in {**copies.HOSTS["claude"], **copies.HOSTS["codex"]}:
            self.assertTrue(any((self.workspace / name).rglob("*.md")), name)


if __name__ == "__main__":
    unittest.main()
