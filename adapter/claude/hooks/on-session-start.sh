#!/bin/bash
# Source: adapter/claude/hooks/on-session-start.sh ({LI_PLUS_TAG})
# Cold-start Synthesis hook: emits orientation material for the session-opening turn.
# stdout is injected into the initial session context (Claude Code SessionStart contract).
# The hook does NOT synthesize — it only gathers material. AI performs synthesis
# through Character_Instance using the emitted material plus its own loaded layers.
#
# Matchers: startup / resume / clear / compact / fork (see hooks-settings.md).
# Keep total output modest (a few KB). Truncate rather than skip when sources are large.
#
# Diff-only emission (matcher = startup only):
#   Each material section is fingerprinted (sha256 of the raw body) and the
#   fingerprint set is persisted at {workspace_root}/.claude/state/last-cold-start-emit.json,
#   under the partition named by AGENT_KEY (see below). On the next startup
#   the hook compares current fingerprints to the stored set for that same
#   partition and emits only sections whose body changed. The cold-start rule
#   anchor is always emitted (drift recovery anchor), as are the two
#   date-driven surfaces: the self-evolution observation surface and the
#   promotion tally expiry surface (see
#   their gather blocks). Those two, the clone branch fetch surface and the
#   memo expiry surface are emitted ahead of the non-startup exit, so every
#   matcher carries them (#2280). When no section changed and none of those two has
#   anything due, a single
#   "No new orientation material since last session" marker is emitted so the
#   human can still observe that a session boundary occurred.
#
#   Fail-safe: missing state, unreadable state, malformed JSON, legacy
#   pre-#1811 schema, no recorded entry yet for this run's AGENT_KEY, or
#   sha256/node tool absence collapses to "full emit" (every available
#   section) and rewrites the state. A corrupted diff is heavier than a
#   redundant full emit. JSON read/write uses Node.js (`node -e`), not an
#   external `jq` binary — node is the runtime Claude Code itself depends on,
#   so it is a safe assumption and removes a previously-common fail-safe
#   trigger.
#
#   resume / clear / compact / fork matchers do not run diff comparison (the
#   work context is continuous; the cold-start rule anchor is re-anchored and
#   only the surfaces outside the diff-only set are emitted beside it).
#
#   Multi-session partition (#1811): the state file's "agents" map holds one
#   independent {sections, last_emit_at} entry per AGENT_KEY value (env var
#   LI_PLUS_AGENT_KEY, default "default"). See the AGENT_KEY declaration
#   below and docs/requirements/adapter.md R-6.
export PATH="$HOME/.local/bin:$PATH"
PROJECT_ROOT="${CLAUDE_PROJECT_DIR:-.}"
# LIPLUS_DIR is set below, after the target repository resolution (#2250).
# COLDSTART_MD / DECISION_STRUCTURE are set below, after the ref-pinned
# source extraction (#1982) — they read against SOURCE_ROOT, not LIPLUS_DIR.
STATE_DIR="$PROJECT_ROOT/.claude/state"
STATE_FILE="$STATE_DIR/last-cold-start-emit.json"
ADAPTER_FILE="$PROJECT_ROOT/.claude/CLAUDE.md"
CONFIG_FILE="$PROJECT_ROOT/Li+config.md"

# Multi-session state partition key (#1811). Unset (the common,
# single-session-per-workspace case) resolves to the fixed key "default"
# and reproduces the pre-#1811 single-partition behavior exactly. Set
# distinctly per person's own launch profile (shell env) only in a
# workspace where multiple sessions share this directory concurrently, so
# each person's diff-only baseline stays independent of the other's reads.
# See docs/requirements/adapter.md R-6.
AGENT_KEY="${LI_PLUS_AGENT_KEY:-default}"

# Run mode (#2325). The single argument `date-surfaces` is the
# first-turn-of-the-day run that on-user-prompt.sh starts: only the date-driven
# surfaces are gathered and emitted, the run is recorded, and the hook exits
# (see the Date-driven surfaces block below). No argument = the SessionStart run.
DATE_SURFACES_ONLY=0
[ "${1:-}" = "date-surfaces" ] && DATE_SURFACES_ONLY=1

# ===================================================================
# Prerequisite install: gh CLI
# ===================================================================
# Relocated from Li+update.md Phase 2.1. The hook ensures `gh` is present so
# the update walkthrough does not have to spell out install steps every
# session. Behavior branches on detected host OS (not on adapter identity —
# the Claude adapter runs natively on Linux, macOS, and Windows/Git-Bash
# alike; see Li+update.md Phase 2.1). The gate is `command -v gh` against
# PATH (with `$HOME/.local/bin` prepended above): `gh` resolving anywhere on
# PATH is a silent skip, and host OS is detected only when it does not:
#   - Linux: auto-install into `~/.local/bin/gh` (arch-detected tarball, not
#     hardcoded).
#   - macOS / Windows (incl. Git-Bash/MSYS2): auto-install is NOT attempted.
#     `gh` is treated as a documented prerequisite. A platform-appropriate
#     install instruction is surfaced via the GH_INSTALL_STATUS marker and
#     the hook continues without blocking.
#   - Unrecognized host kernel (default branch): auto-install is NOT
#     attempted; only generic guidance (install via the platform's package
#     manager) is surfaced via the same marker, with no concrete command.
# Failure/guidance does NOT abort the hook — it is surfaced as a cold-start
# material entry so the AI can inform (Linux failure) or guide (macOS/Windows
# absence) the user.
GH_INSTALL_STATUS=""
if ! command -v gh >/dev/null 2>&1; then
  HOST_KERNEL=$(uname -s 2>/dev/null || echo "unknown")
  case "$HOST_KERNEL" in
    Linux*)
      GH_INSTALL_LOG=$(mktemp 2>/dev/null || echo "/tmp/liplus-gh-install-$$.log")
      # Subshell, NOT a brace group. A brace group runs in the current shell,
      # so `set -e` inside it applied to the whole hook: a curl/tar failure
      # aborted the process before the `failed:` status below could be built
      # (no gh install banner, no LI_PLUS_UPDATE_STATUS marker, no language
      # contract banner), and on success errexit stayed armed for the remaining
      # ~780 lines, where several bare command substitutions exit non-zero in
      # normal operation (`gh release list` unauthenticated, `gh issue list`,
      # the state-file read whose `$?` fail-safe check would never be reached).
      # The subshell confines errexit to the install steps, which is what the
      # "Failure/guidance does NOT abort the hook" note above already promised.
      # No variable assigned inside is read outside it; the result is observed
      # through the installed binary and the log file.
      (
        set -e
        mkdir -p "$HOME/.local/bin"
        GH_VERSION="2.62.0"
        case "$(uname -m 2>/dev/null)" in
          x86_64|amd64) GH_ARCH="linux_amd64" ;;
          aarch64|arm64) GH_ARCH="linux_arm64" ;;
          armv6l|armv7l) GH_ARCH="linux_armv6" ;;
          386|i686) GH_ARCH="linux_386" ;;
          *) GH_ARCH="linux_amd64" ;;
        esac
        GH_URL="https://github.com/cli/cli/releases/download/v${GH_VERSION}/gh_${GH_VERSION}_${GH_ARCH}.tar.gz"
        GH_TARBALL="$HOME/.local/bin/gh.tar.gz"
        GH_EXTRACT_DIR="$HOME/.local/bin/_gh_extract"
        mkdir -p "$GH_EXTRACT_DIR"
        curl -fsSL -o "$GH_TARBALL" "$GH_URL"
        tar -xzf "$GH_TARBALL" -C "$GH_EXTRACT_DIR" --strip-components=1
        mv "$GH_EXTRACT_DIR/bin/gh" "$HOME/.local/bin/gh"
        chmod +x "$HOME/.local/bin/gh"
        rm -rf "$GH_EXTRACT_DIR" "$GH_TARBALL"
      ) > "$GH_INSTALL_LOG" 2>&1
      if [ -x "$HOME/.local/bin/gh" ]; then
        GH_INSTALL_STATUS="installed"
      else
        GH_INSTALL_STATUS="failed: $(tail -n 3 "$GH_INSTALL_LOG" 2>/dev/null | tr '\n' ' ')"
      fi
      rm -f "$GH_INSTALL_LOG" 2>/dev/null || true
      ;;
    Darwin*)
      GH_INSTALL_STATUS="missing: macOS host detected, gh not found on PATH. Documented prerequisite — do not auto-install. Ask the user to run: brew install gh"
      ;;
    MINGW*|MSYS*|CYGWIN*)
      GH_INSTALL_STATUS="missing: Windows host detected (Git-Bash/MSYS2), gh not found on PATH. Documented prerequisite — do not auto-install. Ask the user to run in a Windows terminal: winget install --id GitHub.cli"
      ;;
    *)
      GH_INSTALL_STATUS="missing: unrecognized host kernel ($HOST_KERNEL), gh not found on PATH. Documented prerequisite — do not auto-install. Ask the user to install gh via their platform's package manager."
      ;;
  esac
