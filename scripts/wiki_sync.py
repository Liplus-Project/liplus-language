"""Mirror selected docs from origin/main into a local Wiki clone."""

from __future__ import annotations

import argparse
import hashlib
import re
import subprocess
from pathlib import Path
from urllib.parse import unquote

SOURCE_REF = "origin/main"
PAGE_MAP = "docs/wiki/pages.tsv"
OWNERSHIP_FILE = ".wiki-sync-ownership.tsv"
SHA256 = re.compile(r"[0-9a-fA-F]{64}")
FILENAME_COMPONENT_LIMIT = 255
SIDEBAR_HEAD = "docs/wiki/_Sidebar-head.md"
SIDEBAR = "_Sidebar.md"
SIDEBAR_BOUNDARY = "**判断構造**"
DECISION_INDEX = "docs/records/Decision-Structure.md"
RESERVED_WINDOWS_STEM = re.compile(r"CON|PRN|AUX|NUL|(?:COM|LPT)[1-9¹²³]", re.IGNORECASE)


def git(*args: str, input: bytes | None = None) -> bytes:
    return subprocess.check_output(("git", *args), input=input)


def source_paths(commit: str) -> dict[str, str]:
    paths = {}
    for entry in git("ls-tree", "-rz", commit, "--", "docs/").split(b"\0"):
        if entry:
            metadata, path = entry.split(b"\t", 1)
            mode = metadata.split(b" ", 1)[0]
            paths[path.decode("utf-8")] = mode.decode("ascii")
    return paths


def source_blob(commit: str, paths: dict[str, str], path: str) -> bytes:
    if paths.get(path) not in {"100644", "100755"}:
        raise ValueError(f"{SOURCE_REF}:{path}: expected a regular file")
    return git("show", f"{commit}:{path}")


def page_key(name: str) -> str:
    return name.rstrip(" .").casefold()


def strip_code_notation(text: str) -> str:
    text = re.sub(r"<!--.*?(?:-->|\Z)", "", text, flags=re.DOTALL)
    text = re.sub(
        r"<(pre|code)(?:\s[^>]*)?>.*?(?:</\1\s*>|\Z)",
        "", text, flags=re.DOTALL | re.IGNORECASE,
    )

    visible = []
    fence = ""
    for line in text.splitlines(keepends=True):
        marker = re.fullmatch(r" {0,3}(`{3,}|~{3,})(.*)", line.rstrip("\r\n"))
        if fence:
            if marker and marker[1].startswith(fence) and not marker[2].strip():
                fence = ""
        elif marker:
            fence = marker[1]
        else:
            visible.append(line)

    text = re.sub(r"(?m)^(?: {4}|\t)[^\n]*", "", "".join(visible))
    text = re.sub(r"(?<!`)(`+)(?!`).*?(?<!`)\1(?!`)", "", text, flags=re.DOTALL)
    return text


def decision_slugs(index: str) -> set[str]:
    index = strip_code_notation(index)
    links = re.finditer(
        r"(?<!\\)(?:\\\\)*(?P<image>!?)"
        r"\[(?:\\.|[^\[\]\\\n]|\[[^\[\]\n]*\])*\]"
        r"\(<?https?://[^\s)>]+/wiki/(?P<slug>[^/?#)>\s]+)(?=[?#)>\s])",
        index,
    )
    slugs = set()
    for link in links:
        if link["image"]:
            continue
        target = link["slug"]
        slug = unquote(target, errors="strict")
        if any(character in slug for character in "/\\\0"):
            raise ValueError(f"{DECISION_INDEX}: invalid Wiki slug {target!r}")
        slugs.add(slug)
    return slugs


def is_nested_markdown(path: str) -> bool:
    parts = path.split("/")
    return (
        len(parts) >= 3
        and parts[0] == "docs"
        and all(part not in {"", ".", ".."} for part in parts)
        and "\\" not in path
        and path != SIDEBAR_HEAD
        and path.endswith(".md")
    )


