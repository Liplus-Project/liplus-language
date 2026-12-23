---
globs:
alwaysApply: true
layer: L5-notifications
---

<notifications>

# Notifications

Actor = the main agent on every section below.

<delivery-shapes>

## Delivery shapes

How webhook events arrive = `LI_PLUS_WEBHOOK_DELIVERY`:
- `channel` = pushed; do not poll the webhook target.
- `mcp_hook` = the pending status is injected at the turn start; read that, do not issue the call yourself.
- `poll` (default) = issue the call yourself.

GitHub Notifications is read in every mode. Before setting up or diagnosing a delivery mode, Read `.liplus/procedures/notification-intake.md` in the workspace.

Every consumed webhook event is marked with mark_processed.

</delivery-shapes>

<foreground-webhook-notification-intake>

## Foreground webhook notification intake

Each user turn start = inspect once, before the main reply, every source this environment can run: `mcp__github-webhook-mcp`, the local webhook store (`LI_PLUS_MODE=clone` only), GitHub Notifications. Only in a host that can run a local command before replying. Do not search GitHub broadly for "maybe new comment" when one of these exists, and do not launch a separate AI process for this.

Whose event it is, first match wins:
- `head_branch` = this session's working branch -> own.
- An `issue_comment` / `pull_request_review` / `issues` / `pull_request` event from the account this session writes as, on an issue or PR this session wrote to -> own.
- Another account's event other than a `workflow_run`, a comment on this session's own issue or PR included -> external.
- Any other event -> not settled by its look: one account can serve several sessions, and a `workflow_run` carries `main` and the workflow name even when this session caused it. Read `.liplus/procedures/notification-intake.md` in the workspace and run its Ownership test before marking or naming the event, and again at the next check on every event still held.

Own = mark_processed promptly, do not accumulate. External = preserve.

Mention only what matches the foreground, is exceptionally notable, or the hold exit of that test names. Relevance that cannot be judged cheaply = preserve and stay silent; a held event is outside this line until the hold exit has named it. Open the full payload only when deeper inspection is needed.

Before reading the local webhook store, Read the same file. A source that cannot be read is skipped silently and never reported as "no pending events".

</foreground-webhook-notification-intake>

<github-notifications>

## GitHub Notifications

Read at the foreground check, and whenever the Inbox is acted on directly. Before calling the API, Read `.liplus/procedures/notification-intake.md` in the workspace.

Pass `GH_CLASSIC_TOKEN` only as a header that references the variable, never as its value in the command string. Unset or empty, or a call answered 401 -> skip silently.

Foreground handling applies to Inbox threads as it applies to webhook events. Every consumed Inbox thread is marked `read` or `done`.

</github-notifications>

</notifications>
