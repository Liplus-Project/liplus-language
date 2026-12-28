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
Call `search` with `graph_expand: true`. Read `graph_results` and `cited_results` apart from `results`, as candidates for related material. Open the source of each one that bears on the question, judging a `graph_results` entry by its relation (the edge kinds in `graph_path`) and a `cited_results` entry by its title and the items citing it (`cited_by`).
Query order:
1. Verbatim first. When the wording of the rule or line in question is at hand, pass that wording unchanged as the query. Do not paraphrase it into a topic.
2. Topic query = supplementary, only when the verbatim query does not land.
3. gh search after both.
`git log -S` (pickaxe) confirms a commit already found; it is not a retrieval path.
Decision Structure entries (wiki kebab-case `<topic>.md`, indexed via `docs/records/Decision-Structure.md`) are RAG-indexed and reach the retrieval path by design. For an entry whose index row also links a section under `docs/`, read that section instead of the wiki page. Query the past-judgment graph (state-form entries + supersede/depend/conflict edges) before forming a new judgment.
Do not skip retrieval because "the answer feels obvious". Verify.

</judgment-learning>
