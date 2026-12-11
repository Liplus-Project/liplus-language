#!/bin/bash
# Source: adapter/codex/hooks/on-session-start.sh ({LI_PLUS_TAG})
# Codex SessionStart hook (portable POSIX fallback). The Windows-native PRIMARY
# path is the sibling on-session-start.ps1 (wired via hooks.json commandWindows).
# Port of adapter/claude/hooks/on-session-start.sh.
#
# Three responsibilities (the first is Codex-specific):
#   1. RULES INJECTION (Codex-only): read installed .codex/rules/**/*.md
#      and emit them as additionalContext (Codex has no .claude/rules/ always-on
#      folder). #1502 verified design.
#   2. Update-status verification (sentinel tag / config schema / language
#      contract) -> LI_PLUS_UPDATE_STATUS marker.
#   3. Cold-start material gathering with diff-only emission.
#
# Codex contract difference vs Claude: SessionStart context injection requires
# JSON on stdout (hookSpecificOutput.additionalContext). So this port accumulates
# the WHOLE emission into $BUFFER and wraps it once at the end.
#
# Matchers: startup / resume / clear / compact. resume/clear/compact = rules
# re-injection + cold-start anchor + the surfaces outside the diff-only set
# (no diff eval, no update-status re-check).
#
# JSON handling (output wrapping, HOOK_INPUT field extraction, cold-start
# diff-only state read/write) uses Node.js (`node -e`), not an external `jq`
# binary — node is a runtime dependency Codex CLI (like Claude Code) already
# has, so it is a safe assumption. Ported from adapter/claude/hooks/on-session-start.sh
# (#1519); on-session-start.ps1 (Windows-native primary) never depended on jq
# in the first place (PowerShell-native ConvertFrom-Json/ConvertTo-Json). #1526.
export PATH="$HOME/.local/bin:$PATH"

BUFFER=""
emit() { BUFFER="${BUFFER}$1
"; }
emit_section() {
  local banner="$1" body="$2"
  [ -n "$body" ] || return 0
  emit "━━━ $banner ━━━"
  emit "$body"
  emit "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  emit ""
}
flush_json() {
  if command -v node >/dev/null 2>&1; then
    BUFFER="$BUFFER" node -e '
      process.stdout.write(JSON.stringify({
        hookSpecificOutput: { hookEventName: "SessionStart", additionalContext: process.env.BUFFER || "" }
      }) + "\n");
    ' 2>/dev/null && return
  fi
  local esc
  esc=$(printf '%s' "$BUFFER" | sed 's/\\/\\\\/g; s/"/\\"/g' | awk 'BEGIN{ORS=""} {printf "%s\\n", $0}')
  printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' "$esc"
}
sha256_of() {
  local input="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    printf '%s' "$input" | sha256sum | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    printf '%s' "$input" | shasum -a 256 | awk '{print $1}'
  else
    printf ''
  fi
}

# --- stdin / paths ---
HOOK_INPUT=""
if [ ! -t 0 ]; then HOOK_INPUT=$(cat 2>/dev/null || true); fi
PROJECT_ROOT=""
if [ -n "$HOOK_INPUT" ] && command -v node >/dev/null 2>&1; then
  PROJECT_ROOT=$(printf '%s' "$HOOK_INPUT" | node -e '
    let raw = "";
    // Without setEncoding each Buffer chunk is decoded on its own, so a
    // multi-byte character straddling a chunk boundary becomes U+FFFD (#1544).
    process.stdin.setEncoding("utf8");
    process.stdin.on("data", (d) => { raw += d; });
    process.stdin.on("end", () => {
      try {
        const payload = JSON.parse(raw);
        process.stdout.write(String(payload.cwd || ""));
      } catch (e) {
        // leave stdout empty; caller falls back to CODEX_PROJECT_DIR/PWD
      }
    });
  ' 2>/dev/null)
fi
[ -n "$PROJECT_ROOT" ] || PROJECT_ROOT="${CODEX_PROJECT_DIR:-$PWD}"

# LIPLUS_DIR is set after the target repository resolution below (#2250).
STATE_DIR="$PROJECT_ROOT/.codex/state"
STATE_FILE="$STATE_DIR/last-cold-start-emit.json"
ADAPTER_FILE="$PROJECT_ROOT/AGENTS.md"
CONFIG_FILE="$PROJECT_ROOT/Li+config.md"

# Multi-session state partition key (#1811), mirrors the Claude port. Unset
# (the common, single-session-per-workspace case) resolves to the fixed key
# "default" and reproduces the pre-#1811 single-partition behavior exactly.
# See adapter/claude/hooks/on-session-start.sh for the full rationale
# (including why Codex/Claude session identifiers were rejected for this)
# and docs/requirements/adapter.md R-6.
AGENT_KEY="${LI_PLUS_AGENT_KEY:-default}"

# Run mode (#2325). The single argument `date-surfaces` is the
# first-turn-of-the-day run that on-user-prompt.sh starts: only the date-driven
# surfaces are gathered and emitted, as plain text rather than the JSON
# envelope (on-user-prompt.sh wraps its own), the run is recorded, and the hook
# exits (see the Date-driven surfaces block below). No argument = the
# SessionStart run.
DATE_SURFACES_ONLY=0
[ "${1:-}" = "date-surfaces" ] && DATE_SURFACES_ONLY=1
# RULES_ROOT / COLDSTART_MD / DECISION_STRUCTURE are set below, after the
# ref-pinned source extraction (#1982) — they read against SOURCE_ROOT, not
# LIPLUS_DIR, so their assignment has to follow that block.

# --- matcher resolution ---
MATCHER="startup"
if [ -n "$HOOK_INPUT" ]; then
  EXTRACTED=""
  if command -v node >/dev/null 2>&1; then
    EXTRACTED=$(printf '%s' "$HOOK_INPUT" | node -e '
      let raw = "";
      // Without setEncoding each Buffer chunk is decoded on its own, so a
      // multi-byte character straddling a chunk boundary becomes U+FFFD (#1544).
      process.stdin.setEncoding("utf8");
      process.stdin.on("data", (d) => { raw += d; });
      process.stdin.on("end", () => {
        try {
          const payload = JSON.parse(raw);
          const v = payload.matcher || payload.source || payload.session_source || "";
          process.stdout.write(String(v));
        } catch (e) {
          // leave stdout empty; caller falls back to regex extraction
        }
      });
    ' 2>/dev/null)
  fi
  if [ -z "$EXTRACTED" ]; then
    EXTRACTED=$(printf '%s' "$HOOK_INPUT" | sed -n 's/.*"\(matcher\|source\)"[[:space:]]*:[[:space:]]*"\([a-z]*\)".*/\2/p' | head -n 1)
  fi
  case "$EXTRACTED" in
    startup|resume|clear|compact) MATCHER="$EXTRACTED" ;;
  esac
fi

# --- source mode (#2031) ---
# LI_PLUS_MODE decides where the Li+ source is read from, and nothing else: api
# reads the adapter tag's tree from GitHub, clone reads it out of the local
# clone. Everything the hook emits is the same in both modes. Case-sensitive,
# like the other Li+config.md keys read below.
LI_PLUS_MODE_VAL=""
if [ -f "$CONFIG_FILE" ]; then
  LI_PLUS_MODE_VAL=$(sed -n 's/^[[:space:]]*LI_PLUS_MODE[[:space:]]*=[[:space:]]*\(.*\)$/\1/p' "$CONFIG_FILE" | head -n 1 | tr -d '\r' | sed 's/[[:space:]]*$//')
fi

# --- target repository (#2237) ---
# Every GitHub call below asks the repository LI_PLUS_REPO names, so a seat on a
# fork compares against its own tags. Mirrors the claude port, which holds the
# accepted URL forms and the upstream fallback.
LI_PLUS_REPO_SLUG="Liplus-Project/liplus-language"
if [ -f "$CONFIG_FILE" ]; then
  LI_PLUS_REPO_VAL=$(sed -n 's/^[[:space:]]*LI_PLUS_REPO[[:space:]]*=[[:space:]]*\(.*\)$/\1/p' "$CONFIG_FILE" | head -n 1 | tr -d '\r' | sed 's/[[:space:]]*$//')
  REPO_PATH=""
  case "$LI_PLUS_REPO_VAL" in
    [Hh][Tt][Tt][Pp][Ss]://[Gg][Ii][Tt][Hh][Uu][Bb].[Cc][Oo][Mm]/*) REPO_PATH="${LI_PLUS_REPO_VAL#*://*/}" ;;
    [Gg][Ii][Tt]@[Gg][Ii][Tt][Hh][Uu][Bb].[Cc][Oo][Mm]:*) REPO_PATH="${LI_PLUS_REPO_VAL#*:}" ;;
  esac
  REPO_PATH="${REPO_PATH%/}"
  REPO_PATH="${REPO_PATH%.git}"
  case "$REPO_PATH" in
    */*/*|/*|*/|*[!A-Za-z0-9._/-]*) ;;
    */*) LI_PLUS_REPO_SLUG="$REPO_PATH" ;;
  esac
fi
LI_PLUS_REPO_OWNER="${LI_PLUS_REPO_SLUG%%/*}"
LI_PLUS_REPO_NAME="${LI_PLUS_REPO_SLUG#*/}"
# Clone directory (#2250), mirrors the claude port.
LIPLUS_DIR="$PROJECT_ROOT/$LI_PLUS_REPO_NAME"

# ===================================================================
# Date-driven surfaces (shared with on-user-prompt.sh, #2325)
# ===================================================================
# Port of the block of the same name in adapter/claude/hooks/on-session-start.sh,
# which holds the rationale. Memo expiry, self-evolution observation, promotion
# tally expiry and memory consolidate due, and the memory directory two of them
# read, are defined here as functions ahead of every other step, so that one
# body serves the SessionStart run (every matcher) and the first-turn-of-the-day
# run on-user-prompt.sh starts with the argument `date-surfaces`. The body stays
# inside this hook file: native hook trust is granted to a hook file's content
# (adapter/codex/hooks-config.md), and a sourced helper would run outside it.

# A candidate qualifies as MEMORY_DIR only when it holds at least one file that
# some MEMORY_DIR consumer reads. Directory existence alone is not the criterion:
# an empty higher-precedence directory would otherwise shadow a populated
# lower-precedence one and silence every consumer at once.
# The marker set is the files MEMORY_DIR consumers read: the observation surface,
# the index MEMORY.md the consolidate due surface reads (#2165), the per-topic
# entry-file prefixes the promotion detectors scan, plus
# self-evaluation_log.md so that both resolution paths agree on what counts as a
# memory directory. That last member never decides a case in practice: the
# self-eval lookup above scans the same candidate directories, so whenever that
# file exists the primary path has already claimed the directory before this
# check runs.
# The prefixes replace the former flat feedback.md / project.md pair: the host
# auto-memory layout is one memory per file, so a live memory directory holds
# feedback_<topic>.md / project_<topic>.md / reference_<topic>.md /
# user_<topic>.md and neither flat name exists. Matching prefixes rather than any
# *.md is deliberate — an unrelated file must not let a directory claim the slot.
# promotion_tally.md is in the set without being one of them. The tally expiry
# surface resolved through MEMORY_DIR until #2018 and reads its own path now, so a
# tally sitting here has no consumer. The member stays because #2018 holds the
# memory-side resolution unchanged: what its removal would move is where a
# directory holding nothing else resolves, and every consumer of that decision is
# one of the other files. A directory whose only member is a pre-#2018 tally
# therefore still claims the slot.
memory_dir_populated() {
  for markerfile in \
    self-evaluation_log.md \
    self-evolution-observation.md \
    MEMORY.md \
    promotion_tally.md; do
    [ -f "$1/$markerfile" ] && return 0
  done
  for markerglob in "$1"/feedback*.md "$1"/project*.md "$1"/reference*.md "$1"/user*.md; do
    [ -f "$markerglob" ] && return 0
  done
  return 1
}

