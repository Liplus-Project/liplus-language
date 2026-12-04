"""Mirror selected docs from origin/main into a local Wiki clone."""

from __future__ import annotations

import argparse
import re
import subprocess
from pathlib import Path
from urllib.parse import unquote

SOURCE_REF = "origin/main"
PAGE_MAP = "docs/wiki/pages.tsv"
SIDEBAR_HEAD = "docs/wiki/_Sidebar-head.md"
SIDEBAR = "_Sidebar.md"
SIDEBAR_BOUNDARY = "**判断構造**"
DECISION_INDEX = "docs/Decision-Structure.md"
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


def page_sources(commit: str, paths: dict[str, str]) -> tuple[dict[str, str], set[str]]:
    pages = {}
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
            if len(columns) != 2:
                raise ValueError(f"{origin}: expected a source path and Wiki slug separated by a tab")
            path, slug = columns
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
            claim(name, f"{path} ({origin})")
            pages[name] = path
    return pages, wiki_only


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


def regular_blob_id(revision: str, path: str) -> bytes | None:
    entry = git("ls-tree", "-z", revision, "--", f":(literal){path}")
    mode_and_id = entry.split(b"\t", 1)[0].split()
    if mode_and_id and mode_and_id[0] in {b"100644", b"100755"}:
        return mode_and_id[2]
    return None


def matches_previous_map(commit: str, name: str, source: str, blob_ids: set[bytes]) -> bool:
    map_changes = git("log", "--first-parent", "--format=%H", commit, "--", PAGE_MAP)
    end = commit
    for start in map_changes.decode("ascii").splitlines():
        # Each map revision applies through the commit before its next change.
        interval = f"{start}..{end}"
        end = f"{start}^"
        map_id = regular_blob_id(start, PAGE_MAP)
        if map_id is None:
            continue
        rows = git("cat-file", "blob", map_id.decode("ascii")).decode("utf-8").splitlines()
        claims = []
        for row in rows:
            path, _, slug = row.partition("\t")
            published_name = f"{slug}.md"
            if not row.startswith("#") and page_key(published_name) == page_key(name):
                claims.append((path, published_name))
        if len(claims) != 1:
            continue
        path, published_name = claims[0]
        if published_name != name or path == source or not is_nested_markdown(path):
            continue
        # The index or another docs path can change ownership without changing the map.
        docs_changes = git("log", "--first-parent", "--format=%H", interval, "--", "docs/")
        for revision in docs_changes.decode("ascii").splitlines() + [start]:
            if regular_blob_id(revision, path) not in blob_ids:
                continue
            try:
                historical_pages, _ = page_sources(revision, source_paths(revision))
            except ValueError:
                continue
            if historical_pages.get(name) == path:
                return True
    return False


def matches_source_history(commit: str, name: str, source: str, wiki_blob: bytes) -> bool:
    objects = set(git(
        "rev-list", "--objects", "--full-history", "--no-object-names", commit, "--",
        f":(literal){source}", f":(literal)docs/{name}",
    ).splitlines())
    lf = wiki_blob.replace(b"\r\n", b"\n")
    candidates = {wiki_blob, lf, lf.replace(b"\n", b"\r\n")}
    blob_ids = {git("hash-object", "--stdin", input=body).strip() for body in candidates}
    return bool(blob_ids & objects) or matches_previous_map(commit, name, source, blob_ids)


def sync(wiki: Path) -> None:
    commit = git("rev-parse", "--verify", f"{SOURCE_REF}^{{commit}}").decode("ascii").strip()
    paths = source_paths(commit)
    pages, wiki_only = page_sources(commit, paths)
    check_wiki(wiki, commit, pages.keys() | wiki_only)
    contents = {name: source_blob(commit, paths, path) for name, path in pages.items()}
    if SIDEBAR_HEAD in paths:
        contents[SIDEBAR] = sidebar_content(wiki, source_blob(commit, paths, SIDEBAR_HEAD))

    updates = {}
    for name, content in contents.items():
        path = wiki / name
        if path.exists():
            previous = path.read_bytes()
            if previous.replace(b"\r", b"") == content.replace(b"\r", b""):
                continue
            source = pages.get(name)
            if source is not None and source.count("/") > 1:
                if not matches_source_history(commit, name, source, previous):
                    raise ValueError(
                        f"Wiki page ownership conflict: existing {name!r} differs from "
                        f"the source history for {source}, docs/{name}, or earlier mappings of {name!r}"
                    )
        updates[path] = content

    for path, content in updates.items():
        path.write_bytes(content)
        print(f"TO_COPY {path.name}")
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
