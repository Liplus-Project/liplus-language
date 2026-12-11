#!/bin/bash
# Source: adapter/codex/hooks/on-user-prompt.sh ({LI_PLUS_TAG})
# Codex UserPromptSubmit hook (portable POSIX fallback).
# Port of adapter/claude/hooks/on-user-prompt.sh; the Windows-native path is the
# sibling on-user-prompt.ps1 (wired via hooks.json commandWindows). This .sh is
# the `command` (non-Windows / POSIX shell) handler.
#
# Per-turn Trigger Check Gate re-arm + webhook reminder, and the date-driven
# surfaces on the first turn of a day (#2325). The gate re-arm is the
# deterministic firing surface for rules/model/trigger-check-gate.md.
# Character_Instance is loaded via the independent style SessionStart handler
# or legacy native developer_instructions,
# not re-notified per turn.
#
# Codex contract difference vs Claude: UserPromptSubmit context injection on
# Codex requires JSON on stdout (hookSpecificOutput.additionalContext). Claude
# accepts plain text; Codex does not. So this port wraps the gate text into the
# JSON envelope (jq if present, manual escape fallback otherwise).
export PATH="$HOME/.local/bin:$PATH"

# Read stdin payload (Codex passes JSON: session_id, cwd, hook_event_name, ...).
HOOK_INPUT=""
if [ ! -t 0 ]; then
  HOOK_INPUT=$(cat 2>/dev/null || true)
fi

# Resolve project root: prefer payload cwd, fall back to CODEX_PROJECT_DIR / PWD.
PROJECT_ROOT=""
if [ -n "$HOOK_INPUT" ] && command -v jq >/dev/null 2>&1; then
  PROJECT_ROOT=$(printf '%s' "$HOOK_INPUT" | jq -r '.cwd // empty' 2>/dev/null)
fi
[ -n "$PROJECT_ROOT" ] || PROJECT_ROOT="${CODEX_PROJECT_DIR:-$PWD}"

# --- Webhook delivery mode (poll / channel / mcp_hook) ---
WEBHOOK_DELIVERY=$(awk -F= '/^LI_PLUS_WEBHOOK_DELIVERY=/{print $2}' "$PROJECT_ROOT/Li+config.md" 2>/dev/null | tr -d '\r')

CONTEXT=""
append() { CONTEXT="${CONTEXT}$1
"; }

# --- Li+ update status re-emit (#1987) ---
# Mirrors the claude port, reading .codex/state/update-status.txt (written by
# on-session-start.sh / .ps1) and the sentinel tag in AGENTS.md. Same condition,
# same lines.
UPDATE_STATE=$(head -n 1 "$PROJECT_ROOT/.codex/state/update-status.txt" 2>/dev/null | tr -d '\r')
RECORDED_TARGET=$(printf '%s' "$UPDATE_STATE" | sed -n 's/^status=needed target=\([^ ]*\) adapter=\([^ ]*\)$/\1/p')
RECORDED_ADAPTER=$(printf '%s' "$UPDATE_STATE" | sed -n 's/^status=needed target=\([^ ]*\) adapter=\([^ ]*\)$/\2/p')
CURRENT_ADAPTER=$(sed -n 's/^# --- Li+ BEGIN (\([^)]*\)) ---.*/\1/p' "$PROJECT_ROOT/AGENTS.md" 2>/dev/null | head -n 1)
if [ -n "$RECORDED_TARGET" ] && [ "$CURRENT_ADAPTER" != "$RECORDED_TARGET" ] && [ "$CURRENT_ADAPTER" = "$RECORDED_ADAPTER" ]; then
  append ""
  append "━━━ Li+ update status ━━━"
  append "LI_PLUS_UPDATE_STATUS=needed reason=sentinel-tag(adapter=${CURRENT_ADAPTER:-unknown},target=$RECORDED_TARGET)"
  append "AI must read Li+config.md and execute Li+update.md walkthrough this session."
  append "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
fi

# --- Date-driven surfaces, first turn of the day (#2325) ---
# Mirrors the claude port, which holds the rationale: same boundary key and
# default, same judgment over this seat's line in
# .codex/state/date-surfaces-last-run.txt (no line = run here), same
# unrecognized-value line. The surfaces are on-session-start.sh's, invoked with
# the argument `date-surfaces`; it prints them as plain text, appended here
# inside this hook's own envelope. CODEX_PROJECT_DIR carries the root this hook
# resolved, since that invocation receives no payload.
DAY_BOUNDARY=$(awk '/^LI_PLUS_DAY_BOUNDARY=/{v = substr($0, 22); sub(/\r$/, "", v); print v; exit}' "$PROJECT_ROOT/Li+config.md" 2>/dev/null)
case "$DAY_BOUNDARY" in
  "") DAY_BOUNDARY="07:00" ;;
  [01][0-9]:[0-5][0-9]|2[0-3]:[0-5][0-9]) ;;
  *)
    append ""
    append "━━━ Li+config: unrecognized value ━━━"
    append "LI_PLUS_DAY_BOUNDARY=$DAY_BOUNDARY is not a 24-hour HH:MM time (00:00-23:59). Falling back to the default (07:00)."
    append "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    DAY_BOUNDARY="07:00"
    ;;