# Memory directory resolution: the self-evaluation log lookup and the memory
# directory every MEMORY_DIR reader uses (the self-eval head and the promotion
# detectors at session start, the observation and consolidate due surfaces in
# both runs). Sets SELFEVAL_FOUND and MEMORY_DIR.
date_surfaces_resolve_memory() {
# Self-eval head: Codex has no ~/.claude/projects memory; use workspace-local memory/.
SELFEVAL_FOUND=""
for candidate in "$PROJECT_ROOT/memory/self-evaluation_log.md" "$LIPLUS_DIR/memory/self-evaluation_log.md"; do
  [ -f "$candidate" ] && { SELFEVAL_FOUND="$candidate"; break; }
done

# Probe the directory directly when self-evaluation_log.md is absent: the other
# MEMORY_DIR readers (promotion detectors, self-evolution observation surface,
# consolidate due surface) must not be silenced by the absence of an unrelated
# file.
MEMORY_DIR=""
if [ -n "$SELFEVAL_FOUND" ]; then
  MEMORY_DIR=$(dirname "$SELFEVAL_FOUND")
else
  for memcandidate in "$PROJECT_ROOT/memory" "$LIPLUS_DIR/memory"; do
    memory_dir_populated "$memcandidate" && { MEMORY_DIR="$memcandidate"; break; }
  done
fi
}

# Tally path, resolved on its own: the disposition log trim at session start
# reads it ahead of the gather below.
date_surfaces_tally_file() {
# --- promotion tally expiry surface (due / overdue) ---
# Implements rules/evolution/cold-start-synthesis.md "Promotion Tally Expiry
# Surface" (#1894). Port of the same block in adapter/claude/hooks/on-session-start.sh:
#   expires <= today -> "tally expiry reached"
#   expires <  today -> "tally expiry overdue, threshold judgment not taken"
#
# Same treatment as the observation surface (date_surfaces_gather) and for the
# same reasons: NOT registered via register_section (date-driven trigger over a
# content-driven body, so a fingerprint would surface a cluster once and then
# suppress it for the whole period it still needs a judgment), overdue reported
# alone (one item on two axes is noise), empty body = silent skip, lexicographic
# ISO date comparison.
#
# No verdict field is read because the tally format carries none: every outcome
# the Threshold Rules name removes the cluster, so a cluster still written down
# is a judgment not yet taken. The occurrence count is carried on the line
# because it selects the Threshold Rules row that applies.
# Resolution is independent of MEMORY_DIR (#2018). The tally is one counting
# surface per host while a memory directory resolves per workspace, and the
# noise floor is a count: a tally held under MEMORY_DIR gives each workspace a
# count of its own, none of which reaches the floor, and nothing reports the
# split. $HOME/.liplus/ is adapter-neutral on purpose -- under ~/.claude or
# ~/.codex the other adapter reads the file as foreign and is pulled toward
# keeping one of its own, which is that split again. Same path as the claude
# port resolves, which is the point: one host, one tally.
#
# No fallback to the pre-#2018 $MEMORY_DIR/promotion_tally.md: a path that still
# resolves is a path still written to, and a tally written there is counted by
# nobody. The absent file is what tells a caller reaching for the old path.
#
# The resolved path is printed on the body below because no rule names it
# (rules/evolution/promotion-judgment.md Tally leaves the location to the
# adapter), and it is where the agent writes the occurrences this surface
# counts.
TALLY_BODY=""
TALLY_FILE=""
if [ -n "$HOME" ] && [ -f "$HOME/.liplus/tally/promotion_tally.md" ]; then
  TALLY_FILE="$HOME/.liplus/tally/promotion_tally.md"
fi
}