def page_sources(
    commit: str, paths: dict[str, str]
) -> tuple[dict[str, str], set[str], dict[str, str | None]]:
    pages = {}
    mapped = {}
    claims = {}

    def claim(name: str, origin: str) -> None:
        key = page_key(name)
        if key in claims:
            previous_name, previous_origin = claims[key]
            raise ValueError(
                f"Wiki page collision: {previous_name!r} from {previous_origin} "
                f"and {name!r} from {origin}"
            )
        claims[key] = name, origin

    claim(SIDEBAR, "Wiki sidebar")
    wiki_only = {SIDEBAR}
    if DECISION_INDEX in paths:
        index = source_blob(commit, paths, DECISION_INDEX).decode("utf-8")
        for slug in sorted(decision_slugs(index)):
            name = f"{slug}.md"
            claim(name, f"{DECISION_INDEX} ({slug})")
            wiki_only.add(name)

    for path in paths:
        if path.count("/") == 1 and path.endswith(".md"):
            name = path.removeprefix("docs/")
            claim(name, path)
            pages[name] = path

    if PAGE_MAP in paths:
        rows = source_blob(commit, paths, PAGE_MAP).decode("utf-8").splitlines()
        for number, row in enumerate(rows, 1):
            if not row.strip() or row.startswith("#"):
                continue
            origin = f"{PAGE_MAP}:{number}"
            columns = row.split("\t")
            if len(columns) not in {2, 3}:
                raise ValueError(f"{origin}: expected a source path, Wiki slug and optional adoption SHA-256")
            path, slug = columns[:2]
            adoption = columns[2].lower() if len(columns) == 3 else None
            if adoption is not None and not SHA256.fullmatch(adoption):
                raise ValueError(f"{origin}: invalid adoption SHA-256")
            if not is_nested_markdown(path) or paths.get(path) not in {"100644", "100755"}:
                raise ValueError(f"{origin}: invalid or missing Markdown source {SOURCE_REF}:{path}")
            name = f"{slug}.md"
            if (
                not re.fullmatch(r"[\w.-]+", slug)
                or not slug.strip(".")
                or slug.casefold().endswith(".md")
                or slug.endswith(".")
                or RESERVED_WINDOWS_STEM.fullmatch(slug.split(".", 1)[0])
            ):
                raise ValueError(f"{origin}: invalid Wiki slug {slug!r}")
            if (
                len(name.encode("utf-8")) > FILENAME_COMPONENT_LIMIT
                or len(name.encode("utf-16-le")) // 2 > FILENAME_COMPONENT_LIMIT
            ):
                raise ValueError(
                    f"{origin}: Wiki filename exceeds {FILENAME_COMPONENT_LIMIT} "
                    f"UTF-8 bytes or UTF-16 code units: {name!r}"
                )
            claim(name, f"{path} ({origin})")
            pages[name] = path
            mapped[name] = adoption
    return pages, wiki_only, mapped


def check_wiki(wiki: Path, commit: str, owned: set[str]) -> None:
    names = {path.name for path in wiki.iterdir()}
    if (wiki / ".git").exists():
        tracked = git("-C", str(wiki), "ls-files", "-z").decode("utf-8").split("\0")
        present = {page_key(name) for name in names}
        # An index entry can expose a case alias hidden by the working filesystem.
        # A removed file without a surviving alias stays out of the write plan.
        names.update(name for name in tracked if "/" not in name and page_key(name) in present)
    wiki_names = {}
    for name in sorted(names):
        key = page_key(name)
        if key == page_key(OWNERSHIP_FILE) and name != OWNERSHIP_FILE:
            raise ValueError(f"Wiki ownership record collision: {OWNERSHIP_FILE!r} and {name!r}")
        if not key.endswith(".md"):
            continue
        if key in wiki_names:
            raise ValueError(f"Wiki page collision: existing Wiki {wiki_names[key]!r} and {name!r}")
        wiki_names[key] = name

    by_key = {page_key(name): name for name in owned}
    unclassified = []
    for key, name in wiki_names.items():
        expected = by_key.get(key)
        if expected is not None:
            if expected != name:
                raise ValueError(f"Wiki page collision: expected {expected!r} and found Wiki {name!r}")
            path = wiki / name
            if path.is_symlink() or not path.is_file():
                raise ValueError(f"Wiki page {name!r} is not a regular file")
        else:
            unclassified.append(name)
    if unclassified:
        for name in unclassified:
            history = git(
                "log", "--diff-filter=AD", "--format=%H", "-1", commit, "--", f":(literal)docs/{name}"
            )
            if history:
                reading = "docs/ history present; investigate a former docs page"
            else:
                reading = "no docs/ history at the former top-level path; check the map"
            repair = f"for a Decision Structure entry, repair its missing row in {DECISION_INDEX}"
            print(f"unclassified: {name} ({reading}; {repair})")
        raise ValueError("resolve the unclassified Wiki pages before syncing")


def sidebar_content(wiki: Path, head: bytes) -> bytes:
    path = wiki / SIDEBAR
    lines = path.read_bytes().splitlines(keepends=True) if path.exists() else []
    boundary = SIDEBAR_BOUNDARY.encode("utf-8")
    for number, line in enumerate(lines):
        if line.rstrip(b"\r\n") == boundary:
            return head.replace(b"\r", b"") + b"\n" + b"".join(lines[number:])
    raise ValueError(f"sidebar: {SIDEBAR} has no {SIDEBAR_BOUNDARY!r} line")