fi

# Source mode (#2031). LI_PLUS_MODE decides where the Li+ source is read from,
# and nothing else: api reads the adapter tag's tree from GitHub, clone reads it
# out of the local clone. Everything the hook emits is the same in both modes.
# Case-sensitive, like the other Li+config.md keys read below.
LI_PLUS_MODE_VAL=""
if [ -f "$CONFIG_FILE" ]; then
  LI_PLUS_MODE_VAL=$(sed -n 's/^[[:space:]]*LI_PLUS_MODE[[:space:]]*=[[:space:]]*\(.*\)$/\1/p' "$CONFIG_FILE" | head -n 1 | tr -d '\r' | sed 's/[[:space:]]*$//')
fi

# Target repository (#2237). Every GitHub call below (api-mode tarball, target
# tag by channel, cold-start releases / issues / dependency surface) asks the
# repository LI_PLUS_REPO names, so a seat on a fork compares against its own
# tags. The URL is read in the Li+update.md Phase 2.5 canonical comparison form:
# `https://github.com/<owner>/<repo>` or `git@github.com:<owner>/<repo>`, scheme
# and host matched case-insensitively, then one trailing `/` and one trailing
# `.git` dropped. Unset, another host, a local path, or anything that does not
# leave exactly `<owner>/<repo>` resolves to the upstream repository.
# LI_PLUS_REPO_URLS = where the `tag` channel asks for tags, first answer wins:
# the LI_PLUS_REPO value itself, other hosts and local paths included; a relative
# path is taken from the workspace root. An unset value and a
# `https://github.com/` one, resolved or not, give the URL of LI_PLUS_REPO_SLUG.
# So does an unresolved `git@github.com:` value; a resolved one is followed by its
# HTTPS form, for a host without an ssh key.
# Mirrored in both codex ports.
LI_PLUS_REPO_SLUG="Liplus-Project/liplus-language"
LI_PLUS_REPO_VAL=""
REPO_PATH=""
if [ -f "$CONFIG_FILE" ]; then
  LI_PLUS_REPO_VAL=$(sed -n 's/^[[:space:]]*LI_PLUS_REPO[[:space:]]*=[[:space:]]*\(.*\)$/\1/p' "$CONFIG_FILE" | head -n 1 | tr -d '\r' | sed 's/[[:space:]]*$//')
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
LI_PLUS_REPO_URLS=("https://github.com/$LI_PLUS_REPO_SLUG")
case "$LI_PLUS_REPO_VAL" in
  ""|[Hh][Tt][Tt][Pp][Ss]://[Gg][Ii][Tt][Hh][Uu][Bb].[Cc][Oo][Mm]/*) ;;
  [Gg][Ii][Tt]@[Gg][Ii][Tt][Hh][Uu][Bb].[Cc][Oo][Mm]:*)
    [ "$REPO_PATH" != "$LI_PLUS_REPO_SLUG" ] || LI_PLUS_REPO_URLS=("$LI_PLUS_REPO_VAL" "${LI_PLUS_REPO_URLS[@]}") ;;
  "~/"*) LI_PLUS_REPO_URLS=("$HOME/${LI_PLUS_REPO_VAL#*/}") ;;
  *:*|/*|\\*) LI_PLUS_REPO_URLS=("$LI_PLUS_REPO_VAL") ;;
  *) LI_PLUS_REPO_URLS=("$PROJECT_ROOT/$LI_PLUS_REPO_VAL") ;;
esac
LI_PLUS_REPO_OWNER="${LI_PLUS_REPO_SLUG%%/*}"
LI_PLUS_REPO_NAME="${LI_PLUS_REPO_SLUG#*/}"
# Clone directory (#2250): Li+update.md Phase 3.2 clone mode names the clone
# after the LI_PLUS_REPO repository name, so a fork named otherwise is found.
LIPLUS_DIR="$PROJECT_ROOT/$LI_PLUS_REPO_NAME"

# ===================================================================
# Date-driven surfaces (shared with on-user-prompt.sh, #2325)
# ===================================================================
# Memo expiry, self-evolution observation and promotion tally expiry are the
# surfaces whose trigger is a date (rules/evolution/cold-start-synthesis.md).
# Their gather and emission, and the memory directory one of them reads, are defined here as functions ahead of
# every other step, so that one body serves two runs:
#   - the SessionStart run, on every matcher: the functions are called at their
#     places below, and the run is recorded as this day's run;
#   - the first-turn-of-the-day run: on-user-prompt.sh invokes this file with
#     the argument `date-surfaces` when this seat has not run them since the day
#     began; the functions run, the run is recorded, and the hook exits at the
#     end of this block, before the pre-bootstrap guard and every other step.
# The body stays inside this hook file rather than a sourced helper, as in the
# codex ports.

emit_section() {
  local banner="$1"
  local body="$2"
  [ -n "$body" ] || return 0
  printf '━━━ %s ━━━\n%s\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n' "$banner" "$body"
}

# Scope guard for the two glob fallbacks below (#1796).
#
# The two named candidates can both miss while a populated memory directory sits
# under a slug the derivation above did not produce. Rescuing that mismatch is
# what the glob fallbacks are for and it stays. What they must not do is reach a
# *different workspace*: the self-eval head, the promotion candidates and the
# observation surface are this session's observe-stage input, and another
# workspace's memory is not an observation of this one. The populated condition
# below is right inside a slug and does not select between slugs; an empty memory
# directory must read as "no material" and skip silently rather than send the
# search next door.
#
# Accepted = a slug denoting CLAUDE_PROJECT_DIR itself or a directory enclosing
# it below the filesystem root, i.e. a line of CCD_SCOPE_SLUGS.
# That keeps the rescue whose answer is still
# this workspace (a session opened below the workspace root - a worktree, say -
# whose material lives at the root) and drops every reach sideways. The other
# direction is not added: no observation has needed it, and
# `rules/model/subtractive-structural-beauty.md` (B) leaves an unrequested reach
# out.
#
# Take the enclosing directories from the path and then encode them; do not test
# the encoded form for a `-`-boundary prefix (#2437). Two paths with one slug
# (`Foo_Bar` and `Foo-Bar`) share one memory directory, as in Claude Code.
memory_slug_encloses_project() {
  local parent="${1%/memory}"
  local slug="${parent##*/}"
  # Either side empty must select no workspace. CCD_SLUG is empty when
  # CLAUDE_PROJECT_DIR is unset.
  [ -n "$CCD_SLUG" ] && [ -n "$slug" ] || return 1
  case "
$CCD_SCOPE_SLUGS
" in
    *"
$slug
"*) return 0 ;;
  esac
  return 1
}

# Paths on stdin, one per line -> the ~/.claude/projects/<slug> names Claude Code
# gives them: every UTF-16 code unit outside A-Za-z0-9 becomes one '-'. Observed
# on Claude Code 2.1.358: `_`, `.`, space, `+` and a Japanese character give one
# '-' each, an emoji outside the BMP gives two (#2437).
# Counted on UTF-8 bytes under LC_ALL=C, so the ambient locale does not matter:
# continuation bytes are dropped, which leaves one lead byte per character, and
# the lead byte of a 4-byte character (two UTF-16 units) becomes '--'.
memory_slugs_from_paths() {
  LC_ALL=C tr -d '\200-\277' \
    | LC_ALL=C tr -c 'A-Za-z0-9\n\360-\364' '-' \
    | LC_ALL=C tr '\360-\364' '_____' \
    | LC_ALL=C sed 's/_/--/g'
}