# Gather: sets MEMO_BODY, OBSERVATION_BODY, TALLY_BODY and CONSOLIDATE_BODY.
# Reads MEMORY_DIR (date_surfaces_resolve_memory) and LI_PLUS_REPO_SLUG.
date_surfaces_gather() {
# --- memo expiry surface ---
# Implements rules/evolution/cold-start-synthesis.md "Memo Expiry Surface"
# (#2279, #2292). Two stores are read, each whenever it is present, and each
# skips silently on its own (#2292): memo issues, and NTL tickets.
#
# Memo issues: open issues of the Li+ repository labelled `memo` surface when the
# `review_by: YYYY-MM-DD` line of their body is today or earlier, or when the
# body carries no readable such line. `blocked` and status `In progress` are
# named on the line, since the date alone does not close those.
#
# Read through the REST search API: one call returns body, labels and status.
# The filter is the hook's own code (node), shared in shape with the codex
# ports. The line read as the date is `review_by: ` + a calendar date
# (year 0001-9999), optional trailing spaces or tabs, nothing else; one CR
# before the LF is dropped. Any other shape reads as no line.
#
# Gathered and emitted here, past the anchor and ahead of the non-startup
# exit, rather than in the diff-only gather below that exit.
# Not registered via register_section, like the other date-driven surfaces:
# an unreviewed memo keeps a byte-identical body, and a fingerprint would
# surface it once and suppress it after. Emitted before the non-startup exit,
# so resume / clear / compact / fork carry it too: a restarted session that
# reopens the same conversation arrives as `resume`.
# Silent skip: node absent, or neither store has a memo due or without a date.
MEMO_BODY=""
MEMO_PARTS=""
if command -v node >/dev/null 2>&1; then
  MEMO_TODAY=$(date +%Y-%m-%d 2>/dev/null || echo "")
  MEMO_RAW=$(gh api "search/issues?q=repo:$LI_PLUS_REPO_SLUG+is:issue+is:open+label:memo&per_page=100" 2>/dev/null)
  if [ -n "$MEMO_TODAY" ] && [ -n "$MEMO_RAW" ]; then
    MEMO_LIST=$(printf '%s' "$MEMO_RAW" | MEMO_TODAY="$MEMO_TODAY" node -e '
      let s = "";
      process.stdin.setEncoding("utf8");
      process.stdin.on("data", d => s += d).on("end", () => {
        try {
          const today = String(process.env.MEMO_TODAY || "");
          const valid = (v) => {
            const m = /^([0-9]{4})-([0-9]{2})-([0-9]{2})$/.exec(v);
            if (!m) return false;
            const y = +m[1], mo = +m[2], d = +m[3];
            if (y < 1 || mo < 1 || mo > 12 || d < 1) return false;
            let dim = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][mo - 1];
            if (mo === 2 && y % 4 === 0 && (y % 100 !== 0 || y % 400 === 0)) dim = 29;
            return d <= dim;
          };
          if (!valid(today)) return;
          const res = JSON.parse(s);
          const items = (res.items || []).filter(i => i && (i.labels || []).some(l => l && l.name === "memo"));
          items.sort((a, b) => a.number - b.number);
          const out = [];
          for (const i of items) {
            let due = "";
            for (const raw of String(i.body || "").split("\n")) {
              const m = /^review_by: ([0-9]{4}-[0-9]{2}-[0-9]{2})[ \t]*$/.exec(raw.replace(/\r$/, ""));
              if (m) { due = m[1]; break; }
            }
            let note;
            if (!valid(due)) note = "(no readable review_by line)";
            else if (due <= today) note = "(review_by " + due + ", DUE)";
            else continue;
            const names = (i.labels || []).map(l => l && l.name);
            if (names.includes("blocked")) note += " [blocked]";
            if (i.status && i.status.name === "In progress") note += " [In progress]";
            out.push("  - #" + i.number + " " + i.title + " " + note);
          }
          if (res.incomplete_results === true || (typeof res.total_count === "number" && res.total_count > (res.items || []).length)) {
            out.push("  (first 100 memo issues scanned; more exist)");
          }
          if (out.length && out.some(l => l.startsWith("  - "))) process.stdout.write(out.join("\n"));
        } catch (e) {}
      });
    ' 2>/dev/null)
    if [ -n "$MEMO_LIST" ]; then
      MEMO_PARTS="${LI_PLUS_REPO_SLUG} - memo issues at or past review_by, or without one:
${MEMO_LIST}"
    fi
  fi
  # NTL tickets: active tickets whose `review_by` field is today or earlier,
  # read through the NTL catalogue CLI (`list-tickets --due`, read-only,
  # catalogue fields only). The CLI is `ntlib` on PATH, else the Windows
  # installer's NTL.exe at its default location. An owner on the ticket is
  # its claim, named on the line. A ticket without `review_by` is not read:
  # the library holds more than memos. No CLI, no database, a failing call or
  # nothing due = silent; the memo issue part above is unaffected.
  NTL_LIST_CMD=()
  if command -v ntlib >/dev/null 2>&1; then
    NTL_LIST_CMD=(ntlib list-tickets)
  elif [ -n "${LOCALAPPDATA:-}" ] && [ -f "$LOCALAPPDATA/Programs/Neuron Tickets Library/NTL.exe" ]; then
    NTL_LIST_CMD=("$LOCALAPPDATA/Programs/Neuron Tickets Library/NTL.exe" --list-tickets)
  fi
  if [ -n "$MEMO_TODAY" ] && [ "${#NTL_LIST_CMD[@]}" -gt 0 ]; then
    NTL_RAW=$("${NTL_LIST_CMD[@]}" --due --as-of "$MEMO_TODAY" --sort review_by 2>/dev/null)
    if [ -n "$NTL_RAW" ]; then
      NTL_LIST=$(printf '%s' "$NTL_RAW" | MEMO_TODAY="$MEMO_TODAY" node -e '
        let s = "";
        process.stdin.setEncoding("utf8");
        process.stdin.on("data", d => s += d).on("end", () => {
          try {
            const today = String(process.env.MEMO_TODAY || "");
            const res = JSON.parse(s);
            const out = [];
            for (const t of (Array.isArray(res.tickets) ? res.tickets : [])) {
              if (!t || typeof t.ticket_id !== "string" || t.state !== "active") continue;
              const due = typeof t.review_by === "string" ? t.review_by : "";
              if (!/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(due) || due > today) continue;
              let note = "(review_by " + due + ", DUE)";
              if (typeof t.owner === "string" && t.owner) note += " [claimed by " + t.owner + "]";
              out.push("  - " + t.ticket_id + " " + String(t.title || "") + " " + note);
            }
            if (out.length && typeof res.remaining === "number" && res.remaining > 0) {
              out.push("  (first " + (out.length) + " due tickets listed; more exist)");
            }
            if (out.length) process.stdout.write(out.join("\n"));
          } catch (e) {}
        });
      ' 2>/dev/null)
      if [ -n "$NTL_LIST" ]; then
        MEMO_PARTS="${MEMO_PARTS:+${MEMO_PARTS}
}NTL - memo tickets at or past review_by:
${NTL_LIST}"
      fi
    fi
  fi
  if [ -n "$MEMO_PARTS" ]; then
    MEMO_BODY="${MEMO_PARTS}
Surfacing is observation, not auto-action. The review follows
rules/operations/main-agent-procedures.md Memo review."
  fi
fi

# --- self-evolution observation surface (due / overdue) ---
# Implements rules/evolution/cold-start-synthesis.md "Self-Evolution Observation
# Surface" (#1537). Port of the same block in adapter/claude/hooks/on-session-start.sh:
#   next_check <= today AND verdict_state == pending -> "observation due"
#   expires    <  today AND verdict_state == pending -> "observation overdue,
#                                                       human judgment needed"
#
# Deliberately NOT registered via register_section: the trigger is date-driven
# while the body is content-driven, so an unresolved entry keeps a byte-identical
# body and a fingerprint comparison would surface it once and then suppress it
# for the whole period it still needs attention. Empty body = silent skip.
# An entry past expires is reported as OVERDUE only (overdue carries the
# escalation; reporting it on both axes is noise). Date comparison is
# lexicographic on ISO YYYY-MM-DD, which is order-preserving.
OBSERVATION_BODY=""
OBSERVATION_FILE=""
if [ -n "$MEMORY_DIR" ] && [ -f "$MEMORY_DIR/self-evolution-observation.md" ]; then
  OBSERVATION_FILE="$MEMORY_DIR/self-evolution-observation.md"
fi
if [ -n "$OBSERVATION_FILE" ]; then
  TODAY=$(date +%Y-%m-%d 2>/dev/null || echo "")
  if [ -n "$TODAY" ]; then
    OBSERVATION_LIST=$(awk -v today="$TODAY" '
      function flush(   label) {
        if (name == "") return
        if (state == "pending") {
          label = ""
          if (expires != "" && expires < today) {
            label = "OVERDUE (expires " expires ", human judgment needed)"
          } else if (nextcheck != "" && nextcheck <= today) {
            label = "DUE (next_check " nextcheck ")"
          }
          if (label != "") {
            printf "  - %s: %s%s\n", label, name, (pr == "" ? "" : " [PR #" pr "]")
          }
        }
        name = ""; pr = ""; expires = ""; nextcheck = ""; state = ""
      }
      /^##[[:space:]]+observation:/ {
        flush()
        v = $0
        sub(/^##[[:space:]]+observation:[[:space:]]*/, "", v)
        gsub(/[[:space:]]+$/, "", v)
        name = v
        next
      }
      name != "" && /^[[:space:]]*pr:[[:space:]]*/ {
        v = $0; sub(/^[[:space:]]*pr:[[:space:]]*/, "", v); gsub(/[[:space:]]+$/, "", v); pr = v; next
      }
      name != "" && /^[[:space:]]*expires:[[:space:]]*/ {
        v = $0; sub(/^[[:space:]]*expires:[[:space:]]*/, "", v); gsub(/[[:space:]]+$/, "", v); expires = v; next
      }
      name != "" && /^[[:space:]]*next_check:[[:space:]]*/ {
        v = $0; sub(/^[[:space:]]*next_check:[[:space:]]*/, "", v); gsub(/[[:space:]]+$/, "", v); nextcheck = v; next
      }
      name != "" && /^[[:space:]]*verdict_state:[[:space:]]*/ {
        v = $0; sub(/^[[:space:]]*verdict_state:[[:space:]]*/, "", v); gsub(/[[:space:]]+$/, "", v); state = v; next
      }
      /^##[[:space:]]/ { flush() }
      END { flush() }
    ' "$OBSERVATION_FILE")
    if [ -n "$OBSERVATION_LIST" ]; then
      OBSERVATION_BODY="memory/self-evolution-observation.md - entries whose check window has opened:
${OBSERVATION_LIST}
Surfacing is observation, not auto-action. Verdict transition (settle / revert /
supersede) follows skills/evolution-observation-entry/SKILL.md."
    fi
  fi
fi

date_surfaces_tally_file
if [ -n "$TALLY_FILE" ]; then
  TODAY=$(date +%Y-%m-%d 2>/dev/null || echo "")
  if [ -n "$TODAY" ]; then
    TALLY_LIST=$(awk -v today="$TODAY" '
      function flush(   label) {
        if (name == "") return
        label = ""
        if (expires != "" && expires < today) {
          label = "OVERDUE (expires " expires ", threshold judgment not taken)"
        } else if (expires != "" && expires <= today) {
          label = "DUE (expires " expires ")"
        }
        if (label != "") {
          printf "  - %s: %s [occurrences: %d]\n", label, name, occ
        }
        name = ""; expires = ""; occ = 0; in_occ = 0
      }
      /^##[[:space:]]+cluster:/ {
        flush()
        v = $0
        sub(/^##[[:space:]]+cluster:[[:space:]]*/, "", v)
        gsub(/[[:space:]]+$/, "", v)
        name = v
        next
      }
      name != "" && /^[[:space:]]*expires:[[:space:]]*/ {
        v = $0; sub(/^[[:space:]]*expires:[[:space:]]*/, "", v); gsub(/[[:space:]]+$/, "", v); expires = v; in_occ = 0; next
      }
      # occurrences: opens the counted region; the region closes at the first
      # line that is neither a "- " bullet nor blank, not at every subsequent
      # "- " line. occurrences: and notes: both use "- " bullets, so counting
      # unconditionally double-counts notes: lines into occ.
      #
      # The close condition reads the content of the region itself, not the
      # shape of whatever is placed next: everything inside occurrences: is a
      # "- " bullet, so anything else means the region has ended. Closing on a
      # top-level key: alone left the closing role with the neighbour -- a
      # "<!-- disposition log -->" section placed directly after a cluster
      # whose last field is occurrences: is neither a key: line nor a "##"
      # heading, so its bullets were counted into that cluster (#1958).
      #
      # Blank lines do not close: occurrence bullets are separated by blank
      # lines in practice, and closing there would under-count instead.
      name != "" && /^[[:space:]]*occurrences:[[:space:]]*$/ { in_occ = 1; next }
      name != "" && in_occ && /^[[:space:]]*-[[:space:]]/ { occ++; next }
      name != "" && in_occ && /^[[:space:]]*$/ { next }
      name != "" && in_occ { in_occ = 0 }
      name != "" && /^[^[:space:]]+:/ { in_occ = 0; next }
      /^##[[:space:]]/ { flush() }
      END { flush() }
    ' "$TALLY_FILE")
    if [ -n "$TALLY_LIST" ]; then
      TALLY_BODY="${TALLY_FILE} - clusters whose 3d window has closed:
${TALLY_LIST}
Surfacing is observation, not auto-action. The threshold judgment (issue
creation / merge into an existing promotion-marker issue / deletion) follows
rules/evolution/promotion-judgment.md Threshold Rules."
    fi
  fi
fi

# --- memory consolidate due surface ---
# Implements rules/evolution/cold-start-synthesis.md "Consolidate Due Surface"
# (#2165). Port of the same block in adapter/claude/hooks/on-session-start.sh.
# The firing condition is rules/evolution/memory-entry-format.md
# Consolidate Trigger: 2 weeks since the last consolidate, read off the
# `**Last consolidate run:** <YYYY-MM-DD>` line at the head of the index
# MEMORY.md, and no line = never consolidated, which fires.
#
# Same class as the observation and tally surfaces, for the same reason: NOT
# registered via register_section (date-driven trigger over a content-driven
# body -- an unchanged index keeps a byte-identical body while the window stays
# open, so a fingerprint would surface it once and then suppress it). Empty
# body = silent skip.
#
# Read-only: the hook writes nothing into memory and runs no pass. The pass and
# the line that records it are the agent's; the emission stops once that line
# carries a date fewer than CONSOLIDATE_DAYS days back.
#
# Resolution is MEMORY_DIR, the directory the other memory readers above use.
# Unresolved MEMORY_DIR = silent skip: no memory directory, nothing to
# consolidate. MEMORY.md absent inside a resolved MEMORY_DIR has no line, so it
# is due. Only the head of the index is read -- its first non-blank line, the
# place Consolidate Trigger records the run at: a record line anywhere below it
# is not the record, and the index reads as having no line. A head that is not
# the record line, or whose date does not parse, counts as no line: when the
# last run cannot be read, staying silent is the failure this surface exists to
# remove. A date later than today is not due.
#
# The one head read as a date (#2182) is the ASCII line
# `**Last consolidate run:** YYYY-MM-DD` and nothing else: no space or tab
# ahead of the label, exactly one space after it, nothing after the date, a
# year from 0001 to 9999 and a calendar date. Every other head is no line on
# all three ports, the PowerShell port included, and emits the no-line DUE.
# Each looser reading -- Unicode spaces, a lone CR, a UTF-16 BOM, year 0000 --
# split the ports on identical input in #2181. The bytes are read as UTF-8
# only: a UTF-8 BOM ahead of the first line is dropped and no other BOM is
# interpreted. Lines end at LF only, and one CR before the LF is dropped; any
# other CR stays in the line. BINMODE=1 keeps it there: without it the gawk of
# Git Bash reads input in text mode and drops a CR ahead of each LF before awk
# sees the line, so a line ending in two CRs read as a record (observed with
# GNU Awk 5.3.2 under Git Bash, 2026-10-12, #2182); awks that do not know the
# variable ignore it. A blank line is space and tab only, never
# [[:space:]]: that class follows the host locale (observed with GNU Awk 5.3.2
# under Git Bash, 2026-10-11, #2181: U+3000 matched it with LC_ALL=C.UTF-8 and
# not with no locale variable set). The day difference is taken on awk day
# numbers, a copy of the function the disposition log trim uses, so no
# GNU-only `date -d` is needed. The copy rejects year 0000, which the
# PowerShell port's DateTime cannot hold (years 1 to 9999).
CONSOLIDATE_DAYS=14
CONSOLIDATE_BODY=""
if [ -n "$MEMORY_DIR" ] && [ -d "$MEMORY_DIR" ]; then
  CONSOLIDATE_TODAY=$(date +%Y-%m-%d 2>/dev/null || echo "")
  CONSOLIDATE_INDEX="$MEMORY_DIR/MEMORY.md"
  if [ -n "$CONSOLIDATE_TODAY" ]; then
    CONSOLIDATE_SOURCE="$CONSOLIDATE_INDEX"
    [ -f "$CONSOLIDATE_SOURCE" ] || CONSOLIDATE_SOURCE=/dev/null
    CONSOLIDATE_LINE=$(awk -v today="$CONSOLIDATE_TODAY" -v keep="$CONSOLIDATE_DAYS" \
      -v BINMODE=1 -v bom="$(printf '\357\273\277')" '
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
      BEGIN { found = 0; head = 0; last = "" }
      head { next }
      {
        line = $0
        sub(/\r$/, "", line)
        if (NR == 1 && index(line, bom) == 1) line = substr(line, length(bom) + 1)
        if (line ~ /^[ \t]*$/) next
        head = 1
        if (line ~ /^\*\*Last consolidate run:\*\* [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) {
          last = substr(line, length(line) - 9)
          found = 1
        }
      }
      END {
        now = day_number(today)
        if (now < 0) exit
        n = found ? day_number(last) : -1
        if (n < 0) {
          print "  - DUE (no readable **Last consolidate run:** line)"
        } else if (now - n >= keep) {
          printf "  - DUE (last run %s, %d days ago)\n", last, now - n
        }
      }
    ' "$CONSOLIDATE_SOURCE")
    if [ -n "$CONSOLIDATE_LINE" ]; then
      CONSOLIDATE_BODY="${CONSOLIDATE_INDEX} - memory consolidate is due:
${CONSOLIDATE_LINE}
Surfacing is observation, not auto-action. The pass follows
rules/evolution/memory-entry-format.md Consolidate Trigger."
    fi
  fi
fi
}

# Emit: the four surfaces in this order, each silent on an empty body. Sets
# MEMO_EMITTED / OBSERVATION_EMITTED / TALLY_EMITTED / CONSOLIDATE_EMITTED,
# which the no-new-material marker at session start reads.
date_surfaces_emit() {
MEMO_EMITTED=0
if [ -n "$MEMO_BODY" ]; then
  emit_section "Memo expiry (due)" "$MEMO_BODY"
  MEMO_EMITTED=1
fi

# Emitted before the diff sections so a due/overdue entry is not buried under
# whatever else changed.
OBSERVATION_EMITTED=0
if [ -n "$OBSERVATION_BODY" ]; then
  emit_section "Self-evolution observation (due / overdue)" "$OBSERVATION_BODY"
  OBSERVATION_EMITTED=1
fi

# Emitted next to the observation surface, before the diff sections, for the
# same reason: a closed window must not be buried under whatever else changed.
TALLY_EMITTED=0
if [ -n "$TALLY_BODY" ]; then
  emit_section "Tally expiry (due / overdue)" "$TALLY_BODY"
  TALLY_EMITTED=1
fi

# Emitted next to the two surfaces above, before the diff sections, for the same
# reason: an open consolidate window must not be buried under whatever else
# changed.
CONSOLIDATE_EMITTED=0
if [ -n "$CONSOLIDATE_BODY" ]; then
  emit_section "Memory consolidate (due)" "$CONSOLIDATE_BODY"
  CONSOLIDATE_EMITTED=1
fi
}

# Day record (#2325): {STATE_DIR}/date-surfaces-last-run.txt, one line per
# LI_PLUS_AGENT_KEY, `<key><TAB><local time YYYY-MM-DDTHH:MM>`. Same file
# shape, same key mapping and same read-merge-write as the claude port, which
# holds the rationale; the PowerShell port writes the same bytes.
date_surfaces_record() {
  local record_file="$STATE_DIR/date-surfaces-last-run.txt" record_key record_stamp record_tmp
  record_key=$(printf '%s' "$AGENT_KEY" | tr '\t\r\n' '___')
  record_stamp=$(date +%Y-%m-%dT%H:%M 2>/dev/null)
  [ -n "$record_stamp" ] || return 0
  mkdir -p "$STATE_DIR" 2>/dev/null || return 0
  record_tmp="$record_file.$$"
  {
    [ -f "$record_file" ] && RECORD_KEY="$record_key" awk -F'\t' 'NF && $1 != ENVIRON["RECORD_KEY"]' "$record_file"
    printf '%s\t%s\n' "$record_key" "$record_stamp"
  } > "$record_tmp" 2>/dev/null && mv -f "$record_tmp" "$record_file" 2>/dev/null
  rm -f "$record_tmp" 2>/dev/null
  return 0
}

if [ "$DATE_SURFACES_ONLY" -eq 1 ]; then
  date_surfaces_resolve_memory
  date_surfaces_gather
  date_surfaces_emit
  date_surfaces_record
  printf '%s' "$BUFFER"
  exit 0
fi

# --- guard: liplus source not resolved yet ---
# api mode holds no clone by design, so a missing clone is not "unresolved" there.
if [ "$LI_PLUS_MODE_VAL" != "api" ] && [ ! -d "$LIPLUS_DIR" ]; then
  emit "━━━ Li+ update status ━━━"
  emit "LI_PLUS_UPDATE_STATUS=needed reason=liplus-source-unresolved"
  emit "${LI_PLUS_REPO_NAME} clone not found under workspace root. Run the Li+config / Li+update walkthrough."
  emit "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  flush_json
  exit 0
fi

# ===================================================================
# Ref-pinned source extraction (#1982): skills/ and docs/
# content below resolves against the clone's object database at the
# adapter's OWN installed sentinel tag, not against the clone's working
# tree. The clone's HEAD/working tree is shared with other sessions and
# with Phase 5's USER_REPO dev-checkout of this same repository
# (Li+update.md Phase 5.1), and its position is no longer a resolution
# surface Li+update or this hook may depend on (Li+update.md Phase 3.2).
# ADAPTER_TAG is read from this file's own rendered sentinel, so a
# workspace mid-way between two tags still reads the tag its OWN installed
# hook was generated from, not whatever tag happens to be newest.
# Extraction failure (tag not fetched locally, no git/tar on PATH, or no
# sentinel yet on a pre-Li+update session) falls back to LIPLUS_DIR itself
# — the pre-#1982 behavior — rather than emitting nothing.
ADAPTER_TAG=""
[ -f "$ADAPTER_FILE" ] && ADAPTER_TAG=$(sed -n 's/^# --- Li+ BEGIN (\([^)]*\)) ---.*/\1/p' "$ADAPTER_FILE" | head -n 1)
#
# api mode (#2031): the same tag's tree comes from the GitHub tarball instead of
# the clone, cached at {workspace_root}/.liplus-extract/<tag>/ — the directory
# Li+update.md Phase 3.2 resolves source into in both modes. Mirrors the claude
# port; the rationale for the cache and the partial-then-rename step is there.
SOURCE_ROOT="$LIPLUS_DIR"
if [ "$LI_PLUS_MODE_VAL" = "api" ]; then
  EXTRACT_ROOT="$PROJECT_ROOT/.liplus-extract"
  if [ -n "$ADAPTER_TAG" ] && [ ! -d "$EXTRACT_ROOT/$ADAPTER_TAG" ] && command -v gh >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
    PARTIAL_DIR="$EXTRACT_ROOT/.partial-$$"
    mkdir -p "$PARTIAL_DIR" 2>/dev/null
    if gh api "repos/$LI_PLUS_REPO_SLUG/tarball/$ADAPTER_TAG" 2>/dev/null \
        | tar -xz --strip-components=1 -C "$PARTIAL_DIR" 2>/dev/null \
        && [ -d "$PARTIAL_DIR/rules" ]; then
      mv "$PARTIAL_DIR" "$EXTRACT_ROOT/$ADAPTER_TAG" 2>/dev/null
    fi
    rm -rf "$PARTIAL_DIR" "$EXTRACT_ROOT/$ADAPTER_TAG/.partial-$$" 2>/dev/null
  fi
  if [ -n "$ADAPTER_TAG" ] && [ -d "$EXTRACT_ROOT/$ADAPTER_TAG" ]; then
    SOURCE_ROOT="$EXTRACT_ROOT/$ADAPTER_TAG"
  fi
elif [ -n "$ADAPTER_TAG" ] && [ -e "$LIPLUS_DIR/.git" ] && command -v git >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
  GIT_TREE_TMP=$(mktemp -d 2>/dev/null || echo "/tmp/liplus-tree-$$")
  if git -C "$LIPLUS_DIR" archive "$ADAPTER_TAG" -- skills docs 2>/dev/null | tar -x -C "$GIT_TREE_TMP" 2>/dev/null; then
    SOURCE_ROOT="$GIT_TREE_TMP"
    trap 'rm -rf "$GIT_TREE_TMP" 2>/dev/null' EXIT
  else
    rm -rf "$GIT_TREE_TMP" 2>/dev/null
  fi
fi
RULES_ROOT="$PROJECT_ROOT/.codex/rules"
COLDSTART_MD="$RULES_ROOT/evolution/cold-start-synthesis.md"
RULES_PRESENT=$(node -e '
  const fs = require("fs"), path = require("path");
  try {
    const record = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    if (record.version !== 1 || !record.files || typeof record.files !== "object" ||
        Array.isArray(record.files) ||
        !Object.prototype.hasOwnProperty.call(record.files, "evolution/cold-start-synthesis.md")) throw Error();
    for (const [relative, hash] of Object.entries(record.files)) {
      if (relative.startsWith("/") || relative.includes("\\") || relative.includes(":") ||
          !relative.endsWith(".md") || relative === "model/character_Instance.md" ||
          relative.split("/").some(p => !p || p === "." || p === "..") ||
          typeof hash !== "string" || !/^[0-9a-f]{64}$/.test(hash) ||
          !fs.statSync(path.join(process.argv[2], relative)).isFile()) throw Error();
    }
    process.stdout.write("yes");
  } catch (_) {}
' "$STATE_DIR/liplus-rules.json" "$RULES_ROOT" 2>/dev/null)
if [ "$RULES_PRESENT" != "yes" ]; then
  emit "━━━ Li+ update status ━━━"
  emit "LI_PLUS_UPDATE_STATUS=needed reason=installed-rules-missing"
  emit "Install the .codex/rules mirror through Li+update Phase 4 codex."
  emit "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  flush_json
  exit 0
fi
# The index moved to docs/records/ (#2303); a source tree from an earlier tag
# still carries it at the top-level docs/ path.
DECISION_STRUCTURE="$SOURCE_ROOT/docs/records/Decision-Structure.md"
[ -f "$DECISION_STRUCTURE" ] || DECISION_STRUCTURE="$SOURCE_ROOT/docs/Decision-Structure.md"

# ===================================================================
# RULES INJECTION (Codex-only; substitute for Claude .claude/rules/)
# Runs on EVERY matcher (Codex has no folder-level persistence).
# ===================================================================
if [ -d "$RULES_ROOT" ]; then
  RULE_FILES=$(cd "$PROJECT_ROOT" && find .codex/rules -type f -name '*.md' ! -path '*/model/character_Instance.md' 2>/dev/null | LC_ALL=C sort)
  if [ -n "$RULE_FILES" ]; then
    emit "━━━ Li+ rules (always-on; injected because Codex has no .claude/rules equivalent) ━━━"
    while IFS= read -r rel; do
      [ -n "$rel" ] || continue
      emit "----- $rel -----"
      emit "$(cat "$PROJECT_ROOT/$rel" 2>/dev/null)"
      emit ""
    done <<< "$RULE_FILES"
    emit "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    emit ""
  fi
fi

# ===================================================================
# Language contract values (every matcher)
# ===================================================================
# Issue #1575. Extracted here rather than inside the startup-only block below
# because the values must be in context on every session entry point, the same
# way the always-on rules above are re-injected on every matcher. The
# startup-only axis 3 check reuses what this block resolved.
BASE_LANG=""; PROJ_LANG=""
if [ -f "$CONFIG_FILE" ]; then
  BASE_LANG=$(sed -n 's/^[[:space:]]*LI_PLUS_BASE_LANGUAGE[[:space:]]*=[[:space:]]*\(.*\)$/\1/p' "$CONFIG_FILE" | head -n 1 | tr -d '\r' | sed 's/[[:space:]]*$//')
  PROJ_LANG=$(sed -n 's/^[[:space:]]*LI_PLUS_PROJECT_LANGUAGE[[:space:]]*=[[:space:]]*\(.*\)$/\1/p' "$CONFIG_FILE" | head -n 1 | tr -d '\r' | sed 's/[[:space:]]*$//')
fi

# ===================================================================
# Update sentinel-skip verification (startup only)
# ===================================================================
if [ "$MATCHER" = "startup" ]; then
  UPDATE_REASONS=()

  # axis 1: adapter sentinel tag vs target tag
  # ADAPTER_TAG was already extracted above (ref-pinned source extraction,
  # #1982) — every matcher needs it, not just startup, so it is not
  # re-extracted here.
  LI_PLUS_CHANNEL_VAL=""
  if [ -f "$CONFIG_FILE" ]; then
    LI_PLUS_CHANNEL_VAL=$(sed -n 's/^[[:space:]]*LI_PLUS_CHANNEL[[:space:]]*=[[:space:]]*\(.*\)$/\1/p' "$CONFIG_FILE" | head -n 1 | tr -d '\r')
  fi
  [ -n "$LI_PLUS_CHANNEL_VAL" ] || LI_PLUS_CHANNEL_VAL="release"
  TARGET_TAG=""
  case "$LI_PLUS_CHANNEL_VAL" in
    latest)  TARGET_TAG=$(gh release view --repo "$LI_PLUS_REPO_SLUG" --json tagName --jq '.tagName' 2>/dev/null) ;;
    release) TARGET_TAG=$(gh release list --repo "$LI_PLUS_REPO_SLUG" --limit 1 --json tagName --jq '.[0].tagName' 2>/dev/null) ;;
    tag)
      # api mode has no clone to ask, so it asks the repository URL directly.
      if [ "$LI_PLUS_MODE_VAL" = "api" ]; then
        TAG_REFS=$(git ls-remote --tags --sort=-v:refname "https://github.com/$LI_PLUS_REPO_SLUG" 2>/dev/null)
      else
        TAG_REFS=$(git -C "$LIPLUS_DIR" ls-remote --tags --sort=-v:refname origin 2>/dev/null)
      fi
      TARGET_TAG=$(printf '%s\n' "$TAG_REFS" \
        | awk -F'refs/tags/' 'NF==2 {print $2}' | sed 's/\^{}$//' | head -n 1) ;;
  esac
  if [ -z "$ADAPTER_TAG" ] || [ -z "$TARGET_TAG" ] || [ "$ADAPTER_TAG" != "$TARGET_TAG" ]; then
    UPDATE_REASONS+=("sentinel-tag(adapter=${ADAPTER_TAG:-unknown},target=${TARGET_TAG:-unknown})")
  fi

  # axis 2: config schema canonical
  LEGACY_HIT=""
  if [ -f "$CONFIG_FILE" ]; then
    LEGACY_HIT=$(grep -E '^[[:space:]]*(LI_PLUS_REPOSITORY|USER_REPOSITORY|USER_REPOSITORY_EXECUTION_MODE)[[:space:]]*=|^[[:space:]]*[^#[:space:]][^=]*_EXECUTION_MODE[[:space:]]*=' "$CONFIG_FILE" 2>/dev/null | head -n 3)
  fi
  [ -n "$LEGACY_HIT" ] && UPDATE_REASONS+=("legacy-schema-keys-present")

  # axis 3: language contract resolved (values extracted above, every matcher)
  if [ -z "$BASE_LANG" ] || [ -z "$PROJ_LANG" ]; then
    UPDATE_REASONS+=("language-contract-unresolved(base=${BASE_LANG:-unset},project=${PROJ_LANG:-unset})")
  fi

  if [ "${#UPDATE_REASONS[@]}" -eq 0 ]; then
    emit "━━━ Li+ update status ━━━"
    emit "LI_PLUS_UPDATE_STATUS=unnecessary tag=$TARGET_TAG channel=$LI_PLUS_CHANNEL_VAL"
    emit "Sentinel-skip applies: AI skips Li+update.md re-execution this session. Li+config.md spot read (Read for value lookup, do not execute contents) is permitted."
    emit "Override: Master input containing \"Li+configを実行\" / \"Li+config を実行\" forces the full walkthrough."
    emit "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    emit ""
  else
    REASON_STR=$(printf '%s,' "${UPDATE_REASONS[@]}"); REASON_STR="${REASON_STR%,}"
    emit "━━━ Li+ update status ━━━"
    emit "LI_PLUS_UPDATE_STATUS=needed reason=$REASON_STR"
    emit "AI must read Li+config.md and execute Li+update.md walkthrough this session."
    emit "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    emit ""
  fi

  # --- update status state for the per-turn re-emit (#1987) ---
  # Mirrors the claude port: needed -> one line at $STATE_DIR/update-status.txt,
  # unnecessary -> removed. Read by on-user-prompt.sh / .ps1 every turn.
  # Workspace-level: not partitioned by AGENT_KEY.
  UPDATE_STATE_FILE="$STATE_DIR/update-status.txt"
  if [ "${#UPDATE_REASONS[@]}" -ne 0 ]; then
    mkdir -p "$STATE_DIR" 2>/dev/null \
      && printf 'status=needed target=%s adapter=%s\n' "$TARGET_TAG" "$ADAPTER_TAG" > "$UPDATE_STATE_FILE" 2>/dev/null
  else
    rm -f "$UPDATE_STATE_FILE" 2>/dev/null
  fi

  # --- unrecognized config value surfacing (#1804) ---
  # Rationale is in the claude port this one mirrors.
  case "$LI_PLUS_CHANNEL_VAL" in
    latest|release|tag) ;;
    *)
      emit "━━━ Li+config: unrecognized value ━━━"
      emit "LI_PLUS_CHANNEL=$LI_PLUS_CHANNEL_VAL is not one of: latest / release / tag. Values are case-sensitive. No target tag resolved, so the update status above is \"needed\"."
      emit "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
      emit ""
      ;;
  esac
