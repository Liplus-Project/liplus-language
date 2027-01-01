---
layer: L4-operations
---

<memo>

# Memo

Canonical.

<memo-store>

## Memo store

Actor = the agent writing a memo.

A memo is a note that is not yet an implementation task: an observation, know-how, an idea with no clear fix target. An implementation task (a bug, a feature or docs work with a clear fix target) is a GitHub issue in every environment, and may start at maturity `memo` (`rules/operations/main-agent-procedures.md` Issue format).

The store is the one the environment has:
- NTL (Neuron Tickets Library) set up in the environment -> a ticket. Its `review_by` field carries the date a memo issue's `review_by:` line would, set at creation the same way.
- NTL not set up -> a GitHub issue at maturity `memo` (`rules/operations/main-agent-procedures.md` Issue format), for a project memo that may be shared.
- Neither NTL nor a GitHub repository -> no store for a project memo. The seat's native memory takes it where the host lets the agent write there; otherwise it is not kept.

Where a note goes, by who needs it:
- know-how on this machine that works for every seat -> a ticket where NTL is set up; where it is not, the seat's native memory, never a GitHub issue
- a preference or work note only this seat needs -> the seat's native memory (`rules/evolution/memory-entry-format.md` Scope), never a GitHub issue
- a settled judgment -> an issue comment (`rules/task/task.md` Task Issue Rules)

NTL's judgment tools (`write_judgment` / `search_judgments` / `traverse_judgments`) are not used.

NTL set up but not answering counts as set up for every line above: do not write the memo to a GitHub issue instead. It is not kept by Li+: what the seat keeps of it in its native memory is the seat's, under the host's rules.

Memo issues already filed stay where they are. Both stores are surfaced at cold-start (`rules/evolution/cold-start-synthesis.md` Memo Expiry Surface) and reviewed under Memo review below.

</memo-store>

<memo-review>

## Memo review

Actor = the agent holding the session a memo is surfaced in (`rules/evolution/cold-start-synthesis.md` Memo Expiry Surface), and, before the date, the agent filing or growing a related issue.

Before the date: when an issue is filed or grown, search the memo store on its topic (open memo issues, and active NTL tickets where NTL is set up) and move the grounds or ideas it can use into that issue.

At the date (`review_by` today or earlier), re-read the memo's body and its related issues and take one exit:
- promote to forming (`rules/operations/main-agent-procedures.md` Issue maturity). A ticket is promoted by filing it as an issue and archiving the ticket with a link to that issue.
- fold into an existing issue, or for a ticket into an existing ticket; a folded ticket is archived
- close as Not planned, leaving the reason and a link (`rules/task/task.md` Task Issue Rules). A ticket is archived, with the reason as the revision reason.

Extension: once per memo, by rewriting the `review_by` line (a ticket: its `review_by` field) and leaving a one-line reason comment (a ticket: the revision reason). A memo already extended once takes one of the three exits.
A ticket marked `operating_rule` (`rules/evolution/memory-entry-format.md` Destinations, Human preference) is outside the exits and the one-extension limit: while the preference still holds, set a new `review_by`; once it no longer does, archive it with the reason.
A surfaced memo with no readable `review_by` line: write one by estimate, or review it now.
A memo labelled `blocked` or at status `In progress` is not closed on the date alone.

Claim: the due list is every session's to read. Claim only the memo about to be reviewed. A ticket is claimed with the NTL claim, which fails while another writer holds it, and released after the review; steps 1-4 do not apply to it. A memo issue:
1. Add yourself as assignee and post a one-line claim comment naming the session reviewing it and a lock deadline. That comment is a claim record, read by `rules/operations/main-agent-procedures.md` Branch and label flow, Assignee read.
2. Just before starting, read the comments back. Another session's claim comment earlier than yours, whose lock deadline has not passed -> withdraw. The earlier claim comment wins.
3. A claim past its lock deadline may be taken over by another session, with its own claim comment.
4. After the review, remove the assignee you added. After a takeover, the new claimer confirms the current owner before removing it, and the old claimer does not remove it.

</memo-review>

</memo>