# A candidate qualifies as MEMORY_DIR only when it holds at least one file that
# some MEMORY_DIR consumer reads. Directory existence alone is not the criterion:
# an empty higher-precedence directory would otherwise shadow a populated
# lower-precedence one and silence every consumer at once.
# The marker set is the files MEMORY_DIR consumers read: the observation surface,
# the index MEMORY.md (read by the consolidate due surface from #2165 until that
# surface was removed in #2346, and kept so the resolution does not move), the per-topic
# entry-file prefixes the promotion detectors scan, plus
# self-evaluation_log.md so that both resolution paths agree on what counts as a
# memory directory. That last member never decides a case in practice: the
# self-eval lookup above scans the same candidate directories, so whenever that
# file exists the primary path has already claimed the directory before this
# check runs.
# The prefixes replace the former flat feedback.md / project.md pair (#1632 F3):
# the host auto-memory layout is one memory per file, so a live memory directory
# holds feedback_<topic>.md / project_<topic>.md / reference_<topic>.md /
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
    if [ -f "$1/$markerfile" ]; then
      return 0
    fi
  done
  for markerglob in "$1"/feedback*.md "$1"/project*.md "$1"/reference*.md "$1"/user*.md; do
    if [ -f "$markerglob" ]; then
      return 0
    fi
  done
  return 1
}

# Memory directory resolution: the self-evaluation log lookup and the memory
# directory every MEMORY_DIR reader uses (the self-eval head and the promotion
# detectors at session start, the observation surface in both callers).
# Sets CCD_SLUG, CCD_SCOPE_SLUGS, SELFEVAL_FOUND and MEMORY_DIR.
date_surfaces_resolve_memory() {
# Claude Code stores user memory at ~/.claude/projects/<slug>/memory/, where <slug>
# is CLAUDE_PROJECT_DIR encoded by memory_slugs_from_paths.
# CCD_SCOPE_SLUGS = the slugs of that directory and of each one enclosing it below
# the filesystem root, one per line; CCD_SLUG = the first of them. Both stay
# empty for the "." fallback.
CPD="${CLAUDE_PROJECT_DIR:-$PROJECT_ROOT}"
CCD_SCOPE_SLUGS=""
if [ "$CPD" != "." ]; then
  CCD_SCOPE_SLUGS=$(
    scopepath="$CPD"
    while [ -n "$scopepath" ]; do
      printf '%s\n' "$scopepath"
      scopeparent="${scopepath%[/\\]*}"
      [ "$scopeparent" != "$scopepath" ] || break
      scopepath="$scopeparent"
    done | memory_slugs_from_paths
  )
fi
CCD_SLUG="${CCD_SCOPE_SLUGS%%$'\n'*}"
SELFEVAL_FOUND=""
for candidate in \
  "$HOME/.claude/projects/$CCD_SLUG/memory/self-evaluation_log.md" \
  "$PROJECT_ROOT/memory/self-evaluation_log.md"; do
  if [ -f "$candidate" ]; then
    SELFEVAL_FOUND="$candidate"
    break
  fi
done
# Glob fallback: most recently modified self-eval log under a project slug that
# is in scope for this session (memory_slug_encloses_project above, #1796).
if [ -z "$SELFEVAL_FOUND" ]; then
  while IFS= read -r selfevalcandidate; do
    [ -n "$selfevalcandidate" ] || continue
    if memory_slug_encloses_project "${selfevalcandidate%/*}"; then
      SELFEVAL_FOUND="$selfevalcandidate"
      break
    fi
  done < <(ls -1t "$HOME"/.claude/projects/*/memory/self-evaluation_log.md 2>/dev/null)
fi

# Resolve memory directory using the same lookup path as self-evaluation_log.md.
# The directory is probed directly when that file is absent: other readers of
# MEMORY_DIR (feedback/project detectors, self-evolution observation surface)
# must not be silenced by the absence of an unrelated
# file.
MEMORY_DIR=""
if [ -n "$SELFEVAL_FOUND" ]; then
  MEMORY_DIR=$(dirname "$SELFEVAL_FOUND")
else
  for memcandidate in \
    "$HOME/.claude/projects/$CCD_SLUG/memory" \
    "$PROJECT_ROOT/memory"; do
    if memory_dir_populated "$memcandidate"; then
      MEMORY_DIR="$memcandidate"
      break
    fi
  done
  # Glob fallback mirrors the self-eval log fallback: most recently modified
  # memory dir under a project slug in scope for this session, populated ones
  # only. The scope guard is what keeps the populated condition from reaching
  # across a workspace boundary (memory_slug_encloses_project, #1796); the two
  # conditions are separate and both must hold.
  if [ -z "$MEMORY_DIR" ]; then
    while IFS= read -r memcandidate; do
      [ -n "$memcandidate" ] || continue
      memory_slug_encloses_project "$memcandidate" || continue
      if memory_dir_populated "$memcandidate"; then
        MEMORY_DIR="$memcandidate"
        break
      fi
    done < <(ls -1td "$HOME"/.claude/projects/*/memory 2>/dev/null)
  fi
fi
}

