---
layer: L4-operations
---

<memo-issue-claim-order>

# Memo Issue Claim Order

Read right before claiming a memo issue (`rules/operations/main-agent-procedures.md` Memo review, Claim). This file holds only the order of the assignee and comment updates. It runs after `rules/operations/main-agent-procedures.md` Branch and label flow, Assignee read, and only when that read has not stopped the claim; it does not replace that read. An issue taken up by self-trigger (`rules/operations/main-agent-procedures.md` Branch and label flow, Self-trigger) is claimed by steps 1-3 and keeps the assignee.

1. Add yourself as assignee and post a one-line claim comment naming the session reviewing it and a lock deadline.
2. Just before starting, read the comments back. Another session's claim comment earlier than yours, whose lock deadline has not passed -> withdraw.
3. A claim past its lock deadline may be taken over by another session, with its own claim comment.
4. After the review, remove the assignee you added. After a takeover, the new claimer confirms the current owner before removing it.

</memo-issue-claim-order>
