"""Asserts that each `skills/<name>/SKILL.md` in this checkout carries a `layer:` key
inside its frontmatter.

Claim source: `Li+update.md` 4c.3 and 4x.2 (stale skill removal), mirrored in
`docs/C.-Update.md`. Those steps take a `layer:` key in a target `SKILL.md` frontmatter
as the mark of a Li+-placed skill and delete only marked directories.

Intent: keep that mark on Li+ skills, so the stale removal still reaches a Li+ skill
whose source is later removed (#2233).

The same mark is checked on each `procedures/*.md` in this checkout (#2353): `Li+update.md`
4c.3a and 4x.2a take a `layer:` key in a procedure file's frontmatter as the mark of a
Li+-placed file, and delete only marked files.

Observed here: the frontmatter block between the opening and closing `---` lines of
each `skills/*/SKILL.md` in this checkout holds a line starting with `layer:` and a
non-empty value after it. A `layer:` line in the body does not count.
"""

from __future__ import annotations

import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def frontmatter_lines(text: str) -> list[str] | None:
    """Return the frontmatter lines, or None when no closed frontmatter opens the file."""
    lines = text.split("\n")
    if not lines or lines[0].strip() != "---":
        return None
    for index, line in enumerate(lines[1:], start=1):
        if line.strip() == "---":
            return lines[1:index]
    return None


def layer_value(text: str) -> str | None:
    """Return the frontmatter `layer` value, or None when the key is absent."""
    lines = frontmatter_lines(text)
    if lines is None:
        return None
    for line in lines:
        if line.startswith("layer:"):
            return line[len("layer:") :].strip()
    return None


class SkillLayerFrontmatterTest(unittest.TestCase):
    def test_every_skill_frontmatter_carries_a_layer_key(self) -> None:
        paths = sorted((ROOT / "skills").glob("*/SKILL.md"))
        self.assertNotEqual(paths, [])
        for path in paths:
            with self.subTest(skill=path.parent.name):
                value = layer_value(path.read_text(encoding="utf-8"))
                self.assertIsNotNone(value)
                self.assertNotEqual(value, "")

    def test_every_procedure_frontmatter_carries_a_layer_key(self) -> None:
        paths = sorted((ROOT / "procedures").glob("*.md"))
        self.assertNotEqual(paths, [])
        for path in paths:
            with self.subTest(procedure=path.name):
                value = layer_value(path.read_text(encoding="utf-8"))
                self.assertIsNotNone(value)
                self.assertNotEqual(value, "")

    def test_extractor_reads_the_frontmatter_only(self) -> None:
        cases = {
            "in_frontmatter": ("---\nname: x\nlayer: L2-evolution\n---\nbody\n", "L2-evolution"),
            "absent": ("---\nname: x\n---\nbody\n", None),
            "body_only": ("---\nname: x\n---\nlayer: L2-evolution\n", None),
            "no_frontmatter": ("layer: L2-evolution\n", None),
            "unclosed": ("---\nname: x\nlayer: L2-evolution\n", None),
            "empty_value": ("---\nname: x\nlayer:\n---\n", ""),
        }
        for name, (text, expected) in cases.items():
            with self.subTest(case=name):
                self.assertEqual(layer_value(text), expected)


if __name__ == "__main__":
    unittest.main()