# Tally path, resolved on its own: the disposition log trim at session start
# reads it ahead of the gather below.
date_surfaces_tally_file() {
# --- promotion tally expiry surface (due / overdue) ---
# Implements rules/evolution/cold-start-synthesis.md "Promotion Tally Expiry
# Surface" (issue #1894):
#   expires <= today -> "tally expiry reached"
#   expires <  today -> "tally expiry overdue, threshold judgment not taken"
#
# Same treatment as the observation surface (date_surfaces_gather) and for the
# same reasons: NOT registered via register_section (date-driven trigger over a
# content-driven body, so a fingerprint would surface a cluster once and then suppress it for
# the whole period it still needs a judgment), overdue reported alone (one item
# on two axes is noise), empty body = silent skip, lexicographic ISO date
# comparison.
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
# keeping one of its own, which is that split again.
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

# Gather: sets OBSERVATION_BODY, TALLY_BODY and MEMO_BODY.
# Reads MEMORY_DIR (date_surfaces_resolve_memory) and LI_PLUS_REPO_SLUG.
date_surfaces_gather() {
# --- self-evolution observation surface (due / overdue) ---
# Implements rules/evolution/cold-start-synthesis.md "Self-Evolution Observation
# Surface" (issue #1537 — the contract existed, the adapter side did not):
#   next_check <= today AND verdict_state == pending -> "observation due"
#   expires    <  today AND verdict_state == pending -> "observation overdue,
#                                                       human judgment needed"
#
# NOT registered via register_section — this section is deliberately outside the
# diff-only comparison set (same treatment as the cold-start rule anchor, for a
# different reason). The trigger is date-driven while the body is content-driven:
# an unresolved entry produces a byte-identical body day after day, so a
# fingerprint comparison would surface it exactly once and then suppress it for
# the whole period during which it still needs attention. An empty body is a
# silent skip (nothing due), so always-emit costs nothing in the common case.
#
# Source file = memory/self-evolution-observation.md, resolved through the same
# MEMORY_DIR lookup the promotion detectors above already use. Silent skip when
# the file is absent (workspace-local + gitignored; absence is normal).
#
# An entry past expires is reported as OVERDUE only. Its next_check is normally
# also in the past, but reporting the same entry on both axes is noise, and
# overdue is the axis that carries the escalation.
#
# Date comparison is lexicographic on ISO YYYY-MM-DD, which is order-preserving.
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
}

# Emit: the three surfaces in this order, each silent on an empty body. Sets
# MEMO_EMITTED / OBSERVATION_EMITTED / TALLY_EMITTED,
# which the no-new-material marker at session start reads.
date_surfaces_emit() {
# --- memo expiry surface (outside the diff-only set, every matcher) ---
# Placed ahead of the non-startup exit (#2279); see the gather block.
MEMO_EMITTED=0
if [ -n "$MEMO_BODY" ]; then
  emit_section "Memo expiry (due)" "$MEMO_BODY"
  MEMO_EMITTED=1
fi

# --- self-evolution observation surface (outside the diff-only set) ---
# Emitted before the diff sections so a due/overdue entry is not buried under
# whatever else changed. Empty body = silent skip (see gather phase above).
# This surface and the one below sit ahead of the non-startup exit, like the
# memo surface, so every matcher carries them (#2280): a seat that restarts
# itself reopens the same conversation and arrives as `resume`.
OBSERVATION_EMITTED=0
if [ -n "$OBSERVATION_BODY" ]; then
  emit_section "Self-evolution observation (due / overdue)" "$OBSERVATION_BODY"
  OBSERVATION_EMITTED=1
fi

# --- promotion tally expiry surface (outside the diff-only set) ---
# Emitted next to the observation surface, before the diff sections, for the
# same reason: a closed window must not be buried under whatever else changed.
TALLY_EMITTED=0
if [ -n "$TALLY_BODY" ]; then
  emit_section "Tally expiry (due / overdue)" "$TALLY_BODY"
  TALLY_EMITTED=1
fi
}

# Day record (#2325): {STATE_DIR}/date-surfaces-last-run.txt, one line per
# LI_PLUS_AGENT_KEY, `<key><TAB><local time YYYY-MM-DDTHH:MM>`, written after
# every run of the surfaces whether or not anything was due. on-user-prompt.sh
# reads it to judge whether this seat has run them since the day began. The day
# boundary (LI_PLUS_DAY_BOUNDARY in Li+config.md) is read there, not here: the
# record is the time of the run, and the boundary applies when it is read.
# Read-merge-write: only this key's line is replaced; other seats' lines are
# kept. Tab, CR and LF in the key are written as `_`, the same mapping the
# reader applies. Two seats writing in the same instant can drop one line; that
# seat then runs the surfaces again at its next turn, a repeated emission
# rather than a lost one.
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
  exit 0
fi

ADAPTER_TAG=""
if [ -f "$ADAPTER_FILE" ]; then
  ADAPTER_TAG=$(sed -n 's/^# --- Li+ BEGIN (\([^)]*\)) ---.*/\1/p' "$ADAPTER_FILE" | head -n 1)
fi

# --- language contract values ---
# Issue #1575: the Workspace_Language_Contract is always in context (adapter
# CLAUDE.md), but resolving its VALUES was written as a procedure ("read
# Li+config.md"), and Li+config.md is not auto-loaded into any agent context.
# The contract text was therefore present while its values were not, and the
# emission fell back to the model default (observed: English self-review bodies
# on PR #1531 / #1533 in a base=ja workspace).
# Emitted on every path that reaches a status marker, the pre-bootstrap guard
# included, with an unresolved value rendered as "unset", so the block's absence
# never has to be distinguished from an unresolved value.
BASE_LANG=""
PROJ_LANG=""
if [ -f "$CONFIG_FILE" ]; then
  BASE_LANG=$(sed -n 's/^[[:space:]]*LI_PLUS_BASE_LANGUAGE[[:space:]]*=[[:space:]]*\(.*\)$/\1/p' "$CONFIG_FILE" | head -n 1 | tr -d '\r' | sed 's/[[:space:]]*$//')
  PROJ_LANG=$(sed -n 's/^[[:space:]]*LI_PLUS_PROJECT_LANGUAGE[[:space:]]*=[[:space:]]*\(.*\)$/\1/p' "$CONFIG_FILE" | head -n 1 | tr -d '\r' | sed 's/[[:space:]]*$//')
fi
emit_language_contract() {
  printf '━━━ Li+ language contract ━━━\n'
  printf 'LI_PLUS_BASE_LANGUAGE=%s\n' "${BASE_LANG:-unset}"
  printf 'LI_PLUS_PROJECT_LANGUAGE=%s\n' "${PROJ_LANG:-unset}"
  printf 'Resolved from Li+config.md at session start. Definitions, scope and precedence: Workspace_Language_Contract (adapter CLAUDE.md).\n'
  printf '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n'
}

# Guard: no clone and no sentinel yet (pre-bootstrap) -> emit the update status,
# the language contract and the gh install failure/guidance marker if applicable,
# then exit (#2447). The two codex ports emit the same status and language lines.
# api mode holds no clone by design, so a missing clone is not "unresolved" there.
# With a sentinel tag, a missing clone is a SOURCE_FAILURE below (#2444).
if [ -z "$ADAPTER_TAG" ] && [ "$LI_PLUS_MODE_VAL" != "api" ] && [ ! -d "$LIPLUS_DIR" ]; then
  printf '━━━ Li+ update status ━━━\n'
  printf 'LI_PLUS_UPDATE_STATUS=needed reason=liplus-source-unresolved\n'
  printf '%s clone not found under workspace root. Run the Li+config / Li+update walkthrough.\n' "$LI_PLUS_REPO_NAME"
  # Emission time line: see the update status marker below (#2189).
  printf 'Emitted at %s (UTC).\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null)"
  printf '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n'
  emit_language_contract
  if [ "${GH_INSTALL_STATUS#failed}" != "$GH_INSTALL_STATUS" ] || [ "${GH_INSTALL_STATUS#missing}" != "$GH_INSTALL_STATUS" ]; then
    printf '━━━ gh install ━━━\n%s\n%s\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n' \
      "Prerequisite install failed or gh missing. Master intervention required." \
      "Detail: $GH_INSTALL_STATUS"
  fi
  exit 0
fi

# --- matcher resolution ---
# Claude Code passes the SessionStart payload as JSON on stdin. We read it once
# (non-blocking with a short timeout) and extract the matcher. Empty / unreadable
# stdin falls back to "startup" so the diff-only path is the default.
#
# The payload field is `source`, NOT `matcher`: `matcher` is the settings.json
# filter key and never appears in the payload the host sends. Reading `matcher`
# with a `hook_event_name` fallback (the shape before #1632) resolved every
# production payload to the literal "SessionStart", which matches no branch
# below, so resume / clear / compact / fork all silently ran the startup path.
# `matcher` is kept first for hand-fed payloads, and `session_source` trails it
# for parity with adapter/codex/hooks/on-session-start.sh.
HOOK_INPUT=""
if [ -t 0 ]; then
  HOOK_INPUT=""
else
  HOOK_INPUT=$(cat 2>/dev/null || true)
fi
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
  # Fallback: regex-extract "source":"value" (or "matcher":"value") from the
  # JSON payload, used when node is unavailable or JSON parsing above yielded
  # nothing. Both are flat string fields per the Claude Code SessionStart
  # contract.
  if [ -z "$EXTRACTED" ]; then
    EXTRACTED=$(printf '%s' "$HOOK_INPUT" | sed -n 's/.*"\(matcher\|source\)"[[:space:]]*:[[:space:]]*"\([a-z]*\)".*/\2/p' | head -n 1)
  fi
  case "$EXTRACTED" in
    startup|resume|clear|compact|fork)
      MATCHER="$EXTRACTED"
      ;;
  esac
fi

# ===================================================================
# Update sentinel-skip verification
# ===================================================================
# Issue #1309: avoid Li+config + Li+update walkthrough on every session.
# 99% of sessions have no tag change, no schema change, and all config values
# resolved — verification only, no actual changes. The walkthrough costs ~4%
# context (10% with Li+config execution vs 6% without). The hook performs the
# three verifications and emits a single-line update status marker the AI
# parses to decide whether to read Li+config + Li+update at all.
#
# Three axes (ALL must pass for "unnecessary"), beside a readable source tree
# (SOURCE_FAILURE below, reason `liplus-source-unresolved`):
#   1. adapter sentinel tag in .claude/CLAUDE.md == current LI_PLUS_REPO target tag (per LI_PLUS_CHANNEL)
#   2. Li+config.md schema canonical (no legacy keys present)
#   3. LI_PLUS_BASE_LANGUAGE and LI_PLUS_PROJECT_LANGUAGE resolved (non-comment, non-empty)
#
# Marker format (machine/AI-parseable, single line + optional reason):
#   LI_PLUS_UPDATE_STATUS=unnecessary     -> AI skips Li+update walkthrough; Li+config spot read (Read for value lookup, no execute) is permitted
#   LI_PLUS_UPDATE_STATUS=needed reason=<one or more axes>  -> AI runs normal update path
#
# AI-side contract: see adapter/claude/CLAUDE.md "Execute the following at
# startup" block. Master's literal phrase "Li+configを実行" / "Li+config を実行"
# bypasses the marker and forces the full walkthrough; that override is
# AI-side, not hook-side.
UPDATE_STATUS="needed"
UPDATE_REASONS=()