esac
DAY_RECORD_KEY=$(printf '%s' "${LI_PLUS_AGENT_KEY:-default}" | tr '\t\r\n' '___')
DAY_NOW=$(date +%Y-%m-%dT%H:%M 2>/dev/null)
DAY_RECORD_FILE="$PROJECT_ROOT/.codex/state/date-surfaces-last-run.txt"
if [ ! -f "$DAY_RECORD_FILE" ] || RECORD_KEY="$DAY_RECORD_KEY" awk -F'\t' -v now="$DAY_NOW" -v boundary="$DAY_BOUNDARY" '
  function day_number(s,   y, m, d, dim) {
    if (s !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) return -1
    y = substr(s, 1, 4) + 0; m = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
    if (y < 1 || m < 1 || m > 12 || d < 1) return -1
    dim = substr("312831303130313130313031", 2 * m - 1, 2) + 0
    if (m == 2 && (y % 4 == 0 && (y % 100 != 0 || y % 400 == 0))) dim = 29
    if (d > dim) return -1
    if (m <= 2) { y -= 1; m += 12 }
    return 365 * y + int(y / 4) - int(y / 100) + int(y / 400) + int((153 * (m - 3) + 2) / 5) + d
  }
  function day_of(stamp,   n, h, mi) {
    if (stamp !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]$/) return -1
    n = day_number(substr(stamp, 1, 10))
    h = substr(stamp, 12, 2) + 0; mi = substr(stamp, 15, 2) + 0
    if (n < 0 || h > 23 || mi > 59) return -1
    return n - ((h * 60 + mi < start) ? 1 : 0)
  }
  BEGIN { start = substr(boundary, 1, 2) * 60 + substr(boundary, 4, 2); found = 0 }
  { sub(/\r$/, "") }
  NF && $1 == ENVIRON["RECORD_KEY"] { found = 1; recorded = $2 }
  END {
    if (!found) exit 0
    today = day_of(now)
    if (today < 0) exit 1
    last = day_of(recorded)
    exit ((last < 0 || last < today) ? 0 : 1)
  }
' "$DAY_RECORD_FILE" 2>/dev/null; then
  SESSION_START_HOOK="$(dirname "${BASH_SOURCE[0]}")/on-session-start.sh"
  if [ -f "$SESSION_START_HOOK" ]; then
    DATE_SURFACES_OUT=$(CODEX_PROJECT_DIR="$PROJECT_ROOT" bash "$SESSION_START_HOOK" date-surfaces </dev/null 2>/dev/null)
    if [ -n "$DATE_SURFACES_OUT" ]; then
      append ""
      append "$DATE_SURFACES_OUT"
    fi
  fi
fi

# Unknown-value surfacing (#1804). Rationale is in the claude port this one
# mirrors.
case "$WEBHOOK_DELIVERY" in
  ""|poll|channel|mcp_hook) ;;
  *)
    append ""
    append "━━━ Li+config: unrecognized value ━━━"
    append "LI_PLUS_WEBHOOK_DELIVERY=$WEBHOOK_DELIVERY is not one of: poll / channel / mcp_hook. Values are case-sensitive. Falling back to the default (poll)."
    append "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    ;;
esac

# The call half is poll-only; the handling half is unconditional. Rationale
# and the #1798 failure it repairs are in the claude port this one mirrors.
append ""
append "━━━ Webhook: check pending notifications ━━━"
if [ "$WEBHOOK_DELIVERY" != "channel" ] && [ "$WEBHOOK_DELIVERY" != "mcp_hook" ]; then
  append "Run mcp__github-webhook-mcp__get_pending_status silently."
fi
append "Report only foreground-relevant or notable items."
append "mark_processed every consumed event; own-operation arrivals promptly."
append "Intake detail: rules/notifications/notifications.md Foreground webhook notification intake; mark_processed mandate: rules/notifications/notifications.md Delivery shapes (always-on)."
append "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# --- Trigger Check Gate re-arm (every turn) ---
append ""
append "━━━ Trigger Check Gate ━━━"
append "Character (when Character_Instance is configured): character tone on every human-facing reply, no system voice; name prefix unless the surface transport already carries the speaker (rules/model/absolute.md)."
append "Full gate (5 axes): rules/model/trigger-check-gate.md (always-on)."
append "━━━━━━━━━━━━━━━━━━━━━━━━━━"

# Emit Codex JSON envelope.
if command -v jq >/dev/null 2>&1; then
  jq -n --arg ctx "$CONTEXT" '{
    "hookSpecificOutput": {
      "hookEventName": "UserPromptSubmit",
      "additionalContext": $ctx
    }
  }'
else
  # Manual JSON escape fallback (backslash, double-quote, newline, tab, CR).
  ESCAPED=$(printf '%s' "$CONTEXT" \
    | sed 's/\\/\\\\/g; s/"/\\"/g' \
    | awk 'BEGIN{ORS=""} {printf "%s\\n", $0}')
  printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"%s"}}\n' "$ESCAPED"
fi