fi

# --- emit language contract values (every matcher) ---
# Issue #1575: the contract text is always in context (adapter AGENTS.md) but
# its values were not, because resolving them was written as "read
# Li+config.md" and that file is not auto-loaded. Emitting the values the hook
# already holds removes the read step without baking anything into a generated
# file. Emitted on every path that reaches here, with an unresolved value
# rendered as "unset", so inside a bootstrapped session the block's absence
# never has to be distinguished from an unresolved value. The unresolved-source
# guard exits well before this point and emits no language marker at all; the
# adapter Workspace_Language_Contract routes that state to the same ask-human
# branch as "unset".
emit "━━━ Li+ language contract ━━━"
emit "LI_PLUS_BASE_LANGUAGE=${BASE_LANG:-unset}"
emit "LI_PLUS_PROJECT_LANGUAGE=${PROJ_LANG:-unset}"
emit "Resolved from Li+config.md at session start. Definitions, scope and precedence: Workspace_Language_Contract (adapter AGENTS.md)."
emit "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
emit ""

# ===================================================================
# Cold-start material gathering
# ===================================================================
# Anchor = the H1 preamble only, cut at the first H2 semantic tag. The rule file
# is always-on loaded, so emitting it whole put the same text in one session's
# context twice. A file with no H2 section emits whole. Contract source =
# docs/requirements/adapter.md R-6 (anchor cut).
COLDSTART_LITERAL=""
if [ -f "$COLDSTART_MD" ]; then
  COLDSTART_LITERAL=$(awk '
    /^---$/ { n++; next }
    n < 2   { next }
    seen_h1 && /^<[a-z0-9-]+>$/ { exit }
    /^# /   { seen_h1 = 1 }
            { print }
  ' "$COLDSTART_MD" | sed '1{/^# /d;}' | sed '/./,$!d')
fi
emit_section "Cold-start Synthesis (rules/evolution/cold-start-synthesis.md anchor)" "$COLDSTART_LITERAL"

# ===================================================================
# Date-driven surfaces (every matcher, #2279, #2280, #2325)
# ===================================================================
# Memo expiry, self-evolution observation, promotion tally expiry and memory
# consolidate due, gathered and emitted here, ahead of the non-startup exit:
# a seat that restarts itself reopens the same conversation and arrives as
# `resume`. The memory directory two of them read is resolved here for the same
# reason; the promotion detectors below the exit read the same MEMORY_DIR.
# Every matcher records the run as this day's (#2325), so the first turn after
# it does not repeat it. The functions are shared with the
# first-turn-of-the-day run (Date-driven surfaces block above); the trim stays
# here: rules/evolution/promotion-judgment.md Tally places it in this hook.
date_surfaces_resolve_memory
date_surfaces_tally_file

# --- disposition log retention (#2107) ---
# Implements rules/evolution/promotion-judgment.md Tally, Disposition log
# retention: a line whose deletion date is more than TALLY_RETENTION_DAYS before
# today is removed here, so the writer only appends. Trimming was a second
# operation beside the append and depended on the writer recalling it; on
# 2026-09-21 an append landed without it.
#
# Why session start and not the write: the tally is one file for every adapter
# on a host, and a post-write hook sees only the tool calls its host routes
# through it -- on Claude Code the Write / Edit / MultiEdit calls and not a Bash
# redirect into the file, on Codex a PostToolUse wiring that matches Bash only.
# Every port runs this block, so the bound holds whichever adapter and whichever
# tool wrote the line.
#
# Scope: only bullets after the `<!-- disposition log -->` marker, and only up
# to a following `##` heading, are candidates. Cluster occurrences above the
# marker carry dates too and are never touched. A bullet whose leading date does
# not parse as a calendar date is kept -- what cannot be read is not judged old.
# The date difference is taken on day numbers computed in awk, so no GNU-only
# `date -d` is needed. The file is rewritten only when a line was removed, via a
# temporary file in the same directory renamed over it; each line is written
# back as read, CR included, and awk ends the last line with a newline.
# BINMODE=3 keeps the CR on Windows. The gawk manual (node "PC Using",
# https://www.gnu.org/software/gawk/manual/html_node/PC-Using.html) states that
# gawk on MS-Windows translates CRLF to LF on input and LF to CRLF on output,
# that BINMODE 3 sets binary mode for both, and that on POSIX systems the
# variable has no effect. The manual names the MinGW port; the Git Bash gawk
# was measured directly (GNU Awk 5.3.2, 2026-09-28, #2107): without BINMODE the
# CRLF case of tests/test_on_session_start_tally_retention.py lost its CRs,
# with it the case passed. To an awk that has no BINMODE handling it is a user
# variable this program never reads.
TALLY_RETENTION_DAYS=14
if [ -n "$TALLY_FILE" ]; then
  TRIM_TODAY=$(date +%Y-%m-%d 2>/dev/null || echo "")
  TRIM_TMP="${TALLY_FILE}.trim.$$"
  if [ -n "$TRIM_TODAY" ]; then
    awk -v BINMODE=3 -v today="$TRIM_TODAY" -v keep="$TALLY_RETENTION_DAYS" '
      function day_number(s,   y, m, d, dim) {
        if (s !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) return -1
        y = substr(s, 1, 4) + 0; m = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
        if (m < 1 || m > 12 || d < 1) return -1
        dim = substr("312831303130313130313031", 2 * m - 1, 2) + 0
        if (m == 2 && (y % 4 == 0 && (y % 100 != 0 || y % 400 == 0))) dim = 29
        if (d > dim) return -1
        if (m <= 2) { y -= 1; m += 12 }
        return 365 * y + int(y / 4) - int(y / 100) + int(y / 400) + int((153 * (m - 3) + 2) / 5) + d
      }
      BEGIN { now = day_number(today); in_log = 0; removed = 0 }
      {
        line = $0
        sub(/\r$/, "", line)
        if (line ~ /^[[:space:]]*<!--[[:space:]]*disposition log[[:space:]]*-->[[:space:]]*$/) {
          in_log = 1; print; next
        }
        if (line ~ /^##[[:space:]]/) in_log = 0
        if (in_log && now >= 0 && line ~ /^[[:space:]]*-[[:space:]]+[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]([^0-9]|$)/) {
          v = line
          sub(/^[[:space:]]*-[[:space:]]+/, "", v)
          n = day_number(substr(v, 1, 10))
          if (n >= 0 && now - n > keep) { removed++; next }
        }
        print
      }
      END { exit (removed > 0 ? 0 : 3) }
    ' "$TALLY_FILE" > "$TRIM_TMP" 2>/dev/null
    TRIM_RC=$?
    if [ "$TRIM_RC" -eq 0 ]; then
      mv -f "$TRIM_TMP" "$TALLY_FILE" 2>/dev/null || rm -f "$TRIM_TMP"
    else
      rm -f "$TRIM_TMP"
    fi
  fi
fi

date_surfaces_gather
date_surfaces_emit
date_surfaces_record

# --- clone branch fetch surface (outside the diff-only set) ---
# Implements rules/evolution/cold-start-synthesis.md "Clone Branch Fetch
# Surface". A Li+ clone whose remote.origin.fetch carries no
# refspec sourced under refs/heads/ resolves tags and moves no branch, and
# nothing raises: `fetch --tags` succeeds and a bare `git fetch origin` is a
# silent no-op, so the lag accumulates with no surface at all.
#
# Carries no section key and is not registered for diff comparison, like the two
# surfaces above, and for the same asymmetry: the trigger is not content-driven,
# so a fingerprint would surface the clone once and then suppress it for the
# whole time it stays broken. Unlike those two the trigger is state-driven, not
# date-driven, which is why nothing here reads a date and nothing has to be
# removed: the emission stops when the condition stops holding.
#
# Not placed on LI_PLUS_UPDATE_STATUS: that marker is the trigger condition for
# step 2 of the adapter startup procedure and branches on the status alone, so a
# reason stacked there would let a detection-only check start the update
# walkthrough.
#
# Gathered here rather than in the gather phase because it is not in the diff
# set, so its body is needed only at this point. Silent skip when the directory
# is not a clone (api mode) or `git` is absent: neither state is evidence about
# a refspec.
CLONE_REFSPEC_EMITTED=0
if [ -e "$LIPLUS_DIR/.git" ] && command -v git >/dev/null 2>&1; then
  CLONE_FETCH_RAW=$(git -C "$LIPLUS_DIR" config --get-all remote.origin.fetch 2>/dev/null)
  CLONE_FETCH_REFSPECS=$(printf '%s' "$CLONE_FETCH_RAW" | tr '\n' ' ' | sed 's/[[:space:]]*$//')
  # Source side only. A refspec is [+]<src>:<dst>, and the contract's predicate
  # is the src half: refs/heads/ appearing as the dst
  # (+refs/tags/v1:refs/heads/mirror) maps none of the remote's branches, so a
  # substring test over the whole string reads such a clone as healthy.
  # ^<pattern> is an exclusion and establishes no mapping either.
  CLONE_BRANCH_MAPPED=0
  while IFS= read -r CLONE_REFSPEC; do
    [ -n "$CLONE_REFSPEC" ] || continue
    case "$CLONE_REFSPEC" in
      ^*) continue ;;
    esac
    CLONE_REFSPEC_SRC="${CLONE_REFSPEC#+}"
    CLONE_REFSPEC_SRC="${CLONE_REFSPEC_SRC%%:*}"
    case "$CLONE_REFSPEC_SRC" in
      refs/heads/*) CLONE_BRANCH_MAPPED=1 ;;
    esac
  done <<CLONE_REFSPEC_EOF
$CLONE_FETCH_RAW
CLONE_REFSPEC_EOF
  if [ "$CLONE_BRANCH_MAPPED" -eq 0 ]; then
    emit_section "Clone cannot fetch branches" "${LIPLUS_DIR} - remote.origin.fetch maps no branch.
  configured: ${CLONE_FETCH_REFSPECS:-(none)}
  expected: at least one refspec whose source side is under refs/heads/
Tags still resolve, so fetch --tags succeeds and a bare git fetch origin is a
silent no-op; local branches never advance, so a worktree or a build taken from
a local branch is taken from a stale tree.
Surfacing is observation, not auto-action. The repair (one git config --add
remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*' line) writes shared
local git state and is taken on a human go-sign; name this to the human and stop
there. Contract = rules/evolution/cold-start-synthesis.md Clone Branch Fetch
Surface."
    CLONE_REFSPEC_EMITTED=1
  fi
fi

if [ "$MATCHER" != "startup" ]; then
  emit "━━━ Cold-start Synthesis: instruction ━━━"
  emit "Matcher = ${MATCHER}. Session is continuous (resume/clear/compact). Rules were"
  emit "reinjected and the cold-start rule anchor re-anchored above. Treat the prior"
  emit "session's in-context state as authoritative; do not re-orient from scratch."
  emit "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  flush_json
  exit 0
fi

# --- register diff-only sections ---
SECTION_KEYS=(); SECTION_BANNERS=(); SECTION_BODIES=()
register_section() { SECTION_KEYS+=("$1"); SECTION_BANNERS+=("$2"); SECTION_BODIES+=("$3"); }

DECISION_HEAD=""
[ -f "$DECISION_STRUCTURE" ] && DECISION_HEAD=$(head -n 20 "$DECISION_STRUCTURE")
register_section "decision_structure_head" "Decision structure index (docs/records/Decision-Structure.md head)" "$DECISION_HEAD"

RULES_TREE=""
[ -d "$RULES_ROOT" ] && RULES_TREE=$(cd "$PROJECT_ROOT" && find .codex/rules -type f -name '*.md' ! -path '*/model/character_Instance.md' 2>/dev/null | LC_ALL=C sort)
register_section "rules_tree" "Rules tree (fetch address table for rules/ cache)" "$RULES_TREE"

LATEST_RELEASE=$(gh release list -R "$LI_PLUS_REPO_SLUG" --limit 3 2>/dev/null | head -n 3)
register_section "recent_releases" "Recent releases (includes prereleases)" "$LATEST_RELEASE"

OPEN_ISSUES=$(gh api "search/issues?q=repo:$LI_PLUS_REPO_SLUG+is:issue+is:open+status:%22In+progress%22&per_page=5" \
  --jq '.items[] | "#\(.number) \(.title) [\(.labels | map(.name) | join(","))]"' 2>/dev/null)
register_section "open_in_progress_issues" "Open issues at status In progress (max 5)" "$OPEN_ISSUES"

# --- open issues blocked by an open issue (dependency ordering surface) ---
# Contract = rules/evolution/cold-start-synthesis.md Dependency Ordering Surface
# (which issues surface); the query, scan cap and silent-skip conditions =
# docs/requirements/adapter.md R-6.
# GraphQL through `gh api`, so no gh CLI dependency flag is needed.
# Raw JSON is filtered here rather than with --jq so the filter is the hook's
# own code: only blockers whose state is OPEN count, and a blocker in another
# repository is named with its owner/repo.
BLOCKED_BY_OPEN=""
if command -v node >/dev/null 2>&1; then
  BLOCKED_RAW=$(gh api graphql -f owner="$LI_PLUS_REPO_OWNER" -f name="$LI_PLUS_REPO_NAME" \
    -f query='query($owner:String!,$name:String!){repository(owner:$owner,name:$name){issues(states:OPEN,first:100,orderBy:{field:CREATED_AT,direction:ASC}){pageInfo{hasNextPage} nodes{number title blockedBy(first:50,orderBy:{field:CREATED_AT,direction:ASC}){nodes{number state repository{nameWithOwner}}}}}}}' 2>/dev/null)
  if [ -n "$BLOCKED_RAW" ]; then
    BLOCKED_BY_OPEN=$(printf '%s' "$BLOCKED_RAW" | LI_PLUS_REPO_SLUG="$LI_PLUS_REPO_SLUG" node -e '
      let s = "";
      process.stdin.on("data", d => s += d).on("end", () => {
        try {
          const home = String(process.env.LI_PLUS_REPO_SLUG || "").toLowerCase();
          const issues = JSON.parse(s).data.repository.issues;
          const out = [];
          for (const n of issues.nodes || []) {
            const open = ((n.blockedBy || {}).nodes || [])
              .filter(b => b && b.state === "OPEN")
              .map(b => {
                const repo = b.repository && b.repository.nameWithOwner;
                return (repo && repo.toLowerCase() !== home ? repo : "") + "#" + b.number;
              });
            if (open.length) out.push("#" + n.number + " " + n.title + " <- blocked by " + open.join(", "));
          }
          if (issues.pageInfo && issues.pageInfo.hasNextPage) {
            out.push("(first 100 open issues scanned; more exist)");
          }
          process.stdout.write(out.join("\n"));
        } catch (e) {}
      });
    ' 2>/dev/null)
  fi
fi
register_section "open_blocked_by_open_issues" "Open issues blocked by an open issue" "$BLOCKED_BY_OPEN"

# Self-eval head (SELFEVAL_FOUND is resolved ahead of the non-startup exit).
SELFEVAL_HEAD=""
[ -n "$SELFEVAL_FOUND" ] && [ -f "$SELFEVAL_FOUND" ] && SELFEVAL_HEAD=$(head -n 15 "$SELFEVAL_FOUND")
register_section "self_eval_head" "Self-evaluation log head (most recent)" "$SELFEVAL_HEAD"

# promotion candidates
# Evolution Loop observe stage: surface pattern-detection candidates at cold-start
# so that AI sees promotion candidates without waiting for passive noticing.
# rules/evolution/evolution.md "Pattern Detection Surfacing At Cold-start" fixes
# the three detection targets (self-evaluation log repetition / recent memory
# additions / keyword overlap with Li+ source) and delegates the thresholds and
# the concrete logic to the adapter, which is this block.
# All three detectors are best-effort; silent skip when sources are absent.
# Threshold is adjustable via THRESHOLD_N (initial value = 2, see issue #1080).
# SURFACE_CAP bounds the two list-shaped detectors. This is an orientation
# surface read at session opening, and a list past roughly this length stops
# being scannable; the full count is still printed, so a truncated list never
# hides that more exists.
#
# #1632 F3 / #1636: every detector below used to read a format nothing writes, so
# the section was empty on every session and an empty surface could not be told
# apart from "nothing crossed the noise floor". Detector 1 matched a
# `root_cause:` / `tags:` line syntax that no spec defines and the log has never
# used; detectors 2 and 3 scanned the flat feedback.md / project.md pair that the
# one-memory-per-file host layout replaced. The formats read below are the ones
# the live artifacts actually carry, and they are the same formats the sibling
# ports read — the detection behavior is deliberately identical across
# adapter/claude/hooks/on-session-start.sh, this file and on-session-start.ps1.
THRESHOLD_N=2
SURFACE_CAP=10

# Memory entry files inside a resolved MEMORY_DIR, under the same one-memory-
# per-file layout. Excluded are the index, the two transient operational files
# that have their own dedicated reader, and the tally: MEMORY.md is read by the
# consolidate due surface, self-evaluation_log.md by the self-eval head, and the observation
# surface reads self-evolution-observation.md. promotion_tally.md stays in
# this list on other grounds since #2018: the tally resolves outside memory, so a
# tally left at the pre-#2018 path has no reader here, and scanning it as an entry
# would feed its cluster descriptors into the promotion detectors below — the
# detector reading its own output. Flat feedback.md /
# project.md are NOT excluded, so a workspace that has not migrated is still
# scanned. Sorted, because the detector output is sha256-fingerprinted for
# diff-only emission and must not depend on directory order.
memory_entry_files() {
  find "$1" -maxdepth 1 -type f -name '*.md' 2>/dev/null | LC_ALL=C sort | while IFS= read -r entryfile; do
    case "${entryfile##*/}" in
      MEMORY.md|promotion_tally.md|self-evaluation_log.md|self-evolution-observation.md) ;;
      *) printf '%s\n' "$entryfile" ;;
    esac
  done
}

# Title of one memory entry = its frontmatter `name:` (written by the host
# auto-memory) when present, else the filename stem. Under the flat-file layout
# the equivalent unit was a `## ` section header; with one memory per file the
# file itself is the entry, so the title moves to the frontmatter.
memory_entry_title() {
  local title
  title=$(head -n 10 "$1" 2>/dev/null | sed -n 's/^name:[[:space:]]*//p' | head -n 1 \
    | tr -d '\r' | sed 's/[[:space:]]*$//')
  if [ -z "$title" ]; then
    title="${1##*/}"
    title="${title%.md}"
  fi
  printf '%s' "$title"
}

PROMOTION_BODY=""

# ASCII-only lowercase, spliced ahead of every awk program below that folds case
# (#1654). A-Z map to a-z; every other character, multibyte ones included,
# passes through unchanged. awk tolower() follows the host locale — under a
# Turkish locale gawk maps `I` to dotless `ı`, and under a UTF-8 locale it folds
# `Ä` where a C-locale awk does not — so it split the ports on identical input.
# The PowerShell port applies the same A-Z-only mapping. The letters are spelled
# out rather than written as the range A-Z, because what a bracket-expression
# range covers is locale-dependent on some awks. Only case changes here: the
# character-wise length() / substr() the scans below rely on are untouched,
# which is why LC_ALL=C is not put on the awk invocation instead.
ASCII_LOWER_AWK='
    function ascii_lower(s,   out, p, c) {
      out = ""
      while ((p = match(s, /[ABCDEFGHIJKLMNOPQRSTUVWXYZ]/)) > 0) {
        c = index("ABCDEFGHIJKLMNOPQRSTUVWXYZ", substr(s, p, 1))
        out = out substr(s, 1, p - 1) substr("abcdefghijklmnopqrstuvwxyz", c, 1)
        s = substr(s, p + 1)
      }
      return out s
    }
'

# Detector 1: the same observational axis tagged `miss` across several
# self-evaluation entries. That repetition is the one the spec names:
# `skills/evolution-self-eval/SKILL.md` Recording — "Repeated miss on the same
# axis across entries = weakness region = distill candidate for evolution loop".
#
# The line format this reads is specified, not inferred: `skills/evolution-self-eval/SKILL.md`
# "Axis tag line format" fixes the two layouts, the axis-name normal form and the
# inline list terminator. Everything below implements that section and nothing
# beyond it; when the two disagree, the skill is the source. Before #1651 no spec
# held the format at all, so the log drifted and the detector went quiet.
#
#   **Axis tags**: <axis>: <verdict> / <axis>: <verdict> / ...   (one line)
#   **Axis tags (10-axis)**:                                     (header, then)
#   - <axis>: <verdict>                                          (bullets)
if [ -n "$SELFEVAL_FOUND" ] && [ -f "$SELFEVAL_FOUND" ]; then
  AXIS_MISSES=$(awk -v n="$THRESHOLD_N" "$ASCII_LOWER_AWK"'
    BEGIN {
      # The 10 axes, verbatim and lowercased. Canonical vocabulary for the
      # normal form: a shorthand that is a word-boundary prefix of exactly one
      # of these expands to it, which is why no alias table exists.
      canon_n = split("assumption surfacing,contradiction catch,deepening axis fit," \
                      "silence respect,loop entry,character drift,review partition," \
                      "gist vs literal,expansion limit,request depth", canon, ",")
      # Bracket tokens the scans below track. ASCII and full-width are one
      # class: an opener of either kind is closed by a closer of either kind.
      # Tracking a further pair is one more entry in this table, not another
      # character test wired into the walk — comparing characters inline is
      # what left the full-width pair untracked while the ASCII pair worked.
      tok_n = 0
      tok_k = split("(,（", tok_src, ",")
      for (tok_i = 1; tok_i <= tok_k; tok_i++) {
        tok_n++; brk_tok[tok_n] = tok_src[tok_i]; brk_tok_open[tok_n] = 1
      }
      tok_k = split("),）", tok_src, ",")
      for (tok_i = 1; tok_i <= tok_k; tok_i++) {
        tok_n++; brk_tok[tok_n] = tok_src[tok_i]; brk_tok_open[tok_n] = 0
      }
    }
    # Bracket occurrences in hay, positions ascending, with the ones that have
    # no partner dropped. Both ends must be present before the span between them
    # counts as bracketed: a stray `)` was always ignored, while a stray `(`
    # used to hold the rest of the line inside brackets, so every pair written
    # after it went uncounted. Results land in occ_*; the return is the count.
    function bracket_map(hay,   n, cursor, k, p, best, bestk, seg, i, top, stack) {
      split("", occ_pos, ","); split("", occ_open, ","); split("", occ_live, ",")
      n = 0; cursor = 1
      while (1) {
        seg = substr(hay, cursor)
        best = 0; bestk = 0
        for (k = 1; k <= tok_n; k++) {
          p = index(seg, brk_tok[k])
          if (p > 0 && (best == 0 || p < best)) { best = p; bestk = k }
        }
        if (best == 0) break
        n++
        occ_pos[n] = cursor + best - 1
        occ_open[n] = brk_tok_open[bestk]
        occ_live[n] = 0
        cursor = occ_pos[n] + length(brk_tok[bestk])
      }
      top = 0
      for (i = 1; i <= n; i++) {
        if (occ_open[i]) { top++; stack[top] = i }
        else if (top > 0) { occ_live[stack[top]] = 1; occ_live[i] = 1; top-- }
      }
      return n
    }
    # First position of needle in hay that sits outside brackets, or 0.
    # Every offset comes from index(), substr() and length() over one string, so
    # the scan reads the same whether this awk counts in bytes or in characters.
    function outer_index(hay, needle,   n, base, rel, pos, i, depth) {
      n = bracket_map(hay)
      base = 0
      while (1) {
        rel = index(substr(hay, base + 1), needle)
        if (rel == 0) return 0
        pos = base + rel
        depth = 0
        for (i = 1; i <= n; i++) {
          if (occ_pos[i] >= pos) break
          if (occ_live[i] == 0) continue
          if (occ_open[i]) depth++
          else depth--
        }
        if (depth == 0) return pos
        base = pos
      }
    }
    # First position of a bracket opener in s, or 0. Matching is not required
    # here: the normal form drops the qualifier and everything after it.
    function open_index(s,   k, p, best) {
      best = 0
      for (k = 1; k <= tok_n; k++) {
        if (brk_tok_open[k] == 0) continue
        p = index(s, brk_tok[k])
        if (p > 0 && (best == 0 || p < best)) best = p
      }
      return best
    }
    # Inline list end: the pair list stops at the first outside-brackets
    # sentence terminator or `Root cause:` / `Domain:` label. Without this the
    # last segment ran to end of line and swallowed the free-form trailer, which
    # both fed that prose to the miss scan and split a parenthetical " / " inside
    # it into a phantom axis.
    function cut_trailer(rest,   best, p, k, marks) {
      split("。,Root cause:,Domain:", marks, ",")
      best = 0
      for (k = 1; k <= 3; k++) {
        p = outer_index(rest, marks[k])
        if (p > 0 && (best == 0 || p < best)) best = p
      }
      return (best > 0) ? substr(rest, 1, best - 1) : rest
    }
    # Axis name normal form, step for step as the skill lists it.
    function normalize_axis(axis,   p, k, hits, expanded) {
      gsub(/\*/, "", axis)
      p = open_index(axis)
      if (p > 0) axis = substr(axis, 1, p - 1)
      gsub(/[-_]/, " ", axis)
      gsub(/[[:space:]]+/, " ", axis)
      sub(/^ /, "", axis)
      sub(/ $/, "", axis)
      axis = ascii_lower(axis)
      if (axis == "") return ""
      hits = 0
      for (k = 1; k <= canon_n; k++) {
        if (canon[k] == axis) return axis
        if (substr(canon[k], 1, length(axis) + 1) == axis " ") {
          hits++
          expanded = canon[k]
        }
      }
      # Ambiguous shorthand stays as written; guessing would merge two axes.
      return (hits == 1) ? expanded : axis
    }
    function record(pair,   sep, axis, verdict) {
      sep = index(pair, ":")
      if (sep == 0) return
      axis = normalize_axis(substr(pair, 1, sep - 1))
      verdict = substr(pair, sep + 1)
      if (axis == "") return
      # A verdict counts as a miss when the word appears anywhere in it, so
      # `**miss (primary)**` and `miss→hit` both register.
      if (index(ascii_lower(verdict), "miss") == 0) return
      count[axis]++
    }
    /^[[:space:]]*\*\*Axis tags/ {
      # Everything past the closing "**:" of the label is the inline pair list;
      # an empty remainder means the bullet layout follows.
      label_end = index($0, "**:")
      rest = (label_end > 0) ? substr($0, label_end + 3) : ""
      if (rest ~ /[^[:space:]]/) {
        rest = cut_trailer(rest)
        while ((sep_pos = outer_index(rest, " / ")) > 0) {
          record(substr(rest, 1, sep_pos - 1))
          rest = substr(rest, sep_pos + 3)
        }
        record(rest)
        in_axis_block = 0
      } else {
        in_axis_block = 1
      }
      next
    }
    in_axis_block && /^[[:space:]]*-[[:space:]]/ {
      # One bullet is one pair: the line break already ends the verdict, so the
      # inline terminator does not apply here.
      bullet = $0
      sub(/^[[:space:]]*-[[:space:]]*/, "", bullet)
      record(bullet)
      next
    }
    in_axis_block { in_axis_block = 0 }
    END {
      for (axis in count) {
        if (count[axis] >= n) {
          printf "  - axis \"%s\" tagged miss x%d\n", axis, count[axis]
        }
      }
    }
  ' "$SELFEVAL_FOUND" | LC_ALL=C sort)
  [ -n "$AXIS_MISSES" ] && PROMOTION_BODY="${PROMOTION_BODY}repeated self-evaluation axis misses:
${AXIS_MISSES}
"
fi

# Detector 2: memory entries written or rewritten within the last 7 days.
# One memory is one file, so the entry is the unit of recency and file mtime is
# the signal; the flat-file era counted '## ' sections inside two files instead.
# Flagged when the count reaches THRESHOLD_N.
#
# Note: this 7d window is the memory-scan recency window (Cold-start observe
# stage surface), independent from the 3d cluster window in
# rules/evolution/promotion-judgment.md. The two timers serve different axes:
#   - 7d here = "did anything new land in memory recently? show it for AI review"
#   - 3d there = "has the same cluster crossed the noise floor for promotion?"
# Do not unify the two values; they intentionally sit on different axes.
if [ -n "$MEMORY_DIR" ] && [ -d "$MEMORY_DIR" ]; then
  RECENT_ENTRIES=""
  RECENT_COUNT=0
  while IFS= read -r memfile; do
    [ -n "$memfile" ] || continue
    if find "$memfile" -mtime -7 -print 2>/dev/null | grep -q .; then
      RECENT_COUNT=$((RECENT_COUNT + 1))
      if [ "$RECENT_COUNT" -le "$SURFACE_CAP" ]; then
        RECENT_ENTRIES="${RECENT_ENTRIES}  - ${memfile##*/} [$(memory_entry_title "$memfile")]
"
      fi
    fi
  done < <(memory_entry_files "$MEMORY_DIR")
  if [ "$RECENT_COUNT" -ge "$THRESHOLD_N" ]; then
    # A consolidate pass rewrites every entry at once, so the cap is a normal
    # occurrence rather than an edge case.
    if [ "$RECENT_COUNT" -gt "$SURFACE_CAP" ]; then
      RECENT_ENTRIES="${RECENT_ENTRIES}  - ... and $((RECENT_COUNT - SURFACE_CAP)) more
"
    fi
    PROMOTION_BODY="${PROMOTION_BODY}recent memory additions (<= 7d, ${RECENT_COUNT} entries):
${RECENT_ENTRIES}"
  fi
fi

# Detector 3: keyword overlap between memory entry titles and Li+ source files.
# Tokens are the >= 4-char ASCII alphanumeric words of an entry title; a hit
# means the entry's topic already has a surface in rules/ or skills/. Surfaced
# as a "possible overlap" hint — not a promotion decision.
#
# The four entry-type prefixes are dropped: under the per-topic naming scheme
# they classify the entry rather than name its topic, so they would match nearly
# every source file and drown the real signal. A non-ASCII title yields no
# tokens and is simply skipped, as before.
#
# A pair is reported only once at least THRESHOLD_N distinct title tokens land in
# the same source file. One shared common word ("identity", "answer") is
# coincidence at this corpus size and produced hundreds of lines when measured
# against the live memory set; two independent words of one title meeting in one
# file is topical adjacency, which is what this detector is looking for.
#
# The source is named by its path relative to the clone, not by basename: every
# skill file is called SKILL.md, so a basename label identifies nothing.
#
# One awk pass over the whole source set replaces the previous nested loop,
# which re-read every source file once per title. Source paths are handed over
# as a list file and read with getline, so a workspace path containing spaces
# stays intact. awk emits every qualifying pair; the sort and the cap are
# applied after it, in that order. Sorting first is what makes the truncation
# stable — awk's `for (k in array)` order is unspecified, so capping inside awk
# would pick a different subset per run and churn the sha256 the diff-only
# emission compares against.
if [ -n "$MEMORY_DIR" ] && [ -d "$MEMORY_DIR" ]; then
  OVERLAP=""
  OVERLAP_ALL=""
  TMP_TOKENS=$(mktemp 2>/dev/null || echo "/tmp/liplus-tokens-$$")
  TMP_SRCLIST=$(mktemp 2>/dev/null || echo "/tmp/liplus-srclist-$$")
  : > "$TMP_TOKENS"
  while IFS= read -r memfile; do
    [ -n "$memfile" ] || continue
    entry_title=$(memory_entry_title "$memfile")
    entry_label="${memfile##*/} [${entry_title}]"
    printf '%s' "$entry_title" | tr 'A-Z' 'a-z' | tr -cs 'a-z0-9' '\n' \
      | awk -v lbl="$entry_label" '
          length($0) >= 4 &&
          $0 != "feedback" && $0 != "project" && $0 != "reference" && $0 != "user" {
            print lbl "\t" $0
          }' >> "$TMP_TOKENS"
  done < <(memory_entry_files "$MEMORY_DIR")
  find "$RULES_ROOT" -type f -name '*.md' ! -path '*/model/character_Instance.md' 2>/dev/null > "$TMP_SRCLIST"
  find "$SOURCE_ROOT/skills" -maxdepth 2 -type f -name 'SKILL.md' 2>/dev/null >> "$TMP_SRCLIST"
  if [ -s "$TMP_TOKENS" ] && [ -s "$TMP_SRCLIST" ]; then
    OVERLAP_ALL=$(awk -v n="$THRESHOLD_N" -v root="$SOURCE_ROOT/" -v installed="$RULES_ROOT/" "$ASCII_LOWER_AWK"'
      # pass 1: "<entry label>\t<token>" lines
      NR == FNR {
        sep = index($0, "\t")
        if (sep == 0) next
        tn++
        tlabel[tn] = substr($0, 1, sep - 1)
        ttok[tn] = substr($0, sep + 1)
        wanted[ttok[tn]] = 1
        next
      }
      # pass 2: one Li+ source path per line
      {
        path = $0
        if (path == "") next
        src = path
        if (substr(src, 1, length(installed)) == installed) src = ".codex/rules/" substr(src, length(installed) + 1)
        else if (substr(src, 1, length(root)) == root) src = substr(src, length(root) + 1)
        gsub(/\\/, "/", src)
        while ((getline srcline < path) > 0) {
          words = ascii_lower(srcline)
          gsub(/[^a-z0-9]+/, " ", words)
          wc = split(words, w, " ")
          for (i = 1; i <= wc; i++) {
            if (!(w[i] in wanted)) continue
            if ((src SUBSEP w[i]) in seen) continue
            seen[src SUBSEP w[i]] = 1
            srcs[w[i]] = srcs[w[i]] " " src
          }
        }
        close(path)
      }
      END {
        for (j = 1; j <= tn; j++) {
          if (!(ttok[j] in srcs)) continue
          fc = split(srcs[ttok[j]], f, " ")
          for (i = 1; i <= fc; i++) {
            if (f[i] == "") continue
            key = tlabel[j] SUBSEP f[i]
            hit[key] = hit[key] " " ttok[j]
            depth[key]++
          }
        }
        for (key in hit) {
          if (depth[key] < n) continue
          split(key, part, SUBSEP)
          # Rank prefix = inverted token count, zero padded, so a plain
          # lexicographic sort orders strongest adjacency first and falls back
          # to the line text for ties. Keeping the ordering inside plain `sort`
          # avoids depending on a field-separator flag; `cut` strips the prefix.
          printf "%03d\t  - %s ~ %s (tokens:%s)\n", 999 - depth[key], part[1], part[2], hit[key]
        }
      }
    ' "$TMP_TOKENS" "$TMP_SRCLIST" | LC_ALL=C sort | cut -f2-)
  fi
  rm -f "$TMP_TOKENS" "$TMP_SRCLIST"
  if [ -n "$OVERLAP_ALL" ]; then
    OVERLAP_COUNT=$(printf '%s\n' "$OVERLAP_ALL" | grep -c '^  - ')
    OVERLAP=$(printf '%s\n' "$OVERLAP_ALL" | head -n "$SURFACE_CAP")
    if [ "${OVERLAP_COUNT:-0}" -gt "$SURFACE_CAP" ]; then
      OVERLAP="${OVERLAP}
  - ... and $((OVERLAP_COUNT - SURFACE_CAP)) more"
    fi
    PROMOTION_BODY="${PROMOTION_BODY}possible keyword overlap with Li+ source (${OVERLAP_COUNT} pairs):
${OVERLAP}
"
  fi
fi
register_section "promotion_candidates" "Promotion candidates (memory → Li+ source)" "$PROMOTION_BODY"

# ===================================================================
# Diff-only emission (startup)
# ===================================================================
# JSON handling uses Node.js (`node -e`) instead of an external `jq` binary.
# Node is a safe assumption: it is the runtime Codex CLI itself depends on
# (mirrors the fix applied to adapter/claude/hooks/on-session-start.sh in #1519;
# on-session-start.ps1, the Windows-native primary, already avoided jq via
# PowerShell-native ConvertFrom-Json/ConvertTo-Json).
FAIL_SAFE_FULL_EMIT=0
FAIL_SAFE_REASON=""

NODE_BIN=""
if command -v node >/dev/null 2>&1; then
  NODE_BIN="node"
fi

if [ -z "$(sha256_of probe)" ]; then FAIL_SAFE_FULL_EMIT=1; FAIL_SAFE_REASON="sha256 tool unavailable"; fi
if [ "$FAIL_SAFE_FULL_EMIT" -eq 0 ] && [ -z "$NODE_BIN" ]; then FAIL_SAFE_FULL_EMIT=1; FAIL_SAFE_REASON="node unavailable"; fi

# Read prior state, if present and parseable. On success, PRIOR_FP_DUMP holds
# one "key<TAB>fingerprint" line per recorded section (flat text, easy to
# grep from bash without needing associative arrays). Read scope is this
# run's own AGENT_KEY partition only (state.agents[AGENT_KEY]) — a sibling
# partition under a different key is invisible here by design (#1811).
PRIOR_FP_DUMP=""
# Left empty when the state holds no well-formed stamp; that only drops the
# read-back line below, and is never a reason to fall through to full emit.
PRIOR_EMIT_AT=""
if [ "$FAIL_SAFE_FULL_EMIT" -eq 0 ]; then
  if [ -f "$STATE_FILE" ]; then
    PRIOR_STATE_DUMP=$("$NODE_BIN" -e '
      const fs = require("fs");
      try {
        const raw = fs.readFileSync(process.argv[1], "utf8");
        const data = JSON.parse(raw);
        const obj = (data && typeof data === "object") ? data : {};
        const key = process.argv[2];
        const agents = (obj.agents && typeof obj.agents === "object") ? obj.agents : null;
        if (!agents) {
          // Legacy pre-#1811 single-partition shape ({sections,last_emit_at}
          // at the root, no "agents" map at all) — nothing to migrate byte
          // for byte; the write below re-establishes the new shape instead.
          process.exit(3);
        }
        const entry = agents[key];
        if (!entry || typeof entry !== "object") {
          // This agent key has never been recorded (first use of this key —
          // including "default" itself, the very first time any session
          // reads a state file already written under the new #1811 shape).
          process.exit(4);
        }
        const stamp = entry.last_emit_at;
        const shaped = typeof stamp === "string" &&
          /^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$/.test(stamp);
        process.stdout.write((shaped ? stamp : "") + "\n");
        const sections = entry.sections || {};
        for (const k of Object.keys(sections)) {
          process.stdout.write(k + "\t" + String(sections[k]) + "\n");
        }
      } catch (e) {
        process.exit(1);
      }
    ' "$STATE_FILE" "$AGENT_KEY" 2>/dev/null)
    NODE_READ_EXIT="$?"
    case "$NODE_READ_EXIT" in
      0)
        PRIOR_EMIT_AT=$(printf '%s\n' "$PRIOR_STATE_DUMP" | sed -n '1p')
        PRIOR_FP_DUMP=$(printf '%s\n' "$PRIOR_STATE_DUMP" | tail -n +2)
        ;;
      3)
        FAIL_SAFE_FULL_EMIT=1
        FAIL_SAFE_REASON="legacy single-partition state schema, migrating to per-agent partition (#1811)"
        ;;
      4)
        FAIL_SAFE_FULL_EMIT=1
        FAIL_SAFE_REASON="no recorded state for agent key '${AGENT_KEY}' (first use of this key)"
        ;;
      *)
        FAIL_SAFE_FULL_EMIT=1
        FAIL_SAFE_REASON="state file malformed JSON"
        ;;
    esac
  else
    FAIL_SAFE_FULL_EMIT=1
    FAIL_SAFE_REASON="state file absent (first run or post-cleanup)"
  fi