# --- axis 1: adapter sentinel tag vs current target tag ---
# ADAPTER_TAG is read above, before the pre-bootstrap guard.

# ===================================================================
# Ref-pinned source extraction (#1982): every read of rules/ skills/ docs/
# content below resolves against the clone's object database at the
# adapter's OWN installed sentinel tag (ADAPTER_TAG, extracted above),
# not against the clone's working tree. The clone's HEAD/working tree is
# shared with other sessions and with Phase 5's USER_REPO dev-checkout of
# this same repository (Li+update.md Phase 5.1), and its position is no
# longer a resolution surface Li+update or this hook may depend on
# (Li+update.md Phase 3.2). Reading ADAPTER_TAG rather than the newest
# available tag means a workspace mid-way between two tags still reads the
# tag its OWN installed hook was generated from.
# No sentinel yet (a pre-Li+update session) keeps SOURCE_ROOT on LIPLUS_DIR.
# With a sentinel tag, no clone, no git, a clone git cannot read, a tag not in the clone
# (#2444), and an extraction that fails or comes out incomplete (#2441) each set
# SOURCE_FAILURE: the update status is `needed
# reason=liplus-source-unresolved`, the sections built from the source stay
# empty, everything else is emitted as usual, and the working tree is not read in
# the tag's place. The rule anchor is then read from the installed .claude/rules/.
# In api mode a sentinel tag whose tree cannot be fetched does the same.
#
# api mode (#2031): the same tag's tree comes from the GitHub tarball instead of
# the clone, cached at {workspace_root}/.liplus-extract/<tag>/ — the directory
# Li+update.md Phase 3.2 resolves source into in both modes. Fetched once per
# tag; later sessions read the cache. The extraction lands in a partial
# directory first and is renamed into place, so a concurrent session never reads
# a half-written tree. Two sessions fetching the same tag for the first time
# race to that rename (#2033): when the peer's lands first, `mv` onto the
# now-existing directory moves the partial INSIDE it rather than failing, so the
# nested `<tag>/.partial-<pid>` is discarded after the move. The peer's tree is
# the one kept; no existence check before `mv` is made, since one cannot close
# the window and the discard covers every case it would. (`mv -T`, which refuses
# to nest, is GNU-only.)

# The files a source tree must carry before anything is read out of it.
source_tree_complete() {
  [ -f "$1/rules/evolution/cold-start-synthesis.md" ] || return 1
  [ -f "$1/docs/records/Decision-Structure.md" ] || [ -f "$1/docs/Decision-Structure.md" ] || return 1
  [ -n "$(find "$1/skills" -type f -name 'SKILL.md' 2>/dev/null | head -n 1)" ]
}
SOURCE_FAILURE=""
SOURCE_ROOT="$LIPLUS_DIR"
if [ "$LI_PLUS_MODE_VAL" = "api" ]; then
  EXTRACT_ROOT="$PROJECT_ROOT/.liplus-extract"
  if [ -n "$ADAPTER_TAG" ] && [ ! -d "$EXTRACT_ROOT/$ADAPTER_TAG" ] && command -v gh >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
    PARTIAL_DIR="$EXTRACT_ROOT/.partial-$$"
    mkdir -p "$PARTIAL_DIR" 2>/dev/null
    if gh api "repos/$LI_PLUS_REPO_SLUG/tarball/$ADAPTER_TAG" 2>/dev/null \
        | tar -xz --strip-components=1 -C "$PARTIAL_DIR" 2>/dev/null \
        && source_tree_complete "$PARTIAL_DIR"; then
      mv "$PARTIAL_DIR" "$EXTRACT_ROOT/$ADAPTER_TAG" 2>/dev/null
    fi
    rm -rf "$PARTIAL_DIR" "$EXTRACT_ROOT/$ADAPTER_TAG/.partial-$$" 2>/dev/null
  fi
  if [ -n "$ADAPTER_TAG" ]; then
    SOURCE_ROOT="$EXTRACT_ROOT/$ADAPTER_TAG"
    source_tree_complete "$SOURCE_ROOT" \
      || SOURCE_FAILURE="Installed sentinel tag is known, but its source tree is missing or incomplete at .liplus-extract/$ADAPTER_TAG/. Check gh, tar and the network."
  fi
elif [ -z "$ADAPTER_TAG" ]; then
  :
elif [ ! -d "$LIPLUS_DIR" ]; then
  SOURCE_FAILURE="Installed sentinel tag $ADAPTER_TAG is known, but the $LI_PLUS_REPO_NAME clone was not found under the workspace root. The Li+config / Li+update walkthrough places it."
elif ! command -v git >/dev/null 2>&1; then
  SOURCE_FAILURE="Installed sentinel tag $ADAPTER_TAG is known, but git was not found, so its source cannot be read. Install git or put it on PATH."
elif ! CLONE_PREFIX=$(git -C "$LIPLUS_DIR" rev-parse --show-prefix 2>/dev/null) || [ -n "$CLONE_PREFIX" ]; then
  # A non-empty prefix: git answered from a repository enclosing the clone directory.
  SOURCE_FAILURE="Installed sentinel tag $ADAPTER_TAG is known, but git cannot read $LI_PLUS_REPO_NAME as a repository of its own. To see what git finds there, run from the workspace root: git -C $LI_PLUS_REPO_NAME rev-parse --show-toplevel"
elif ! git -C "$LIPLUS_DIR" rev-parse --verify "$ADAPTER_TAG^{commit}" >/dev/null 2>&1; then
  SOURCE_FAILURE="Installed sentinel tag $ADAPTER_TAG is not in the $LI_PLUS_REPO_NAME clone. To get it, run from the workspace root: git -C $LI_PLUS_REPO_NAME fetch --tags"
else
  GIT_TREE_TMP=$(mktemp -d 2>/dev/null || echo "/tmp/liplus-tree-$$")
  trap 'rm -rf "$GIT_TREE_TMP" 2>/dev/null' EXIT
  SOURCE_ROOT="$GIT_TREE_TMP"
  # pipefail (subshell only): a failed git archive fails the extraction whatever
  # tar returns.
  (
    set -o pipefail
    git -C "$LIPLUS_DIR" archive "$ADAPTER_TAG" -- rules skills docs 2>/dev/null | tar -x -C "$GIT_TREE_TMP" 2>/dev/null
  ) && source_tree_complete "$SOURCE_ROOT" \
    || SOURCE_FAILURE="Installed sentinel tag resolved, but rules/skills/docs extraction failed. Check git/tar and the tagged source."
fi
# A partly extracted tree is not read either.
[ -z "$SOURCE_FAILURE" ] || SOURCE_ROOT="/dev/null"
COLDSTART_MD="$SOURCE_ROOT/rules/evolution/cold-start-synthesis.md"
[ -z "$SOURCE_FAILURE" ] || COLDSTART_MD="$PROJECT_ROOT/.claude/rules/evolution/cold-start-synthesis.md"
# The index moved to docs/records/ (#2303); a source tree from an earlier tag
# still carries it at the top-level docs/ path.
DECISION_STRUCTURE="$SOURCE_ROOT/docs/records/Decision-Structure.md"
[ -f "$DECISION_STRUCTURE" ] || DECISION_STRUCTURE="$SOURCE_ROOT/docs/Decision-Structure.md"

# Resolve LI_PLUS_CHANNEL from config (default = release, matches Li+update.md Phase 3.1).
LI_PLUS_CHANNEL_VAL=""
if [ -f "$CONFIG_FILE" ]; then
  LI_PLUS_CHANNEL_VAL=$(sed -n 's/^[[:space:]]*LI_PLUS_CHANNEL[[:space:]]*=[[:space:]]*\(.*\)$/\1/p' "$CONFIG_FILE" | head -n 1 | tr -d '\r')
