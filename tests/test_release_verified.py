"""Observe the verified release publish against a fake gh (docs/requirements/operations.md R-15)."""

from __future__ import annotations

import hashlib
import importlib.util
import json
import re
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts" / "release_verified.py"
WORKFLOWS = ROOT / ".github" / "workflows"

spec = importlib.util.spec_from_file_location("release_verified", SCRIPT)
rv = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rv)

REPO = "o/r"
COMMIT = "a" * 40
OTHER = "b" * 40
CONFIG = b"LI_PLUS_REPO=https://github.com/o/r\n"
CONFIG_SHA = hashlib.sha256(CONFIG).hexdigest()
TAG = "build-2026-12-15.3"
TITLE = "v9.9.9"
RECORD_URL = f"https://github.com/{REPO}/issues/7#issuecomment-55"


def record_body(commit: str = COMMIT, digest: str = CONFIG_SHA, verdict: str = "passed") -> str:
    return f"result\ncommit: {commit}\nLi+config.md: {digest}\nverdict: {verdict}\n— Claude Lin\n"


class FakeGh:
    def __init__(self, *, body=None, labels=("acceptance",), candidate=COMMIT, author="MEMBER",
                 tag_at=COMMIT, existing=(), config=CONFIG, upload_digest=None):
        self.body = record_body() if body is None else body
        self.labels = labels
        self.candidate = candidate
        self.author = author
        self.tag_at = tag_at
        self.existing = existing
        self.config = config
        self.upload_digest = upload_digest
        self.calls: list[tuple[str, ...]] = []
        self.drafts: dict[str, bool] = {}

    def __call__(self, *args: str) -> bytes:
        self.calls.append(args)
        path = next(a for a in args if a.startswith("repos/") or a.startswith("https://uploads"))
        out = lambda obj: json.dumps(obj).encode()  # noqa: E731
        if path == f"repos/{REPO}/issues/comments/55":
            return out({"author_association": self.author, "body": self.body,
                        "issue_url": f"https://api.github.com/repos/{REPO}/issues/7", "html_url": RECORD_URL})
        if path == f"repos/{REPO}/issues/7":
            body = f"checklist\ncandidate: {self.candidate}\n" if self.candidate else "checklist\n"
            return out({"number": 7, "labels": [{"name": n} for n in self.labels], "body": body})
        if path.startswith(f"repos/{REPO}/git/matching-refs/tags/"):
            refs = [{"ref": f"refs/tags/{TAG}", "object": {"type": "commit", "sha": self.tag_at}}] if self.tag_at else []
            return out(refs)
        if path.startswith(f"repos/{REPO}/releases?"):
            return "\n".join(self.existing).encode()
        if path.startswith(f"repos/{REPO}/contents/"):
            assert f"ref={COMMIT}" in path
            return self.config
        if path == f"repos/{REPO}/releases" and "POST" in args:
            assert "-F" in args and "draft=true" in args
            self.drafts["1"] = True
            return out({"id": 1})
        if path.startswith("https://uploads.github.com/"):
            return out({} if self.upload_digest == "" else {"digest": self.upload_digest or f"sha256:{CONFIG_SHA}"})
        if path == f"repos/{REPO}/releases/1":
            if "PATCH" in args:
                self.drafts["1"] = False
                return out({"draft": False, "html_url": "https://github.com/o/r/releases/x"})
            if "DELETE" in args:
                self.drafts.pop("1")
                return b""
            return str(self.drafts.get("1", False)).lower().encode()
        raise AssertionError(f"unexpected gh call: {args}")

    def steps(self) -> list[str]:
        names = []
        for args in self.calls:
            if "POST" in args and f"repos/{REPO}/releases" in args:
                names.append("draft")
            elif any(a.startswith("https://uploads") for a in args):
                names.append("attach")
            elif "PATCH" in args:
                names.append("publish")
            elif "DELETE" in args:
                names.append("delete")
        return names