fi

# Helper: look up a key's prior fingerprint from the flat PRIOR_FP_DUMP dump.
prior_fp_of() {
  local key="$1"
  [ -n "$PRIOR_FP_DUMP" ] || return 0
  printf '%s\n' "$PRIOR_FP_DUMP" | awk -F'\t' -v k="$key" '$1 == k { print $2; exit }'
}

EMITTED_ANY=0
MARKER_EMITTED=0
NEW_FP_KEYS=(); NEW_FP_VALS=()
i=0
while [ "$i" -lt "${#SECTION_KEYS[@]}" ]; do
  key="${SECTION_KEYS[$i]}"; banner="${SECTION_BANNERS[$i]}"; body="${SECTION_BODIES[$i]}"
  i=$((i + 1))
  [ -z "$body" ] && continue
  current_fp=$(sha256_of "$body")
  prior_fp=""
  if [ "$FAIL_SAFE_FULL_EMIT" -eq 0 ]; then
    prior_fp=$(prior_fp_of "$key")
  fi
  if [ -n "$current_fp" ]; then
    NEW_FP_KEYS+=("$key")
    NEW_FP_VALS+=("$current_fp")
  fi
  if [ "$FAIL_SAFE_FULL_EMIT" -eq 1 ] || [ "$current_fp" != "$prior_fp" ] || [ -z "$current_fp" ]; then
    emit_section "$banner" "$body"; EMITTED_ANY=1
  fi