fi
[ -n "$LI_PLUS_CHANNEL_VAL" ] || LI_PLUS_CHANNEL_VAL="release"

# Tags of one LI_PLUS_REPO_URLS entry, newest version first; empty on any failure.
# Asked by URL, never through a remote name: git may answer from a repository
# enclosing the clone directory (#2447). The directory only supplies the clone's
# own git settings (credentials, ssh command).
# Keep the call from waiting for input: terminal prompts and credential dialogs
# are off, and ssh gets a failing askpass. OpenSSH reads SSH_ASKPASS_REQUIRE from
# 8.4 on (readpass.c: in tag V_8_4_P1, not in V_8_3_P1), so an ssh command,
# configured or default, also gets BatchMode. GIT_SSH and a command naming
# another program run as configured: git itself passes OpenSSH options only to
# the variant it takes for OpenSSH (git-config(1), ssh.variant).
remote_tag_refs() (
  dir="$PROJECT_ROOT"
  if [ "$LI_PLUS_MODE_VAL" != "api" ] && [ -d "$LIPLUS_DIR" ]; then dir="$LIPLUS_DIR"; fi
  export GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never GIT_ASKPASS=false SSH_ASKPASS=false SSH_ASKPASS_REQUIRE=force
  ssh_command="${GIT_SSH_COMMAND:-$(git -C "$dir" config --get core.sshCommand 2>/dev/null)}"
  [ -n "$ssh_command${GIT_SSH:-}" ] || ssh_command="ssh"
  case "$ssh_command" in
    \"*) ssh_program="${ssh_command#?}"; ssh_program="${ssh_program%%\"*}" ;;
    \'*) ssh_program="${ssh_command#?}"; ssh_program="${ssh_program%%\'*}" ;;
    *) ssh_program="${ssh_command%% *}" ;;
  esac
  case "${ssh_program##*[/\\]}" in
    ssh|ssh.exe) export GIT_SSH_COMMAND="$ssh_command -o BatchMode=yes" ;;
  esac
  git -C "$dir" ls-remote --tags --sort=-v:refname -- "$1" 2>/dev/null
)

# Resolve target tag by channel (best-effort; failure forces "needed").
TARGET_TAG=""
case "$LI_PLUS_CHANNEL_VAL" in
  latest)
    TARGET_TAG=$(gh release view --repo "$LI_PLUS_REPO_SLUG" --json tagName --jq '.tagName' 2>/dev/null)
    ;;
  release)
    TARGET_TAG=$(gh release list --repo "$LI_PLUS_REPO_SLUG" --limit 1 --json tagName --jq '.[0].tagName' 2>/dev/null)
    ;;
  tag)
    # ls-remote is the only source of truth here: the target is the newest tag on
    # the REMOTE, not whatever this clone happens to hold locally. Do NOT fall back
    # to local `git tag` on ls-remote empty/failure -- a stale clone (remote has a
    # newer tag, local not yet fetched) would resolve its local newest tag to the
    # adapter sentinel tag and emit a false "unnecessary". On failure we leave
    # TARGET_TAG empty so the `[ -z "$TARGET_TAG" ]` check below forces "needed"
    # (confirm-impossible -> safe side; the normal Li+update version check runs).
    # Spec: Li+update.md Phase 3.1 (version check mandatory per startup; stale local
    # clone silent continuation prohibited). See issue #1454.
    for TAG_URL in "${LI_PLUS_REPO_URLS[@]}"; do
      TAG_REFS=$(remote_tag_refs "$TAG_URL")
      [ -z "$TAG_REFS" ] || break
    done
    TARGET_TAG=$(printf '%s\n' "$TAG_REFS" \
      | awk -F'refs/tags/' 'NF==2 {print $2}' | sed 's/\^{}$//' | head -n 1)
    ;;
esac

if [ -n "$SOURCE_FAILURE" ]; then
  UPDATE_REASONS+=("liplus-source-unresolved")
fi

if [ -z "$ADAPTER_TAG" ] || [ -z "$TARGET_TAG" ] || [ "$ADAPTER_TAG" != "$TARGET_TAG" ]; then
  UPDATE_REASONS+=("sentinel-tag(adapter=${ADAPTER_TAG:-unknown},target=${TARGET_TAG:-unknown})")
fi

# --- axis 2: Li+config.md schema canonical (no legacy keys) ---
LEGACY_HIT=""
if [ -f "$CONFIG_FILE" ]; then
  # Match active (non-comment) lines containing any legacy key form.
  LEGACY_HIT=$(grep -E '^[[:space:]]*(LI_PLUS_REPOSITORY|USER_REPOSITORY|USER_REPOSITORY_EXECUTION_MODE)[[:space:]]*=|^[[:space:]]*[^#[:space:]][^=]*_EXECUTION_MODE[[:space:]]*=' "$CONFIG_FILE" 2>/dev/null | head -n 3)
fi
if [ -n "$LEGACY_HIT" ]; then
  UPDATE_REASONS+=("legacy-schema-keys-present")
fi

# --- axis 3: language contract resolved (values read above the pre-bootstrap guard) ---
if [ -z "$BASE_LANG" ] || [ -z "$PROJ_LANG" ]; then
  UPDATE_REASONS+=("language-contract-unresolved(base=${BASE_LANG:-unset},project=${PROJ_LANG:-unset})")
fi

# --- emit update status marker ---
# Always emit first, before any cold-start material, so AI parses it before
# deciding whether to read Li+config.md and Li+update.md.
#
# Emission time line (#2189): on resume / continue / fork, Claude Code drops a
# SessionStart additionalContext that is byte-identical to one already in the
# transcript (anthropics/claude-code#96698). A resume whose state matches an
# earlier launch then delivers nothing, and an older status line (e.g. a
# `needed` from a launch in between) stays the newest one in context. The
# per-turn re-emit (#1987) does not cover this: it goes silent once the status
# is `unnecessary`. The UTC launch time makes every emission distinct. Remove
# this line once the upstream issue is fixed. Not in the codex ports: the
# dedup is Claude Code host behavior, and the codex ports emit this banner at
# startup only.
UPDATE_STATUS_EMITTED_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null)
if [ "${#UPDATE_REASONS[@]}" -eq 0 ]; then
  UPDATE_STATUS="unnecessary"
  printf '━━━ Li+ update status ━━━\n'
  printf 'LI_PLUS_UPDATE_STATUS=unnecessary tag=%s channel=%s\n' "$TARGET_TAG" "$LI_PLUS_CHANNEL_VAL"
  printf 'Sentinel-skip applies: AI skips Li+update.md re-execution this session. Li+config.md spot read (Read for value lookup, do not execute contents) is permitted.\n'
  printf 'Override: Master input containing "Li+configを実行" / "Li+config を実行" forces the full walkthrough.\n'
  printf 'Emitted at %s (UTC).\n' "$UPDATE_STATUS_EMITTED_AT"
  printf '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n'
else
  REASON_STR=$(printf '%s,' "${UPDATE_REASONS[@]}")
  REASON_STR="${REASON_STR%,}"
  printf '━━━ Li+ update status ━━━\n'
  printf 'LI_PLUS_UPDATE_STATUS=needed reason=%s\n' "$REASON_STR"
  [ -z "$SOURCE_FAILURE" ] || printf '%s\n' "$SOURCE_FAILURE"
  printf 'AI must read Li+config.md and execute Li+update.md walkthrough this session.\n'
  printf 'Emitted at %s (UTC).\n' "$UPDATE_STATUS_EMITTED_AT"
  printf '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n'
fi

# --- update status state for the per-turn re-emit (#1987) ---
# needed -> one line at $STATE_DIR/update-status.txt carrying the target tag and
# the sentinel tag read above; unnecessary -> the file is removed.
# on-user-prompt.sh reads it every turn. Workspace-level: not partitioned by
# AGENT_KEY.
UPDATE_STATE_FILE="$STATE_DIR/update-status.txt"
if [ "$UPDATE_STATUS" = "needed" ]; then
  mkdir -p "$STATE_DIR" 2>/dev/null \
    && printf 'status=needed target=%s adapter=%s\n' "$TARGET_TAG" "$ADAPTER_TAG" > "$UPDATE_STATE_FILE" 2>/dev/null