class ReleaseVerifiedTest(unittest.TestCase):
    def run_release(self, gh: FakeGh):
        with tempfile.TemporaryDirectory() as tmp:
            return rv.release(gh, REPO, Path(tmp), TAG, TITLE, RECORD_URL, log=lambda *_: None)

    def test_a_matching_record_drafts_attaches_then_publishes_as_latest(self):
        gh = FakeGh()
        self.run_release(gh)
        self.assertEqual(gh.steps(), ["draft", "attach", "publish"])
        patch = next(a for a in gh.calls if "PATCH" in a)
        self.assertIn("make_latest=true", patch)
        self.assertEqual(gh.drafts, {"1": False})

    def assert_stops_before_publish(self, gh: FakeGh, reason: str):
        with self.assertRaisesRegex(Exception, reason):
            self.run_release(gh)
        self.assertNotIn("publish", gh.steps())
        self.assertEqual(gh.drafts, {})

    def test_a_config_whose_sha256_differs_publishes_nothing(self):
        self.assert_stops_before_publish(FakeGh(config=b"rebuilt\n"), "SHA-256")

    def test_a_tag_on_another_commit_publishes_nothing(self):
        self.assert_stops_before_publish(FakeGh(tag_at=OTHER), "points at")

    def test_a_missing_tag_publishes_nothing(self):
        self.assert_stops_before_publish(FakeGh(tag_at=None), "does not exist")

    def test_an_existing_release_publishes_nothing(self):
        self.assert_stops_before_publish(FakeGh(existing=(TAG,)), "already exists")

    def test_a_record_for_an_earlier_candidate_publishes_nothing(self):
        self.assert_stops_before_publish(FakeGh(candidate=OTHER), "current candidate")

    def test_a_record_off_an_acceptance_issue_publishes_nothing(self):
        self.assert_stops_before_publish(FakeGh(labels=("bug",)), "not labelled acceptance")

    def test_a_record_by_a_non_member_publishes_nothing(self):
        self.assert_stops_before_publish(FakeGh(author="NONE"), "not written by a member")

    def test_a_record_by_a_collaborator_publishes(self):
        gh = FakeGh(author="COLLABORATOR")
        self.run_release(gh)
        self.assertEqual(gh.steps(), ["draft", "attach", "publish"])

    def test_a_record_line_missing_or_doubled_or_not_passed_publishes_nothing(self):
        for body, reason in (
            ("commit: " + COMMIT + "\nverdict: passed\n", "Li\\+config.md"),
            (record_body() + "commit: " + COMMIT + "\n", "exactly one \"commit:\""),
            (record_body(verdict="failed"), "verdict"),
        ):
            with self.subTest(reason=reason):
                self.assert_stops_before_publish(FakeGh(body=body), reason)

    def test_an_attachment_with_another_digest_deletes_the_draft(self):
        gh = FakeGh(upload_digest="sha256:" + "0" * 64)
        self.assert_stops_before_publish(gh, "digest")
        self.assertEqual(gh.steps(), ["draft", "attach", "delete"])

    def test_an_attachment_without_a_digest_deletes_the_draft(self):
        gh = FakeGh(upload_digest="")
        self.assert_stops_before_publish(gh, "digest None")
        self.assertEqual(gh.steps(), ["draft", "attach", "delete"])


class ReleaseWorkflowTest(unittest.TestCase):
    def test_the_release_is_started_by_hand_and_takes_no_commit_or_hash_input(self):
        text = (WORKFLOWS / "liplus-release.yml").read_text(encoding="utf-8")
        self.assertRegex(text, r"(?m)^on:\n  workflow_dispatch:")
        inputs = re.findall(r"(?m)^      (\w+):$", text.split("permissions:")[0])
        self.assertEqual(inputs, ["tag", "title", "record"])
        self.assertIn("scripts/release_verified.py", text)

    def test_no_workflow_acts_after_a_release_is_published(self):
        for path in WORKFLOWS.glob("*.yml"):
            with self.subTest(workflow=path.name):
                self.assertNotRegex(path.read_text(encoding="utf-8"), r"(?m)^\s+release:\s*$")


if __name__ == "__main__":
    unittest.main()