done

# The five surfaces outside the diff-only set count as material: pairing a
# just-emitted overdue entry, an expired tally cluster, a due consolidate, a
# clone that cannot fetch branches or a due memo with "No new orientation material" would be
# self-contradictory output.
if [ "$EMITTED_ANY" -eq 0 ] && [ "$OBSERVATION_EMITTED" -eq 0 ] && [ "$TALLY_EMITTED" -eq 0 ] && [ "$CONSOLIDATE_EMITTED" -eq 0 ] && [ "$CLONE_REFSPEC_EMITTED" -eq 0 ] && [ "$MEMO_EMITTED" -eq 0 ] && [ "$FAIL_SAFE_FULL_EMIT" -eq 0 ]; then
  emit_section "Orientation diff" "No new orientation material since last session. Prior in-context state remains authoritative."
  MARKER_EMITTED=1
fi

# Prior-baseline read-back. Emitted in the diff-only state only: under full emit
# nothing was suppressed, so the prior time is not judgment material, and under
# the no-new-material marker the session boundary is already stated in one line.
#
# Signal, not detector. The state file carries no identifier, so "another session
# in this shared workspace consumed the baseline" and "this session was reopened"
# read identically here.
if [ "$FAIL_SAFE_FULL_EMIT" -eq 0 ] && [ "$MARKER_EMITTED" -eq 0 ] && [ -n "$PRIOR_EMIT_AT" ]; then
  emit_section "Prior baseline" "Diff baseline last consumed at ${PRIOR_EMIT_AT} (UTC).
