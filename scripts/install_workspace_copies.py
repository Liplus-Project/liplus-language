"""Install the workspace copies specified by Li+update.md 4c.0 / 4x.0c.

Covers the Claude rules, both hosts' skills and the shared procedure files.
The Codex rules mirror has its own installer (install_codex_rules.py).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import uuid


# Installed root -> source directory and the layout of the files it holds.
PROCEDURES = {".liplus/procedures": ("procedures", "*.md")}
HOSTS = {
    "claude": {".claude/rules": ("rules", "**/*.md"),
               ".claude/skills": ("skills", "*/SKILL.md"), **PROCEDURES},
    "codex": {".agents/skills": ("skills", "*/SKILL.md"), **PROCEDURES},
}
# User owned; Li+update.md 4c.2 handles it apart from the copies.
EXCLUDED = {".claude/rules": {"model/character_Instance.md"}}
STATE = ".liplus/state"
RECORD = "workspace-copies.json"
STATE_IGNORE = b"# Li+ local state, not version-controlled.\n*\n!.gitignore\n"


class InstallationBlocked(ValueError):
    def __init__(self, reason: str, files: list | None = None):
        super().__init__(reason)
        self.files = files or []


def digest(content: bytes) -> str:
    return hashlib.sha256(content).hexdigest()


def has_layer(content: bytes) -> bool:
    """Frontmatter carrying `layer:` marks a file Li+ placed."""
    lines = content.decode("utf-8-sig", errors="replace").splitlines()
    if not lines or lines[0].rstrip() != "---":
        return False
    for line in lines[1:]:
        if line.rstrip() == "---":
            return False
        if re.match(r"layer\s*:", line):
            return True
    return False


def real(path: Path) -> str:
    return os.path.normcase(os.path.realpath(path))


def inside(path: Path, workspace: Path) -> bool:
    base = real(workspace)
    return os.path.commonpath([base, real(path)]) == base if (
        os.path.splitdrive(base)[0] == os.path.splitdrive(real(path))[0]) else False


def linked(root: Path, relative: str) -> bool:
    """True when a link below the root redirects this file elsewhere."""
    return real(root / relative) != os.path.normcase(os.path.join(os.path.realpath(root),
                                                                *relative.split("/")))


def read(path: Path) -> bytes | None:
    return path.read_bytes() if path.exists() else None


def listing(base: Path, pattern: str, excluded: set) -> list:
    if not base.is_dir():
        return []
    found = (path.relative_to(base).as_posix() for path in base.glob(pattern) if path.is_file())
    return sorted(relative for relative in found if relative not in excluded)


def load_record(content: bytes | None) -> dict:
    if content is None:
        return {}
    try:
        data = json.loads(content.decode("utf-8"))
        valid = data["version"] == 1
        for entry in data["roots"].values():
            valid = valid and isinstance(entry["tag"], str)
            for relative, value in entry["files"].items():
                path = PurePosixPath(relative)
                valid = (valid and path.as_posix() == relative and not path.is_absolute()
                         and ".." not in path.parts and path.suffix == ".md"
                         and not re.search(r'[\\:]', relative)
                         and re.fullmatch(r"[0-9a-f]{64}", value) is not None)
        if valid:
            return data["roots"]
    except (ValueError, KeyError, TypeError, AttributeError):
        pass
    raise InstallationBlocked("The ownership record is unreadable")


def write_checked(path: Path, content: bytes) -> None:
    path.write_bytes(content)
    if path.read_bytes() != content:
        raise OSError("Read-back differs: " + str(path))


def make_parents(path: Path, created: list) -> None:
    missing = []
    parent = path.parent
    while not parent.exists():
        missing.append(parent)
        parent = parent.parent
    for directory in reversed(missing):
        directory.mkdir()
        created.append(directory)


def install(source: Path, workspace: Path, host: str, tag: str, approve: tuple = ()) -> dict:
    if not workspace.is_dir():
        raise InstallationBlocked("The workspace does not exist")
    state = workspace / STATE
    record_path = state / RECORD
    if not inside(state, workspace) or linked(state, RECORD):
        raise InstallationBlocked("The state directory is linked elsewhere")
    old_record = read(record_path)
    roots = dict(load_record(old_record))

    originals: dict = {}  # workspace-relative path -> bytes on disk (None = absent)
    changes: dict = {}  # workspace-relative path -> new bytes (None = remove)
    overwritten = []  # replaced though different, with no record telling an edit from an old version
    released = []  # edited, retired from the source, approved: stays as the user's
    conflicts = []
    for name, (directory, pattern) in HOSTS[host].items():
        root = workspace / name
        excluded = EXCLUDED.get(name, set())
        desired = {relative: (source / directory / relative).read_bytes()
                   for relative in listing(source / directory, pattern, excluded)}
        if not desired:
            raise InstallationBlocked("The source has no " + directory)
        if not inside(root, workspace):
            conflicts.append({"path": name, "kind": "linked"})
            continue
        first = name not in roots
        if first:
            owned = {}
            # No record yet: `layer:` is the only mark of a copy Li+ placed.
            retired = {relative for relative in listing(root, pattern, excluded)
                       if relative not in desired and not linked(root, relative)
                       and has_layer((root / relative).read_bytes())}
        else:
            owned = roots[name]["files"]
            retired = set(owned) - set(desired)
        for relative in sorted(set(desired) | retired):
            path = root / relative
            key = name + "/" + relative
            if linked(root, relative) or (path.exists() and not path.is_file()):
                conflicts.append({"path": key, "kind": "linked"})
                continue
            existing = read(path)
            target = desired.get(relative)
            if existing == target:
                continue
            if existing is not None:
                if relative in owned:
                    kind = "edited" if digest(existing) != owned[relative] else None
                elif first and has_layer(existing):
                    kind = None
                    if target is not None:
                        overwritten.append(key)
                else:
                    kind = "unowned"
                if kind and key not in approve:
                    conflicts.append({"path": key, "kind": kind})
                    continue
                if kind and target is None:
                    released.append(key)
                    continue
            originals[key] = existing
            changes[key] = target
        roots[name] = {"tag": tag, "files": {
            relative: digest(content) for relative, content in sorted(desired.items())}}
    if conflicts:
        raise InstallationBlocked("Files need a decision before the update", conflicts)

    new_record = (json.dumps({"version": 1, "roots": dict(sorted(roots.items()))}, indent=2)
                  + "\n").encode("utf-8")
    report = {"status": "unchanged", "tag": tag,
              "written": sorted(key for key, content in changes.items() if content is not None),
              "removed": sorted(key for key, content in changes.items() if content is None),
              "overwritten_without_record": sorted(overwritten),
              "released": sorted(released), "backup": None}
    if not changes and new_record == old_record:
        return report

    created: list = []
    touched = []
    backup = state / ("workspace-copies-backup-" + uuid.uuid4().hex)
    temporary = state / (RECORD + "." + uuid.uuid4().hex)
    try:
        make_parents(record_path, created)
        ignore = state / ".gitignore"
        if not ignore.exists():
            write_checked(ignore, STATE_IGNORE)
        saved = {key: content for key, content in originals.items() if content is not None}
        for key, content in saved.items():
            # Without the leading dot: Claude Code loads a nested `.claude/skills/` once it works on
            # files there (https://code.claude.com/docs/en/skills, read 2026-12-27).
            target = backup / key.lstrip(".")
            target.parent.mkdir(parents=True, exist_ok=True)
            write_checked(target, content)
        if saved:
            if old_record is not None:
                write_checked(backup / RECORD, old_record)
            report["backup"] = str(backup)
        for key, content in changes.items():
            path = workspace / key
            if read(path) != originals[key]:
                raise OSError("Changed by another writer during the update: " + key)
            make_parents(path, created)
            touched.append(key)
            if content is None:
                path.unlink()
            else:
                write_checked(path, content)
        write_checked(temporary, new_record)
        if read(record_path) != old_record:
            raise OSError("The ownership record changed during the update")
        temporary.replace(record_path)
    except BaseException as error:
        unrestored = []
        for key in reversed(touched):
            path = workspace / key
            try:
                if originals[key] is None:
                    if path.exists():
                        path.unlink()
                else:
                    write_checked(path, originals[key])
            except OSError:
                unrestored.append({"path": key, "kind": "unrestored"})
        if temporary.exists():
            temporary.unlink()
        for directory in reversed(created):
            try:
                directory.rmdir()
            except OSError:
                pass  # still holds something, the state directory's backup included
        if unrestored:
            raise InstallationBlocked("Rollback is incomplete; restore from " + str(backup),
                                      unrestored) from error
        raise
    for key in report["removed"]:
        name = next(root for root in HOSTS[host] if key.startswith(root + "/"))
        for parent in (workspace / key).parents:
            if parent == workspace / name:
                break
            try:
                parent.rmdir()
            except OSError:
                break  # holds a file that is not Li+'s
    report["status"] = "installed"
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--workspace", type=Path, required=True)
    parser.add_argument("--host", choices=sorted(HOSTS), required=True)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--approve", action="append", default=[], metavar="PATH",
                        help="a reported edited / unowned path the human agreed to give up")
    args = parser.parse_args()
    try:
        report = install(args.source, args.workspace, args.host, args.tag, tuple(args.approve))
    except (ValueError, OSError) as error:
        print(json.dumps({"status": "blocked", "reason": str(error),
                          "files": getattr(error, "files", [])}, indent=2))
        return 1
    print(json.dumps(report, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
