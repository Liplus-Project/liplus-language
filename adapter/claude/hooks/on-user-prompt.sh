#!/bin/bash
# Source: adapter/claude/hooks/on-user-prompt.sh ({LI_PLUS_TAG})
# UserPromptSubmit hook: per-turn Li+ update status re-emit + date-driven surfaces
# on the first turn of a day (#2325) + Trigger Check Gate re-arm + webhook check.
# The gate re-arm is the deterministic firing surface for
# rules/model/trigger-check-gate.md (replaces the retired state-declaration
# substrate; #1493 implements #1413 candidate A).
# Character_Instance is loaded via Claude Code output-styles (system prompt
# residency) and no longer re-notified per turn.
# Source of truth is this file; keep hooks-settings.md reference consistent.
export PATH="$HOME/.local/bin:$PATH"
PROJECT_ROOT="${CLAUDE_PROJECT_DIR:-.}"

# --- Li+ update status re-emit (#1987) ---
# Reads .claude/state/update-status.txt, written by on-session-start.sh when the
# status resolved to needed, and the sentinel tag in .claude/CLAUDE.md. Local
# reads only. The needed marker is re-emitted while the recorded target tag is
# non-empty, the sentinel differs from it, and the sentinel still equals the one
# recorded beside it. Otherwise, and when the file is absent, nothing is emitted.
# No reason string is added: the reason is the existing sentinel-tag axis.
UPDATE_STATE=$(head -n 1 "$PROJECT_ROOT/.claude/state/update-status.txt" 2>/dev/null | tr -d '\r')
RECORDED_TARGET=$(printf '%s' "$UPDATE_STATE" | sed -n 's/^status=needed target=\([^ ]*\) adapter=\([^ ]*\)$/\1/p')
RECORDED_ADAPTER=$(printf '%s' "$UPDATE_STATE" | sed -n 's/^status=needed target=\([^ ]*\) adapter=\([^ ]*\)$/\2/p')
CURRENT_ADAPTER=$(sed -n 's/^# --- Li+ BEGIN (\([^)]*\)) ---.*/\1/p' "$PROJECT_ROOT/.claude/CLAUDE.md" 2>/dev/null | head -n 1)
if [ -n "$RECORDED_TARGET" ] && [ "$CURRENT_ADAPTER" != "$RECORDED_TARGET" ] && [ "$CURRENT_ADAPTER" = "$RECORDED_ADAPTER" ]; then
  echo ""
  echo "━━━ Li+ update status ━━━"
  echo "LI_PLUS_UPDATE_STATUS=needed reason=sentinel-tag(adapter=${CURRENT_ADAPTER:-unknown},target=$RECORDED_TARGET)"
  echo "AI must read Li+config.md and execute Li+update.md walkthrough this session."
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
fi

# --- Date-driven surfaces, first turn of the day (#2325) ---
# The memo expiry, self-evolution observation, promotion tally expiry and memory
# consolidate due surfaces run at session start on every matcher; a session that
# stays open across days with no compact in between would not see them again.
# This turn runs them when this seat (LI_PLUS_AGENT_KEY, default `default`) has
# not run them since the current day began. The day begins at
# LI_PLUS_DAY_BOUNDARY in Li+config.md (local 24-hour HH:MM, default 07:00),
# not at midnight; any turn counts, a human's or a heartbeat's.
#
# The judgment reads this seat's line in .claude/state/date-surfaces-last-run.txt
# (`<key><TAB><local YYYY-MM-DDTHH:MM>`), which every run writes, the session
# start run included, so a day whose session start came after the boundary does
# not run them twice. Each time maps to the day it falls in: its date, one day
# earlier when it is before the boundary. Run when the recorded time falls in an
# earlier day than now, or does not parse, or this seat has no line (no file
# included): a session that took this hook mid-session, or lost the file, has no
# record of today's run. The run writes the line. Other seats' lines are never
# read, so sessions sharing the workspace do not stop each other.
#
# The surfaces are on-session-start.sh's, run by invoking it with the argument
# `date-surfaces`: that file holds their body and writes the record.
#
# The value is read as written (one CR dropped): a value outside 00:00-23:59 is
# named and the default applies, as the webhook value below is (#1804).
DAY_BOUNDARY=$(awk '/^LI_PLUS_DAY_BOUNDARY=/{v = substr($0, 22); sub(/\r$/, "", v); print v; exit}' "$PROJECT_ROOT/Li+config.md" 2>/dev/null)
case "$DAY_BOUNDARY" in
  "") DAY_BOUNDARY="07:00" ;;
  [01][0-9]:[0-5][0-9]|2[0-3]:[0-5][0-9]) ;;
  *)
    echo ""
    echo "━━━ Li+config: unrecognized value ━━━"
    echo "LI_PLUS_DAY_BOUNDARY=$DAY_BOUNDARY is not a 24-hour HH:MM time (00:00-23:59). Falling back to the default (07:00)."
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    DAY_BOUNDARY="07:00"
    ;;