No identifier is recorded, so this does not say who consumed it."
fi

# Persist new state (best-effort; failure is non-fatal — next session will
# fall through to fail-safe full emit). Keys/values/timestamp are passed as
# argv to a single node invocation (no shell-side JSON string building).
if [ -n "$NODE_BIN" ]; then
  mkdir -p "$STATE_DIR" 2>/dev/null || true
  TS=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo "")
  NEW_FP_ARGV=()
  j=0
  while [ "$j" -lt "${#NEW_FP_KEYS[@]}" ]; do
    NEW_FP_ARGV+=("${NEW_FP_KEYS[$j]}" "${NEW_FP_VALS[$j]}")
    j=$((j + 1))
  done
  # Read-merge-write: this run only owns its own AGENT_KEY partition. A
  # sibling partition (another agent key already recorded in "agents") must
  # survive this write untouched, or the fix above (each key keeps its own
  # baseline) would be undone at the very last step. A legacy pre-#1811
  # root-level {sections,last_emit_at} shape, or any other unrecognized
  # shape, is intentionally NOT carried forward into "agents" — the
  # fail-safe full emit already treated it as consumed this run.
  "$NODE_BIN" -e '
    const fs = require("fs");
    const outPath = process.argv[1];
    const key = process.argv[2];
    const ts = process.argv[3];
    const rest = process.argv.slice(4);
    const sections = {};
    for (let i = 0; i < rest.length; i += 2) {
      sections[rest[i]] = rest[i + 1];
    }
    let agents = {};
    try {
      const raw = fs.readFileSync(outPath, "utf8");
      const parsed = JSON.parse(raw);
      if (parsed && typeof parsed === "object" &&
          parsed.agents && typeof parsed.agents === "object") {
        agents = parsed.agents;
      }
    } catch (e) {
      // absent, unreadable, or legacy shape: start from an empty agents map.
    }
    const entry = { sections: sections };
    if (ts) { entry.last_emit_at = ts; }
    agents[key] = entry;
    const state = { agents: agents };
    try {
      fs.writeFileSync(outPath, JSON.stringify(state) + "\n");
    } catch (e) {
      process.exit(1);
    }
  ' "$STATE_FILE" "$AGENT_KEY" "$TS" "${NEW_FP_ARGV[@]}" 2>/dev/null || true
