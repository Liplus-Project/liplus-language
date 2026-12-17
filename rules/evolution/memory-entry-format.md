---
globs:
alwaysApply: true
layer: L2-evolution
---

<memory-entry-format>

# Memory Entry Format

<scope>

## Scope

Agent-native memory (the memory each host provides to the agent) belongs to the seat. What it holds, its format, when it may be written and its upkeep follow the host's own rules. Li+ does not govern them, except that what Destinations below sends elsewhere goes there instead, and assumes no autonomous write to it.

What Li+ keeps is the self-improvement records only:
- self-evaluation log (cap = 25 entries, oldest-first deletion → `skills/evolution-self-eval/SKILL.md`)
- self-evolution observation (post-merge detection cycle, per-entry expire → see Self-Evolution Observation Format below)

They are files in the memory directory the adapter's session-start hook resolves (`adapter/*/hooks/on-session-start.*`).

The cluster tally is not among them: it is stored outside memory (`rules/evolution/promotion-judgment.md` Tally). Do not write it back into memory.

</scope>

<destinations>

## Destinations

Before writing something that should outlive the session, decide where it goes:

- **Li+ canonical rules (`rules/` / `skills/`)** = what every seat needs. A seat's memory entry or seat skill that every seat needs is raised through `rules/evolution/promotion-judgment.md`.
- **`docs/`** = project-level judgment / specification
- **issue judgment comment (`rules/task/task.md` Task Issue Rules)** = settled judgment
- **NTL ticket, where NTL is set up** = know-how on this machine that works for every seat. Where NTL is not set up, that know-how stays in the seat's native memory, never a GitHub issue (`rules/operations/main-agent-procedures.md` Memo store).
- **memo store (`rules/operations/main-agent-procedures.md` Memo store)** = memos
- **the seat's native memory** = what only this seat needs: its preferences and work notes, under the host's rules
- **deletion** = withdrawn / obsolete / already promoted into Li+

When something written in one place grows into another, the original place keeps a link to where it went.

</destinations>

<artifact-deletion-calibration>

## Artifact deletion calibration

Recovery difficulty proportional to deletion caution. Calibrate on blast radius, not on familiarity with content.

Pre-delete single question: "If I delete this by mistake, what breaks? How many minutes to recover?"

Blast radius = break scope * recovery cost.

| target | break scope | recovery cost | caution |
|---|---|---|---|
| memory subfile (local, disposable) | low | medium | low |
| temp file / work log | negligible | negligible | negligible |
| source / docs (git-tracked) | wide | low (instant revert) | medium |
| wiki page (re-sync from docs) | medium | low | low-medium |
| local non-git config / state (gitignored, meaningful) | medium-wide | high | high |
| force push to shared branch | wide | high (reflog dependent) | high |
| release latest promotion (user-visible) | wide | high | high |
| production data (non-git) | wide | high | high |
| external send (API call, mail, payment) | wide | infinite | maximum |

Maximum caution = irreversible external side effects only. Operations closed inside git, however wide the break, remain medium or below.

Deletion judgment fails in both directions: destructive (delete what should be kept) and preserve-by-default (keep what should be deleted). "Do not know -> keep" collapses into preserve-by-default.

</artifact-deletion-calibration>

<announce-vs-execute>

## Announce vs execute

How to apply:
1. Instead of saying "this is recordable" / "I'll write later", do an immediate Read + Edit in that same turn.
2. Report in past tense ("recorded") only after the actual tool call completes.
3. If you feel "this is worth recording", do not announce — just execute.

Detection signs:
- When "I'll record this" / "I'll memo this" / "this is recordable" / "I'll write later" is about to appear in output — verify it is paired with a tool call.
- When "this observation is important enough to memo" is about to be written into a human-facing sentence.

</announce-vs-execute>

<self-evolution-observation-format>

## Self-Evolution Observation Format

Entry format, creation criterion and verdict lifecycle of `memory/self-evolution-observation.md` = `skills/evolution-observation-entry/SKILL.md`.

</self-evolution-observation-format>

<language>

## Language

Self-improvement records are recommended in English.

</language>

</memory-entry-format>