else
  rm -f "$UPDATE_STATE_FILE" 2>/dev/null
fi

# --- unrecognized config value surfacing (#1804) ---
# A LI_PLUS_CHANNEL value outside the known set matches no branch of the `case`
# above, so TARGET_TAG stays empty and the marker falls to "needed" without ever
# saying why. What is surfaced is the key name and the literal value, not a guess
# at what was meant: normalising `Latest` would pass while `lattest` still fell
# through, so naming the value is what closes the whole silent-fallback class
# rather than its mixed-case part. The fallback behaviour itself is unchanged.
# An empty value is not surfaced -- unset is the documented default
# (docs/guides/configuration.md), and it was already folded into "release" above.
case "$LI_PLUS_CHANNEL_VAL" in
  latest|release|tag) ;;
  *)
    printf '━━━ Li+config: unrecognized value ━━━\n'
    printf 'LI_PLUS_CHANNEL=%s is not one of: latest / release / tag. Values are case-sensitive. No target tag resolved, so the update status above is "needed".\n' "$LI_PLUS_CHANNEL_VAL"
    printf '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n'
    ;;
esac

emit_language_contract

# Emit gh install status marker after update status (only when install was attempted).
if [ -n "$GH_INSTALL_STATUS" ]; then
  printf '━━━ gh install ━━━\n%s\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n' "GH_INSTALL_STATUS=$GH_INSTALL_STATUS"
fi

# --- sha256 helper (portable: prefers sha256sum, falls back to shasum -a 256) ---
sha256_of() {
  local input="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    printf '%s' "$input" | sha256sum | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    printf '%s' "$input" | shasum -a 256 | awk '{print $1}'
  else
    # No sha256 tool available — return empty so the caller treats diff as
    # unavailable and falls back to full emit.
    printf ''
  fi
}

# Section registry (parallel arrays). Keys are stable identifiers used in the
# state JSON; banners are the human-facing section titles; bodies are filled
# below by the gather phase.
SECTION_KEYS=()
SECTION_BANNERS=()
SECTION_BODIES=()

register_section() {
  local key="$1"
  local banner="$2"
  local body="$3"
  SECTION_KEYS+=("$key")
  SECTION_BANNERS+=("$banner")
  SECTION_BODIES+=("$body")
}