fi

if [ "$FAIL_SAFE_FULL_EMIT" -eq 1 ]; then
  emit "━━━ Cold-start Synthesis: instruction ━━━"
  emit "Fail-safe full emit (reason: ${FAIL_SAFE_REASON:-unknown}). All available"
  emit "material is shown above. Using it, perform Cold-start Synthesis through"
  emit "Character_Instance:"
  emit "1. Summarize the current Li+ state (active tag, recent structural shifts, unresolved threads)."
  emit "2. Report synthesis to the human as the opening orientation."
  emit "The hook only gathers material. Judgment and expression belong to the AI."
  emit "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
else
  emit "━━━ Cold-start Synthesis: instruction ━━━"
  emit "Diff-only emission: only sections changed since the prior session are shown"
  emit "above (rules + cold-start rule anchor are always re-anchored). Using the diff"
  emit "plus your loaded layers, perform Cold-start Synthesis through Character_Instance:"
  emit "1. Summarize the current Li+ state delta (what changed; unresolved threads)."
  emit "2. Report synthesis to the human as the opening orientation — apply the"
  emit "   non-redundancy gate in rules/evolution/cold-start-synthesis.md (silent"
  emit "   skip when no unique insight remains after synthesis)."
  emit "The hook only gathers material. Judgment and expression belong to the AI."
  emit "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
fi

flush_json
exit 0
