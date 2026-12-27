---
name: evolution-judgment-learning
description: Invoke when the request asks why the project decided or is built a certain way / the request revisits a topic or design choice that may be settled / the request names a past issue, PR or decision as context / the request challenges or proposes changing an existing rule. Retrieves past judgment.
layer: L2-evolution
---

<judgment-learning>

# Judgment Learning

Retrieve past judgment before forming a new judgment.
Source priority:
1. github-rag-mcp `search`, under whatever server name the host registered it = primary when available. Hybrid search over issues, PRs, docs, releases, commit diffs.
2. gh search = fallback when RAG MCP is unavailable. Keyword-first.
Call `search` with `graph_expand: true` and `use_memory: true`. Read `graph_results` apart from `results`, as candidates for related material; open the source of each one whose relation (the edge kinds in `graph_path`) bears on the question.
Query order:
1. Verbatim first. When the wording of the rule or line in question is at hand, pass that wording unchanged as the query. Do not paraphrase it into a topic.
2. Topic query = supplementary, only when the verbatim query does not land.
3. gh search after both.
`git log -S` (pickaxe) confirms a commit already found; it is not a retrieval path.
Decision Structure entries (wiki kebab-case `<topic>.md`, indexed via `docs/records/Decision-Structure.md`) are RAG-indexed and reach the retrieval path by design. For an entry whose index row also links a section under `docs/`, read that section instead of the wiki page. Query the past-judgment graph (state-form entries + supersede/depend/conflict edges) before forming a new judgment.
Do not skip retrieval because "the answer feels obvious". Verify.
Feedback, where the server offers the tools:
- `record_source_use` = only for a source opened, checked and actually used in the judgment or answer, send `selected`, `validated`, `used` with the `trace_id` and `source_id` its search returned.
- `record_outcome` `confirmed` = only when that judgment is later established as right (merge, real-device check, human approval), for the sources recorded as `used`. `trace_id` not at hand -> `memory_history`.
- `record_outcome` `corrected` = when a judgment already sent as `confirmed` turns out wrong, with that receipt's `confirmation_id`. Wrong with no `confirmed` sent -> send nothing.

</judgment-learning>
