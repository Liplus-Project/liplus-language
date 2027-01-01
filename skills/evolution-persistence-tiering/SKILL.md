---
name: evolution-persistence-tiering
description: Invoke when deciding where information that should outlive the session belongs (seat memory, memo store, docs, issue comment, Li+ source) / a write to the seat's native memory is about to happen. Provides the destination routing.
layer: L2-evolution
---

<persistence-tiering>

# Persistence Tiering

seat memory = the agent's native memory. Belongs to the seat, follows the host's rules. Not repo-committed. Not RAG-indexed.
docs  = project information. Repo-committed or on the repository's GitHub surface (issue judgment comments). RAG-indexed.
Before writing = decide destination. Destinations = `rules/evolution/memory-entry-format.md` Destinations.
The self-improvement records (`rules/evolution/memory-entry-format.md` Scope) have a fixed place and are not routed here.

<write-time-trigger>

## Write-time trigger

Fires immediately before a write to the seat's native memory. Carries the destination check of `Memory_Write_Autonomy` (`adapter/claude/CLAUDE.md` / `adapter/codex/AGENTS.md`).

Fires on a native memory write only. A write whose storage another rule already fixes — the self-improvement records, the cluster tally (`.liplus/procedures/promotion-tally.md`) — does not fire it, and the signals below are not read to classify that write.

Judgment signals:
- **Not seat memory**: design judgment, requirements, spec-class guidance -> `docs/` or an issue judgment comment; a settled judgment -> an issue judgment comment; semantic duplicate of `rules/` / `skills/` / `docs/` / issue judgment comments / wiki -> link to it instead; know-how on this machine that works for every seat -> where `rules/operations/main-agent-procedures.md` Memo store sends it
- **Seat memory**: a preference or work note only this seat needs, and what Memo store sends here
- **Ambiguous** between this seat and every seat -> seat memory. Whether every seat needs it is settled by `rules/evolution/promotion-judgment.md`, not at write time. A preference or rule the human stated is outside this line: `rules/evolution/memory-entry-format.md` Destinations, Human preference settles it at write time.

Routing after judgment:
- seat memory -> write it, under the host's rules
- other destination -> write it there instead

</write-time-trigger>

</persistence-tiering>
