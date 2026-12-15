"""Publish a Li+ language release from the commit the acceptance check passed.

Run by .github/workflows/liplus-release.yml (workflow_dispatch):
    python3 scripts/release_verified.py            create, attach, publish
    python3 scripts/release_verified.py cleanup    delete the draft a killed run left

Inputs come from the environment: TAG, TITLE, ACCEPTANCE_RECORD,
GITHUB_REPOSITORY, RUNNER_TEMP. `gh` reads GH_TOKEN itself.

The candidate commit and the SHA-256 of Li+config.md are read from the
acceptance result comment, never taken as inputs. Nothing is built here, and
nothing is published before every match: the release is created as a draft on
the CD-created build tag, Li+config.md is attached, and only then is it
published as Latest. Any failure deletes the draft this run made and exits
non-zero with the reason.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path
from typing import Callable
from urllib.parse import quote

CONFIG = "Li+config.md"
RECORD_AUTHORS = ("OWNER", "MEMBER", "COLLABORATOR")
MARKER = "release-draft-id"

Gh = Callable[..., bytes]


class ReleaseError(Exception):
    pass


def fail(message: str) -> None:
    raise ReleaseError(message)


def read_inputs(tag: str, title: str, record: str) -> dict:
    tag = (tag or "").strip()
    if not re.fullmatch(r"build-\d{4}-\d{2}-\d{2}\.\d+", tag):
        fail(f'the tag is not a CD build tag (build-YYYY-MM-DD.N): "{tag}"')
    title = (title or "").strip()
    if not re.fullmatch(r"v\d+\.\d+\.\d+", title):
        fail(f'the title is not vMAJOR.MINOR.PATCH: "{title}"')
    record = (record or "").strip()
    url = re.fullmatch(r"https://github\.com/([^/]+/[^/]+)/issues/\d+#issuecomment-(\d+)", record)
    if url:
        comment_repo, comment_id = url.group(1), url.group(2)
    elif re.fullmatch(r"\d+", record):
        comment_repo, comment_id = None, record
    else:
        fail(f'the acceptance record is neither a comment URL nor a comment id: "{record}"')
    return {"tag": tag, "title": title, "comment_id": comment_id, "comment_repo": comment_repo}


def _one_line(text: str, key: str) -> str:
    hits = re.findall(rf"^{re.escape(key)}:[ \t]*(.*?)[ \t]*$", text, flags=re.M)
    if len(hits) != 1:
        fail(f'the acceptance record must have exactly one "{key}:" line (found {len(hits)})')
    return hits[0]


def parse_record(body: str) -> dict:
    """The result lines of an acceptance comment (docs/requirements/operations.md R-15):

        commit: <40-digit SHA>
        Li+config.md: <SHA-256>
        verdict: passed
    """
    text = (body or "").replace("\r\n", "\n").replace("\r", "\n")
    commit = _one_line(text, "commit").lower()
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        fail(f'the record\'s commit is not a full 40-digit SHA: "{commit}"')
    digest = re.fullmatch(r"(?:sha256:)?([0-9a-fA-F]{64})", _one_line(text, CONFIG))
    if not digest:
        fail(f'the record\'s "{CONFIG}:" line is not a SHA-256')
    if _one_line(text, "verdict") != "passed":
        fail('the record\'s verdict is not "passed"')
    return {"commit": commit, "config_sha256": digest.group(1).lower()}


def _json(gh: Gh, *args: str):
    return json.loads(gh(*args).decode("utf-8"))


def read_record(gh: Gh, repo: str, comment_id: str, comment_repo: str | None) -> dict:
    if comment_repo and comment_repo.lower() != repo.lower():
        fail(f"the acceptance record is in {comment_repo}, not {repo}")
    try:
        comment = _json(gh, "api", f"repos/{repo}/issues/comments/{comment_id}")
    except Exception as error:  # noqa: BLE001 - any read failure stops the release
        fail(f"the acceptance record comment {comment_id} could not be read in {repo}: {error}")
    if comment.get("author_association") not in RECORD_AUTHORS:
        fail(f"the acceptance record comment {comment_id} was not written by a member of the repository")
    issue_url = str(comment.get("issue_url", ""))
    prefix = f"https://api.github.com/repos/{repo}/issues/"
    if not issue_url.lower().startswith(prefix.lower()):
        fail(f"the acceptance record comment {comment_id} is not on an issue of {repo}")
    issue = _json(gh, "api", issue_url[len("https://api.github.com/"):])
    if issue.get("pull_request"):
        fail(f"the acceptance record comment {comment_id} is on a pull request, not an issue")
    labels = [label.get("name") if isinstance(label, dict) else label for label in issue.get("labels", [])]
    if "acceptance" not in labels:
        fail(f"issue #{issue.get('number')}, which holds the acceptance record, is not labelled acceptance")
    parsed = parse_record(comment.get("body", ""))
    body = str(issue.get("body") or "").replace("\r\n", "\n")
    candidates = re.findall(r"^candidate:[ \t]*([0-9a-fA-F]{40})[ \t]*$", body, flags=re.M)
    if len(candidates) != 1:
        fail(f'issue #{issue.get("number")} must name the current candidate in exactly one "candidate: <40-digit SHA>" line (found {len(candidates)})')
    if parsed["commit"] != candidates[0].lower():
        fail(f"the acceptance record is for {parsed['commit']}, but issue #{issue.get('number')}'s current candidate is {candidates[0].lower()}")
    return {**parsed, "issue": issue.get("number"), "url": comment.get("html_url")}


def tag_commit(gh: Gh, repo: str, tag: str) -> str:
    refs = _json(gh, "api", f"repos/{repo}/git/matching-refs/tags/{tag}")
    ref = next((r for r in refs if r.get("ref") == f"refs/tags/{tag}"), None)
    if ref is None:
        fail(f"the tag {tag} does not exist")
    obj = ref["object"]
    if obj.get("type") == "tag":
        obj = _json(gh, "api", f"repos/{repo}/git/tags/{obj['sha']}")["object"]
    return obj["sha"].lower()


def release(gh: Gh, repo: str, work_dir: Path, tag: str, title: str, record: str, log=print) -> dict:
    inputs = read_inputs(tag, title, record)
    tag, title = inputs["tag"], inputs["title"]
    rec = read_record(gh, repo, inputs["comment_id"], inputs["comment_repo"])
    commit = rec["commit"]
    log(f"acceptance record: {rec['url'] or inputs['comment_id']} (issue #{rec['issue']}), commit {commit}")

    # 1. The tag points at the commit the check passed on.
    at = tag_commit(gh, repo, tag)
    if at != commit:
        fail(f"the tag {tag} points at {at}, the acceptance record is for {commit}")

    # 2. No release (drafts included) carries the tag yet.
    tags = gh("api", "--paginate", f"repos/{repo}/releases?per_page=100", "--jq", ".[].tag_name").decode("utf-8").split()
    if tag in tags:
        fail(f"a release (or draft) for {tag} already exists")

    # 3. Li+config.md at that commit matches the recorded SHA-256.
    content = gh("api", "-H", "Accept: application/vnd.github.raw", f"repos/{repo}/contents/{quote(CONFIG)}?ref={commit}")
    actual = hashlib.sha256(content).hexdigest()
    if actual != rec["config_sha256"]:
        fail(f"{CONFIG} at {commit} has SHA-256 {actual}, the acceptance record says {rec['config_sha256']}")
    log(f"{CONFIG}: SHA-256 matches")
    asset_path = work_dir / CONFIG
    asset_path.write_bytes(content)

    # 4. Draft, attach, then publish as Latest. A failure deletes the draft.
    marker = work_dir / MARKER
    created = _json(
        gh, "api", "--method", "POST", f"repos/{repo}/releases",
        "-f", f"tag_name={tag}", "-f", f"name={title}",
        "-F", "draft=true", "-F", "generate_release_notes=true",
    )
    marker.write_text(str(created["id"]), encoding="utf-8")
    try:
        url = f"https://uploads.github.com/repos/{repo}/releases/{created['id']}/assets?name={quote(CONFIG)}"
        asset = _json(gh, "api", "--method", "POST", "-H", "Content-Type: application/octet-stream", url, "--input", str(asset_path))
        if asset.get("digest") and asset["digest"] != f"sha256:{rec['config_sha256']}":
            fail(f"the attached {CONFIG} has digest {asset['digest']}, expected sha256:{rec['config_sha256']}")
        log(f"attached {CONFIG}")
        published = _json(gh, "api", "--method", "PATCH", f"repos/{repo}/releases/{created['id']}", "-F", "draft=false", "-f", "make_latest=true")
        if published.get("draft") is not False:
            fail(f"the release {tag} is still a draft after publishing")
        marker.unlink(missing_ok=True)
        log(f"published {published.get('html_url') or tag} as Latest")
        return published
    except Exception:
        try:
            cleanup(gh, repo, work_dir, log)
        except Exception as error:  # noqa: BLE001
            log(f"the draft could not be deleted here (the workflow's cleanup step retries): {error}")
        raise


def cleanup(gh: Gh, repo: str, work_dir: Path, log=print) -> bool:
    """Deletes the draft this run created, if one is left. A published release is never touched."""
    marker = work_dir / MARKER
    if not marker.exists():
        return False
    release_id = marker.read_text(encoding="utf-8").strip()
    draft = gh("api", f"repos/{repo}/releases/{release_id}", "--jq", ".draft").decode("utf-8").strip() == "true"
    if draft:
        gh("api", "--method", "DELETE", f"repos/{repo}/releases/{release_id}")
        log(f"deleted the draft release {release_id}")
    marker.unlink(missing_ok=True)
    return draft


def run_gh(*args: str) -> bytes:
    result = subprocess.run(("gh", *args), capture_output=True)
    if result.returncode != 0:
        raise RuntimeError(result.stderr.decode("utf-8", "replace").strip() or f"gh exited {result.returncode}")
    return result.stdout


def main(argv: list[str]) -> int:
    repo = os.environ["GITHUB_REPOSITORY"]
    work_dir = Path(os.environ.get("RUNNER_TEMP") or ".") / "liplus-release"
    work_dir.mkdir(parents=True, exist_ok=True)
    try:
        if argv[1:2] == ["cleanup"]:
            cleanup(run_gh, repo, work_dir)
        else:
            release(run_gh, repo, work_dir, os.environ.get("TAG", ""), os.environ.get("TITLE", ""), os.environ.get("ACCEPTANCE_RECORD", ""))
    except Exception as error:  # noqa: BLE001 - every stop names its reason
        print(f"release stopped, nothing published: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