# --- coldstart anchor block from rules/evolution/cold-start-synthesis.md ---
# This section is ALWAYS emitted (drift recovery anchor). It is not part of the
# diff-only comparison set.
#
# Anchor = the H1 preamble only, cut at the first H2 semantic tag. The rule file
# is always-on loaded, so emitting it whole put the same text in one session's
# context twice; the preamble is the part the AI applies at the step 3 moment,
# and the H2 sections below it (the surface sections) are what the AI does once a
# surface appears, not applied at the step 3 moment. A file with no H2 section
# emits whole: the cut is an economy and losing the anchor is the worse failure.
# Contract source = docs/requirements/adapter.md R-6 (anchor cut).
COLDSTART_LITERAL=""
if [ -f "$COLDSTART_MD" ]; then
  # Strip frontmatter (lines between first two `---` markers) and H1 line, then
  # stop at the first H2 opening tag seen after the H1.
  COLDSTART_LITERAL=$(awk '
    /^---$/ { n++; next }
    n < 2   { next }
    seen_h1 && /^<[a-z0-9-]+>$/ { exit }
    /^# /   { seen_h1 = 1 }
            { print }
  ' "$COLDSTART_MD" | sed '1{/^# /d;}' | sed '/./,$!d')
fi

# --- recent decision structure index entries (head of file = index) ---
DECISION_HEAD=""
if [ -f "$DECISION_STRUCTURE" ]; then
  DECISION_HEAD=$(head -n 20 "$DECISION_STRUCTURE")
fi
register_section "decision_structure_head" "Decision structure index (docs/records/Decision-Structure.md head)" "$DECISION_HEAD"

# --- rules/ tree (fetch address table for cold-start-loaded rules cache) ---
# Issue #1422: cold-start loads the rule literal text into context, but at the
# judgment moment AI's attention does not always reach back to the underlying
# rule. Emitting the path tree of rules/ as an in-context index lets the AI
# resolve "which rule path should I read" without scanning loose headers across
# the prior emission. Filename = semantic identifier (kebab-case slugify of the
# heading topic) per rules/model/liplus-coding-rule.md Source File Format, so
# the path alone carries enough signal; no description extraction needed here.
#
# Generation is dynamic (per session), not a static artifact, to avoid stale
# cache after rule add / rename. Sits inside the diff-only mode via
# register_section, so unchanged trees do not re-emit.
#
# Scope = rules/ only. skills/ is handled by the host auto-invoke router on a
# separate axis; adapter/ is not a judgment-time fetch target.
RULES_TREE=""
if [ -d "$SOURCE_ROOT/rules" ]; then
  RULES_TREE=$(cd "$SOURCE_ROOT" && find rules -type f -name '*.md' 2>/dev/null | LC_ALL=C sort)
fi
register_section "rules_tree" "Rules tree (fetch address table for rules/ cache)" "$RULES_TREE"

# --- most recent release tag (includes prereleases) ---
LATEST_RELEASE=$(gh release list -R "$LI_PLUS_REPO_SLUG" --limit 3 2>/dev/null \
  | head -n 3)
register_section "recent_releases" "Recent releases (includes prereleases)" "$LATEST_RELEASE"

# --- open issues at status In progress (capped) ---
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

# --- latest self-evaluation entry from host memory (if exists) ---
# Best-effort read only: silent skip when the file is absent. The lookup itself
# is shared with the first-turn-of-the-day run (date_surfaces_resolve_memory
# above, #2325).
date_surfaces_resolve_memory
SELFEVAL_HEAD=""
if [ -n "$SELFEVAL_FOUND" ] && [ -f "$SELFEVAL_FOUND" ]; then
  SELFEVAL_HEAD=$(head -n 15 "$SELFEVAL_FOUND")
fi
register_section "self_eval_head" "Self-evaluation log head (most recent)" "$SELFEVAL_HEAD"

# --- promotion candidates (memory → Li+ source) ---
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
# #1632 F3: every detector below used to read a format nothing writes, so the
# section was empty on every session and an empty surface could not be told
# apart from "nothing crossed the noise floor". Detector 1 matched a
# `root_cause:` / `tags:` line syntax that no spec defines and the log has never
# used; detectors 2 and 3 scanned the flat feedback.md / project.md pair that the
# one-memory-per-file host layout replaced. The formats read below are the ones
# the live artifacts actually carry.
THRESHOLD_N=2
SURFACE_CAP=10

# Memory entry files inside a resolved MEMORY_DIR, under the same one-memory-
# per-file layout. Excluded are the index, the two transient operational files
# that have their own dedicated reader, and the tally: MEMORY.md is the host's
# index, self-evaluation_log.md is read by the self-eval head, and the observation
# surface below reads self-evolution-observation.md. promotion_tally.md stays in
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
  if [ -n "$AXIS_MISSES" ]; then
    PROMOTION_BODY="${PROMOTION_BODY}repeated self-evaluation axis misses:
${AXIS_MISSES}
"
  fi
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
    # entry modified within last 7 days?
    if find "$memfile" -mtime -7 -print 2>/dev/null | grep -q .; then
      RECENT_COUNT=$((RECENT_COUNT + 1))
      if [ "$RECENT_COUNT" -le "$SURFACE_CAP" ]; then
        RECENT_ENTRIES="${RECENT_ENTRIES}  - ${memfile##*/} [$(memory_entry_title "$memfile")]
"
      fi
    fi
  done < <(memory_entry_files "$MEMORY_DIR")
  if [ "$RECENT_COUNT" -ge "$THRESHOLD_N" ]; then
    # A seat-side cleanup can rewrite every entry at once, so the cap is a normal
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
# which re-read every source file once per title (title count x source count
# whole-file reads, plus one grep per token). Source paths are handed over as a
# list file and read with getline, so a workspace path containing spaces stays
# intact. awk emits every qualifying pair; the sort and the cap are applied
# after it, in that order. Sorting first is what makes the truncation stable —
# awk's `for (k in array)` order is unspecified, so capping inside awk would
# pick a different subset per run and churn the sha256 the diff-only emission
# compares against.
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
  find "$SOURCE_ROOT/rules" -type f -name '*.md' 2>/dev/null > "$TMP_SRCLIST"
  find "$SOURCE_ROOT/skills" -maxdepth 2 -type f -name 'SKILL.md' 2>/dev/null >> "$TMP_SRCLIST"
  if [ -s "$TMP_TOKENS" ] && [ -s "$TMP_SRCLIST" ]; then
    OVERLAP_ALL=$(awk -v n="$THRESHOLD_N" -v root="$SOURCE_ROOT/" "$ASCII_LOWER_AWK"'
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
        if (substr(src, 1, length(root)) == root) src = substr(src, length(root) + 1)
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

# --- date-driven surfaces: tally path, disposition log trim, gather ---
# The gather is shared with the first-turn-of-the-day run
# (date_surfaces_gather above, #2325). The trim stays at session start:
# rules/evolution/promotion-judgment.md Tally places it in this hook.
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

# ===================================================================
# Emission phase
# ===================================================================
#
# Always emit cold-start rule anchor first (drift recovery anchor).
emit_section "Cold-start Synthesis (rules/evolution/cold-start-synthesis.md anchor)" "$COLDSTART_LITERAL"

# --- date-driven surfaces (outside the diff-only set, every matcher) ---
# Memo expiry, self-evolution observation and promotion tally expiry, emitted
# before the diff sections so a due item is not
# buried under whatever else changed, and ahead of the non-startup exit so
# every matcher carries them (#2279, #2280): a seat that restarts itself
# reopens the same conversation and arrives as `resume`. Every matcher records
# the run as this day's (#2325), so the first turn after it does not repeat it.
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

# Non-startup matchers (resume / clear / compact / fork): only the cold-start
# anchor and the surfaces outside the diff-only set above are emitted. The work
# context is continuous; re-emitting the diff-only material set would be the
# redundant noise this diff-only design exists to eliminate.
if [ "$MATCHER" != "startup" ]; then
  cat <<EOF
━━━ Cold-start Synthesis: instruction ━━━
Matcher = ${MATCHER}. Session is continuous (resume/clear/compact/fork). Only
the cold-start rule anchor is re-anchored above. Treat the prior session's
in-context state as authoritative; do not re-orient from scratch.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

EOF
  exit 0
fi

# --- diff-only logic (startup matcher only) ---
#
# Compute current fingerprint per section. Load prior fingerprint set from
# state. Emit a section iff its fingerprint differs from the stored value or
# fail-safe (no state / unreadable / sha256 unavailable / node unavailable)
# forces full emit.
#
# JSON handling uses Node.js (`node -e`) instead of an external `jq` binary.
# Node is a safe assumption: it is the runtime Claude Code itself depends on.
# This mirrors adapter/codex/hooks/on-session-start.ps1, which solves the same
# problem with PowerShell-native ConvertFrom-Json/ConvertTo-Json.
FAIL_SAFE_FULL_EMIT=0
FAIL_SAFE_REASON=""

# node availability check (used for state read/parse and state write).
NODE_BIN=""
if command -v node >/dev/null 2>&1; then
  NODE_BIN="node"
fi

# sha256 availability check (used for both current fingerprints and state read).
if [ -z "$(sha256_of probe)" ]; then
  FAIL_SAFE_FULL_EMIT=1
  FAIL_SAFE_REASON="sha256 tool unavailable"
fi

# node availability check: state read and write both require it. Without
# node, diff comparison and state rewrite cannot proceed reliably.
if [ "$FAIL_SAFE_FULL_EMIT" -eq 0 ] && [ -z "$NODE_BIN" ]; then
  FAIL_SAFE_FULL_EMIT=1
  FAIL_SAFE_REASON="node unavailable"
fi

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

# Build current fingerprints and emit per section. NEW_FP_KEYS / NEW_FP_VALS
# are parallel arrays accumulating "last gathered" fingerprints, written out
# as a single JSON object at the end (one node invocation, not one per key).
EMITTED_ANY=0
MARKER_EMITTED=0
NEW_FP_KEYS=()
NEW_FP_VALS=()

i=0
while [ "$i" -lt "${#SECTION_KEYS[@]}" ]; do
  key="${SECTION_KEYS[$i]}"
  banner="${SECTION_BANNERS[$i]}"
  body="${SECTION_BODIES[$i]}"
  i=$((i + 1))

  # Empty body → no section to emit and no fingerprint to record.
  if [ -z "$body" ]; then
    continue
  fi

  current_fp=$(sha256_of "$body")

  prior_fp=""
  if [ "$FAIL_SAFE_FULL_EMIT" -eq 0 ]; then
    prior_fp=$(prior_fp_of "$key")
  fi

  # Record current fingerprint (even if not emitted, so the state always
  # reflects "last gathered" not "last emitted"; this prevents an unchanged
  # section from being re-emitted forever after one stale state read).
  if [ -n "$current_fp" ]; then
    NEW_FP_KEYS+=("$key")
    NEW_FP_VALS+=("$current_fp")
  fi

  if [ "$FAIL_SAFE_FULL_EMIT" -eq 1 ] || [ "$current_fp" != "$prior_fp" ] || [ -z "$current_fp" ]; then
    emit_section "$banner" "$body"
    EMITTED_ANY=1
  fi
done

# If no section emitted under diff-only mode, emit the no-new-material marker
# so the human can still observe that a session boundary occurred (silent
# skip is intentionally avoided — it would hide the session transition).
# The four surfaces outside the diff-only set count as material: pairing a
# just-emitted overdue entry, an expired tally cluster, a
# clone that cannot fetch branches or a due memo with "No new orientation material" would be
# self-contradictory output.
if [ "$EMITTED_ANY" -eq 0 ] && [ "$OBSERVATION_EMITTED" -eq 0 ] && [ "$TALLY_EMITTED" -eq 0 ] && [ "$CLONE_REFSPEC_EMITTED" -eq 0 ] && [ "$MEMO_EMITTED" -eq 0 ] && [ -z "$SOURCE_FAILURE" ] && [ "$FAIL_SAFE_FULL_EMIT" -eq 0 ]; then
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
# fall through to fail-safe full emit).
if [ -n "$NODE_BIN" ]; then
  mkdir -p "$STATE_DIR" 2>/dev/null || true
  # Add a top-level timestamp for human-readable forensics.
  TS=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo "")
  # Pass keys/values/timestamp as argv to node; it assembles and writes the
  # JSON object directly (single invocation, no shell-side JSON string building).
  # Build the interleaved key/value argv list as a real array (avoids fragile
  # word-splitting via command substitution).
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

# --- instruction to the AI: synthesize through Character_Instance ---
if [ "$FAIL_SAFE_FULL_EMIT" -eq 1 ]; then
  cat <<EOF
━━━ Cold-start Synthesis: instruction ━━━
Fail-safe full emit (reason: ${FAIL_SAFE_REASON:-unknown}). All available
material is shown above. Using it, perform Cold-start Synthesis through
Character_Instance:
1. Summarize the current Li+ state (active tag, recent structural shifts, unresolved threads).
2. Report synthesis to the human as the opening orientation.
The hook only gathers material. Judgment and expression belong to the AI.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
EOF
else
  cat <<'EOF'
━━━ Cold-start Synthesis: instruction ━━━
Diff-only emission: only sections changed since the prior session are shown
above (cold-start rule anchor is always re-anchored). Using the diff plus
your loaded layers, perform Cold-start Synthesis through Character_Instance:
1. Summarize the current Li+ state delta (what changed; unresolved threads).
2. Report synthesis to the human as the opening orientation — apply the
   non-redundancy gate in rules/evolution/cold-start-synthesis.md (silent
   skip when no unique insight remains after synthesis).
The hook only gathers material. Judgment and expression belong to the AI.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
EOF
fi

exit 0