esac
DAY_RECORD_KEY=$(printf '%s' "${LI_PLUS_AGENT_KEY:-default}" | tr '\t\r\n' '___')
DAY_NOW=$(date +%Y-%m-%dT%H:%M 2>/dev/null)
DAY_RECORD_FILE="$PROJECT_ROOT/.claude/state/date-surfaces-last-run.txt"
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
    DATE_SURFACES_OUT=$(bash "$SESSION_START_HOOK" date-surfaces </dev/null 2>/dev/null)
    if [ -n "$DATE_SURFACES_OUT" ]; then
      echo ""
      printf '%s\n' "$DATE_SURFACES_OUT"
    fi
  fi
fi

# --- Webhook notification re-arm ---
# The block carries two separable halves, and LI_PLUS_WEBHOOK_DELIVERY selects
# only the first: who calls the tool, never who handles what arrives.
#   call half     = "Run ... get_pending_status silently", emitted under poll
#                   (default / unset) alone. channel delivers events over the MCP
#                   channel and mcp_hook has a sibling type=mcp_tool entry invoke
#                   the tool directly, so both already replace this half; emitting
#                   it there is the double delivery described below.
#   handling half = the report filter and mark_processed. Nothing replaces it in
#                   any mode. Its firing moment is `each user turn start`
#                   (rules/notifications/notifications.md Foreground webhook
#                   notification intake), and a per-turn hook is the only surface
#                   that can fire a turn boundary - always-on residency is a load
#                   guarantee, not a firing one. Suppressing it alongside the call
#                   half is #1798: events arrived and no surface said what to do
#                   with them.
# The re-arm stays terse and points at the canonical instead of copying it, the
# same shape the Trigger Check Gate re-arm below uses.
#
# `tr -d '\r'` normalises a CRLF-saved Li+config.md, matching both codex ports
# (.sh does the same, .ps1 uses .Trim()). Without it the extracted value is
# `mcp_hook\r`, which fails the byte comparison below, so the reminder text is
# emitted every turn while the mcp_tool hook entry also fires — the double
# delivery hooks-settings.md's mcp_hook setting exists to prevent (#1632 F7).
# Latent rather than live: on a Windows/Git-Bash host both gawk and MSYS command
# substitution drop the CR on their own, so the miss needs a POSIX host.
WEBHOOK_DELIVERY=$(awk -F= '/^LI_PLUS_WEBHOOK_DELIVERY=/{print $2}' "$PROJECT_ROOT/Li+config.md" 2>/dev/null | tr -d '\r')
# Unknown-value surfacing (#1804). A value outside the known set is not a mode,
# and the comparison below silently treats it as poll. What is surfaced is the
# key name and the literal value, not a guess at what was meant: normalising
# `Mcp_Hook` would pass while `mcp-hook` still fell through, so naming the value
# is what closes the whole silent-fallback class rather than its mixed-case part.
# An empty value is not surfaced -- unset is the documented default (docs/B.-Configuration.md
# 未設定 / poll), and the default is the correct behaviour there.
case "$WEBHOOK_DELIVERY" in
  ""|poll|channel|mcp_hook) ;;
  *)
    echo ""
    echo "━━━ Li+config: unrecognized value ━━━"
    echo "LI_PLUS_WEBHOOK_DELIVERY=$WEBHOOK_DELIVERY is not one of: poll / channel / mcp_hook. Values are case-sensitive. Falling back to the default (poll)."
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    ;;
esac

echo ""
echo "━━━ Webhook: check pending notifications ━━━"
if [ "$WEBHOOK_DELIVERY" != "channel" ] && [ "$WEBHOOK_DELIVERY" != "mcp_hook" ]; then
  echo "Run mcp__github-webhook-mcp__get_pending_status silently."
fi
echo "Report only foreground-relevant or notable items."
echo "mark_processed every consumed event; own-operation arrivals promptly."
echo "Intake detail: rules/notifications/notifications.md Foreground webhook notification intake; mark_processed mandate: rules/notifications/notifications.md Delivery shapes (always-on)."
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# --- Trigger Check Gate re-arm (every turn) ---
echo ""
echo "━━━ Trigger Check Gate ━━━"
echo "Character (when Character_Instance is configured): character tone on every human-facing reply, no system voice; name prefix unless the surface transport already carries the speaker (rules/model/absolute.md)."
echo "Full gate (5 axes): rules/model/trigger-check-gate.md (always-on)."
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━"