def check_wiki_git(wiki: Path, mapped: dict[str, str | None], ownership_exists: bool) -> None:
    if not (wiki / ".git").exists() or (not mapped and not ownership_exists):
        return
    if mapped:
        ignored = subprocess.run(
            ("git", "-C", str(wiki), "check-ignore", "-z", "--stdin"),
            input="".join(f"{name}\0" for name in mapped).encode("utf-8"),
            stdout=subprocess.PIPE,
        )
        if ignored.returncode not in {0, 1}:
            ignored.check_returncode()
        if ignored.stdout:
            names = ignored.stdout.decode("utf-8").rstrip("\0").split("\0")
            raise ValueError(f"Mapped Wiki pages ignored by Git: {', '.join(names)}")
    targets = "".join(f"{name}\0" for name in (*mapped, OWNERSHIP_FILE)).encode("utf-8")
    attributes = git(
        "-C", str(wiki), "check-attr", "-z", "--stdin",
        "text", "eol", "filter", "ident", "working-tree-encoding", "crlf",
        input=targets,
    ).decode("utf-8").rstrip("\0").split("\0")
    for offset in range(0, len(attributes), 3):
        name, attribute, value = attributes[offset : offset + 3]
        if value not in {"unspecified", "unset"}:
            raise ValueError(f"Wiki byte conversion configured: {name!r} has {attribute}={value}")


def read_ownership(path: Path) -> dict[str, str]:
    if path.is_symlink() or (path.exists() and not path.is_file()):
        raise ValueError(f"{path.name}: expected a regular ownership record")
    records = {}
    keys = set()
    if not path.exists():
        return records
    for number, row in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        name, _, digest = row.partition("\t")
        key = page_key(name)
        if (
            not re.fullmatch(r"[\w.-]+\.md", name)
            or not SHA256.fullmatch(digest)
            or key in keys
        ):
            raise ValueError(f"{path.name}:{number}: invalid or duplicate ownership record")
        records[name] = digest.lower()
        keys.add(key)
    return records


def check_mapped_page(
    name: str, source: str, previous: bytes | None, recorded: str | None, adoption: str | None
) -> None:
    prefix = f"Wiki page ownership conflict: {name!r} for {source}"
    if previous is None:
        if recorded is not None or adoption is not None:
            raise ValueError(f"{prefix}: expected Wiki page is missing")
        return
    actual = hashlib.sha256(previous).hexdigest()
    if recorded is not None:
        if actual != recorded:
            raise ValueError(f"{prefix}: Wiki body changed since the recorded sync")
    elif adoption is None:
        raise ValueError(f"{prefix}: existing Wiki page requires explicit SHA-256 adoption")
    elif actual != adoption:
        raise ValueError(f"{prefix}: adoption SHA-256 does not match the existing Wiki body")


def sync(wiki: Path) -> None:
    commit = git("rev-parse", "--verify", f"{SOURCE_REF}^{{commit}}").decode("ascii").strip()
    paths = source_paths(commit)
    pages, wiki_only, mapped = page_sources(commit, paths)
    check_wiki(wiki, commit, pages.keys() | wiki_only)
    contents = {name: source_blob(commit, paths, path) for name, path in pages.items()}
    if SIDEBAR_HEAD in paths:
        contents[SIDEBAR] = sidebar_content(wiki, source_blob(commit, paths, SIDEBAR_HEAD))

    ownership = wiki / OWNERSHIP_FILE
    previous_records = read_ownership(ownership)
    check_wiki_git(wiki, mapped, ownership.exists())
    records = {}
    updates = {}
    for name, content in contents.items():
        path = wiki / name
        previous = path.read_bytes() if path.exists() else None
        if name in mapped:
            check_mapped_page(name, pages[name], previous, previous_records.get(name), mapped[name])
            records[name] = hashlib.sha256(content).hexdigest()
            if previous == content:
                continue
        elif previous is not None and previous.replace(b"\r", b"") == content.replace(b"\r", b""):
            continue
        updates[path] = content

    for path, content in updates.items():
        path.write_bytes(content)
        print(f"TO_COPY {path.name}")
    if records != previous_records:
        record = "".join(f"{name}\t{records[name]}\n" for name in sorted(records))
        ownership.write_bytes(record.encode("utf-8"))
        print(f"OWNERSHIP_UPDATED {OWNERSHIP_FILE}")
    if not updates:
        print("No page copies")
    print(f"SOURCE_COMMIT {commit}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("wiki", type=Path, help="local Wiki clone to update")
    args = parser.parse_args()
    try:
        sync(args.wiki)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"Wiki sync stopped: {error}\n")


if __name__ == "__main__":
    main()
