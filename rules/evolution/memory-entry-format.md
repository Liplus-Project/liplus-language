---
globs:
alwaysApply: true
layer: L2-evolution
---

<memory-entry-format>

# Memory Entry Format

<scope>

## Scope

Agent-native memory belongs to the seat: its content, format, timing and upkeep follow the host's own rules. Li+ governs only what Destinations below sends elsewhere, and assumes no autonomous write to it.

Li+ keeps two self-improvement records, recommended in English, in the memory directory the session-start hook resolves (`adapter/*/hooks/on-session-start.*`):
- self-evaluation log -> `skills/evolution-self-eval/SKILL.md`
- self-evolution observation -> `skills/evolution-observation-entry/SKILL.md`

The cluster tally is stored outside memory (`.liplus/procedures/promotion-tally.md`). Do not write it back into memory.

</scope>

<destinations>

## Destinations

Before writing something that should outlive the session, decide where it goes:

- **Li+ source (`rules/` / `skills/`)** = what every seat needs. A seat's memory entry or seat skill that every seat needs is raised through `rules/evolution/promotion-judgment.md`.
- **`docs/`** = project-level judgment / specification
- **issue judgment comment (`rules/task/task.md` Task Issue Rules)** = settled judgment
- **memo store (`rules/operations/main-agent-procedures.md` Memo store)** = memos, know-how on this machine that works for every seat included
- **NTL ticket marked `operating_rule: true`** = a preference or rule the human stated that holds for every seat. Written when heard, without the promotion tally. NTL not set up -> the seat's native memory. Details = Human preference below
- **the seat's native memory** = what only this seat needs: its preferences and work notes
- **deletion** = withdrawn / obsolete / already promoted into Li+

When something written in one place grows into another, the original place keeps a link to where it went.

Human preference:
- It holds for every seat unless the human's words or the situation tie it to this seat or to the work at hand. One so tied is not widened into a ticket.
- Before creating a ticket, search the existing ones for the same topic and add to the one found.
- NTL shows a new connection only a limited number of marked titles (`operating_rule_limit` in `~/.ntl/config.json`, default 10). At the limit, before adding one, merge existing ones, raise one into Li+ rules, or retire one that no longer holds.
- Title = what, and how strongly, no stronger than the human's words. Body = the reason and the human's original words. No reason heard -> write that none was heard. Do not write your own reading as the human's words.

</destinations>

<artifact-deletion-calibration>

## Artifact deletion calibration

Before deleting, ask: "If I delete this by mistake, what breaks, and how long does recovery take?" Caution = break scope * recovery cost, not familiarity with the content:

- **low**: temp files, work logs, memory files (local, disposable)
- **medium or below**: what git restores, such as tracked source / docs, and wiki pages re-synced from docs, however wide the break
- **high**: meaningful local non-git config or state, force push to a shared branch, release Latest promotion, non-git production data
- **maximum**: irreversible external sends only (API call, mail, payment)

A level never waives a confirmation: a published wiki or docs page, a GitHub Release, a git tag, and anything else `rules/operations/operations.md` Operations Rules stops at explicit confirmation is not deleted without it.

"Do not know, so keep" is as much a failure as deleting what should be kept.

</artifact-deletion-calibration>

<announce-vs-execute>

## Announce vs execute

When something is worth recording, write it in that same turn instead of saying it is recordable or will be recorded. Say "recorded" only after the tool call completes.

</announce-vs-execute>

</memory-entry-format>
