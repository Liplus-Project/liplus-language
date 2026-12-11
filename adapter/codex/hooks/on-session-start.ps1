# Source: adapter/codex/hooks/on-session-start.ps1 ({LI_PLUS_TAG})
# Codex SessionStart hook (Windows native / PowerShell). PRIMARY Windows path.
# Port of adapter/claude/hooks/on-session-start.sh.
#
# Three responsibilities (the first is Codex-specific; Claude gets it from the
# always-loaded .claude/rules/ folder which Codex has no equivalent of):
#   1. RULES INJECTION (Codex-only): read installed .codex/rules/**/*.md
#      and emit them as additionalContext. This is the Codex substitute for
#      Claude's .claude/rules/ always-on folder (#1502 verified design).
#   2. Update-status verification: sentinel tag / config schema / language
#      contract -> emit LI_PLUS_UPDATE_STATUS marker (parsed by AGENTS.md startup
#      block to decide whether to run the Li+config + Li+update walkthrough).
#   3. Cold-start material gathering (decision structure head, releases, open
#      issues, self-eval head, promotion candidates) with diff-only emission.
#
# Codex contract difference vs Claude: SessionStart context injection on Codex
# requires JSON on stdout (hookSpecificOutput.additionalContext). Claude injects
# raw stdout directly. So the WHOLE emission is accumulated into one buffer and
# wrapped into the JSON envelope at the end.
#
# Matchers: startup / resume / clear / compact (see hooks.json / config.toml).
#   startup            -> full pipeline: rules injection + update status +
#                         diff-only cold-start material.
#   resume/clear/compact -> rules re-injection + cold-start rule anchor
#                         re-anchor + the surfaces outside the diff-only set
#                         (work context continuous; no diff eval).
#
# NOTE on rules injection + compact: #1502 leaves "does additionalContext survive
# auto-compaction on Codex" UNVERIFIED (Codex App has no manual /compact). We
# re-inject rules on the compact matcher as the safer-side design; if a future
# real-device test shows additionalContext survives compaction, the compact
# re-injection can be trimmed.
$ErrorActionPreference = 'SilentlyContinue'

# ---------- helpers ----------
$script:BUFFER = [System.Text.StringBuilder]::new()
function Emit([string]$text) { [void]$script:BUFFER.AppendLine($text) }
function Emit-Section([string]$banner, [string]$body) {
  if (-not $body) { return }
  Emit "━━━ $banner ━━━"
  Emit $body
  Emit "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  Emit ''
}
function Sha256Of([string]$s) {
  if ($null -eq $s) { $s = '' }
  $sha = [System.Security.Cryptography.SHA256]::Create()
  $bytes = [System.Text.Encoding]::UTF8.GetBytes($s)
  ($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') }) -join ''
}
function Remove-TaggedTree([string]$path) {
  $resolved = [System.IO.Path]::GetFullPath($path)
  $tempRoot = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath()).TrimEnd('\', '/')
  if ([System.IO.Path]::GetDirectoryName($resolved).TrimEnd('\', '/') -cne $tempRoot -or
      [System.IO.Path]::GetFileName($resolved) -cnotmatch '^liplus-tree-[0-9a-f]{32}$') {
    throw 'Extraction cleanup path outside temporary tree'
  }
  Remove-Item -LiteralPath $resolved -Recurse -Force -ErrorAction SilentlyContinue
}
function Flush-Json {
  # Wrap the accumulated buffer into the Codex SessionStart JSON envelope.
  $ctx = $script:BUFFER.ToString()
  $out = @{
    hookSpecificOutput = @{
      hookEventName     = 'SessionStart'
      additionalContext = $ctx
    }
  }
  # Write raw UTF-8 bytes so non-ASCII survives Windows PowerShell 5.1
  # (default redirected-output encoding is ANSI).
  $json = $out | ConvertTo-Json -Depth 5 -Compress
  $stdout = [System.Console]::OpenStandardOutput()
  $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
  $stdout.Write($bytes, 0, $bytes.Length); $stdout.Flush()
}

# ---------- stdin / paths ----------
$raw = [Console]::In.ReadToEnd()
$payload = $null
if ($raw) { try { $payload = $raw | ConvertFrom-Json } catch { $payload = $null } }

$projectRoot = $null
if ($payload -and $payload.cwd) { $projectRoot = $payload.cwd }
if (-not $projectRoot -and $env:CODEX_PROJECT_DIR) { $projectRoot = $env:CODEX_PROJECT_DIR }
if (-not $projectRoot) { $projectRoot = (Get-Location).Path }

# $liplusDir is set after the target repository resolution below (#2250).
# $coldstartMd / $decisionStruct are set below, after the ref-pinned source
# extraction (#1982) — they read against $sourceRoot, not $liplusDir.
$stateDir        = Join-Path $projectRoot '.codex/state'
$stateFile       = Join-Path $stateDir 'last-cold-start-emit.json'
$adapterFile     = Join-Path $projectRoot 'AGENTS.md'
$configFile      = Join-Path $projectRoot 'Li+config.md'

# Multi-session state partition key (#1811), mirrors the Claude port. Unset
# (the common, single-session-per-workspace case) resolves to the fixed key
# "default" and reproduces the pre-#1811 single-partition behavior exactly.
# See adapter/claude/hooks/on-session-start.sh for the full rationale
# (including why Claude Code's session_id was rejected for this) and
# docs/requirements/adapter.md R-6.
$agentKey = if ($env:LI_PLUS_AGENT_KEY) { $env:LI_PLUS_AGENT_KEY } else { 'default' }

# ---------- run mode (#2325) ----------
# The single argument `date-surfaces` is the first-turn-of-the-day run that
# on-user-prompt.ps1 starts: only the date-driven surfaces are gathered and
# emitted, as plain UTF-8 text rather than the JSON envelope (on-user-prompt.ps1
# wraps its own), the run is recorded, and the hook exits (see the Date-driven
# surfaces block below). No argument = the SessionStart run.
$dateSurfacesOnly = ($args.Count -ge 1 -and [string]$args[0] -ceq 'date-surfaces')

# ---------- matcher resolution ----------
# Codex stdin uses hook_event_name + an optional source/matcher field. We treat
# the SessionStart "source" (startup|resume|clear|compact) the same as Claude's
# matcher. Default = startup.
$matcher = 'startup'
if ($payload) {
  $m = $null
  foreach ($k in @('matcher','source','session_source')) {
    if ($payload.PSObject.Properties[$k] -and $payload.$k) { $m = $payload.$k; break }
  }
  if ($m -cin @('startup','resume','clear','compact')) { $matcher = $m }
}

# ---------- source mode (#2031) ----------
# LI_PLUS_MODE decides where the Li+ source is read from, and nothing else: api
# reads the adapter tag's tree from GitHub, clone reads it out of the local
# clone. Everything the hook emits is the same in both modes. -CaseSensitive for
# parity with the bash ports' `sed` extraction (see the language-pair note below).
$liplusMode = ''
if (Test-Path -LiteralPath $configFile) {
  $ml = Select-String -Encoding UTF8 -LiteralPath $configFile -CaseSensitive -Pattern '^\s*LI_PLUS_MODE\s*=\s*(.*)$' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($ml) { $liplusMode = $ml.Matches[0].Groups[1].Value.Trim() }
}

# ---------- target repository (#2237) ----------
# Every GitHub call below asks the repository LI_PLUS_REPO names, so a seat on a
# fork compares against its own tags. Mirrors the claude port, which holds the
# accepted URL forms and the upstream fallback: scheme and host match
# case-insensitively (`-match`), one trailing `/` then one trailing `.git` is
# dropped, and the rest must be exactly `<owner>/<repo>` (`-cmatch`).
$liplusRepo = 'Liplus-Project/liplus-language'
if (Test-Path -LiteralPath $configFile) {
  $rl = Select-String -Encoding UTF8 -LiteralPath $configFile -CaseSensitive -Pattern '^\s*LI_PLUS_REPO\s*=\s*(.*)$' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($rl) {
    $repoUrl = $rl.Matches[0].Groups[1].Value.Trim()
    $repoPath = $null
    if ($repoUrl -match '^https://github\.com/(.*)$') { $repoPath = $matches[1] }
    elseif ($repoUrl -match '^git@github\.com:(.*)$') { $repoPath = $matches[1] }
    if ($null -ne $repoPath) {
      if ($repoPath.EndsWith('/', [System.StringComparison]::Ordinal)) { $repoPath = $repoPath.Substring(0, $repoPath.Length - 1) }
      if ($repoPath.EndsWith('.git', [System.StringComparison]::Ordinal)) { $repoPath = $repoPath.Substring(0, $repoPath.Length - 4) }
      if ($repoPath -cmatch '^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$') { $liplusRepo = $repoPath }
    }
  }
}
$liplusRepoOwner = $liplusRepo.Split('/')[0]
$liplusRepoName = $liplusRepo.Split('/')[1]
# Clone directory (#2250), mirrors the claude port.
$liplusDir = Join-Path $projectRoot $liplusRepoName

# ===================================================================
# Date-driven surfaces (shared with on-user-prompt.ps1, #2325)
# ===================================================================
# Port of the block of the same name in adapter/claude/hooks/on-session-start.sh,
# which holds the rationale. Memo expiry, self-evolution observation, promotion
# tally expiry and memory consolidate due, and the memory directory two of them
# read, are defined here as functions ahead of every other step, so that one
# body serves the SessionStart run (every matcher) and the first-turn-of-the-day
# run on-user-prompt.ps1 starts with the argument `date-surfaces`. The body stays
# inside this hook file: native hook trust is granted to a hook file's content
# (adapter/codex/hooks-config.md), and a sourced helper would run outside it.

# A candidate qualifies as $memoryDir only when it holds at least one file that
# some $memoryDir consumer reads. Directory existence alone is not the criterion:
# an empty higher-precedence directory would otherwise shadow a populated
# lower-precedence one and silence every consumer at once.
# The marker set is the files $memoryDir consumers read: the observation surface,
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
# surface resolved through $memoryDir until #2018 and reads its own path now, so a
# tally sitting here has no consumer. The member stays because #2018 holds the
# memory-side resolution unchanged: what its removal would move is where a
# directory holding nothing else resolves, and every consumer of that decision is
# one of the other files. A directory whose only member is a pre-#2018 tally
# therefore still claims the slot.
function Test-MemoryDirPopulated {
  param([string]$Dir)
  foreach ($markerFile in @(
      'self-evaluation_log.md',
      'self-evolution-observation.md',
      'MEMORY.md',
      'promotion_tally.md')) {
    if (Test-Path -LiteralPath (Join-Path $Dir $markerFile) -PathType Leaf) { return $true }
  }
  foreach ($markerPrefix in @('feedback', 'project', 'reference', 'user')) {
    $hit = Get-ChildItem -LiteralPath $Dir -Filter "$markerPrefix*.md" -File -ErrorAction SilentlyContinue |
      Select-Object -First 1
    if ($hit) { return $true }
  }
  return $false
}

# Memory directory resolution: the self-evaluation log lookup and the memory
# directory every $memoryDir reader uses (the self-eval head and the promotion
# detectors at session start, the observation and consolidate due surfaces in
# both runs). Sets $selfEvalFound and $memoryDir. Called dot-sourced
# (`. Resolve-DateSurfacesMemory`) so the variables land in the caller's
# scope, as the inline block they were moved from did; the same holds for
# every function of this block.
function Resolve-DateSurfacesMemory {
# self-evaluation log head (workspace-local memory under Codex)
# Codex has no ~/.claude/projects/<slug>/memory; the workspace-local memory/
# directory is the available surface. Best-effort.
$selfEvalFound = ''
foreach ($cand in @(
    (Join-Path $projectRoot 'memory/self-evaluation_log.md'),
    (Join-Path $liplusDir 'memory/self-evaluation_log.md'))) {
  if (Test-Path -LiteralPath $cand) { $selfEvalFound = $cand; break }
}

# Probe the directory directly when self-evaluation_log.md is absent: the other
# $memoryDir readers (promotion detectors, self-evolution observation surface,
# consolidate due surface) must not be silenced by the absence of an unrelated
# file.
$memoryDir = ''
if ($selfEvalFound) {
  $memoryDir = Split-Path -Parent $selfEvalFound
} else {
  foreach ($memCand in @((Join-Path $projectRoot 'memory'), (Join-Path $liplusDir 'memory'))) {
    if (Test-MemoryDirPopulated $memCand) { $memoryDir = $memCand; break }
  }
}
}

# Tally path, resolved on its own: the disposition log trim at session start
# reads it ahead of the gather below.
function Resolve-DateSurfacesTallyFile {
# --- promotion tally expiry surface (due / overdue) ---
# Implements rules/evolution/cold-start-synthesis.md "Promotion Tally Expiry
# Surface" (#1894). Port of the same block in adapter/claude/hooks/on-session-start.sh:
#   expires <= today -> "tally expiry reached"
#   expires <  today -> "tally expiry overdue, threshold judgment not taken"
#
# Same treatment as the observation surface (Get-DateSurfaces) and for the same
# reasons: not passed through Register-Section (date-driven trigger over a
# content-driven body), overdue reported alone, empty body = silent skip, CompareOrdinal on
# ISO YYYY-MM-DD.
#
# No verdict field is read because the tally format carries none: every outcome
# the Threshold Rules name removes the cluster, so a cluster still written down
# is a judgment not yet taken. The occurrence count is carried on the line
# because it selects the Threshold Rules row that applies.
# Resolution is independent of $memoryDir (#2018). The tally is one counting
# surface per host while a memory directory resolves per workspace, and the
# noise floor is a count: a tally held under $memoryDir gives each workspace a
# count of its own, none of which reaches the floor, and nothing reports the
# split. ~/.liplus/ is adapter-neutral on purpose -- under ~/.claude or ~/.codex
# the other adapter reads the file as foreign and is pulled toward keeping one
# of its own, which is that split again. Same file the bash ports resolve,
# which is the point: one host, one tally.
#
# $env:HOME before the automatic $HOME: the bash ports read the variable, and a
# Windows session normally carries none while $HOME holds the profile directory.
# Reading the variable first is what keeps the three ports on one file in a
# session that does carry it.
#
# No fallback to the pre-#2018 memory path: a path that still resolves is a path
# still written to, and a tally written there is counted by nobody. The absent
# file is what tells a caller reaching for the old path.
#
# The resolved path is printed on the body below because no rule names it
# (rules/evolution/promotion-judgment.md Tally leaves the location to the
# adapter), and it is where the agent writes the occurrences this surface counts.
$tallyBody = ''
$tallyFile = ''
$tallyHome = if ($env:HOME) { $env:HOME } else { $HOME }
if ($tallyHome) {
  $tallyCand = Join-Path (Join-Path (Join-Path $tallyHome '.liplus') 'tally') 'promotion_tally.md'
  if (Test-Path -LiteralPath $tallyCand -PathType Leaf) { $tallyFile = $tallyCand }
}
}

# Gather: sets $memoBody, $observationBody, $tallyBody and $consolidateBody.
# Reads $memoryDir (Resolve-DateSurfacesMemory) and $liplusRepo.
function Get-DateSurfaces {
# --- memo expiry surface (outside the diff-only set, every matcher) ---
# Implements rules/evolution/cold-start-synthesis.md "Memo Expiry Surface"
# (#2279, #2292). Two stores, each read whenever present and each silent on its
# own, as in the bash ports. Memo issues: open `memo` issues of the Li+
# repository whose `review_by: YYYY-MM-DD` body line is today or earlier, or
# whose body carries no readable such line; `blocked` and status `In progress`
# are named on the line. The line read as the date is `review_by: ` + a
# calendar date, optional trailing spaces or tabs, nothing else; lines split at
# LF only and one CR before the LF is dropped. Placed ahead of the non-startup
# exit, so resume / clear / compact carry it too. Not a diff-only section: an
# unreviewed memo keeps a byte-identical body. Silent skip on query failure or
# when nothing is due.
$memoBody = ''
$memoParts = @()
$memoToday = (Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
$memoRaw = gh api "search/issues?q=repo:$liplusRepo+is:issue+is:open+label:memo&per_page=100" 2>$null
if ($memoRaw) {
  try {
    $memoRes = ($memoRaw -join "`n") | ConvertFrom-Json
    # Ordered by issue number through [Array]::Sort on integer keys, not
    # Sort-Object, so no culture enters the ordering (same order as node).
    $memoItems = [object[]]@(@($memoRes.items) | Where-Object { $null -ne $_ -and (@($_.labels) | Where-Object { $_ -and $_.name -ceq 'memo' }) })
    $memoKeys = [int[]]@($memoItems | ForEach-Object { [int]$_.number })
    if ($memoItems.Count -gt 1) { [Array]::Sort($memoKeys, $memoItems) }
    $memoLines = @()
    foreach ($i in $memoItems) {
      $due = ''
      foreach ($raw in ([string]$i.body -split "`n")) {
        $line = $raw -replace "`r$", ''
        if ($line -cmatch '^review_by: ([0-9]{4}-[0-9]{2}-[0-9]{2})[ \t]*$') { $due = $Matches[1]; break }
      }
      $parsed = [datetime]::MinValue
      $validDue = $due -and [datetime]::TryParseExact($due, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$parsed)
      if (-not $validDue) { $note = '(no readable review_by line)' }
      elseif ([string]::CompareOrdinal($due, $memoToday) -le 0) { $note = "(review_by $due, DUE)" }
      else { continue }
      $names = @(@($i.labels) | ForEach-Object { $_.name })
      if ($names -ccontains 'blocked') { $note += ' [blocked]' }
      if ($i.status -and $i.status.name -ceq 'In progress') { $note += ' [In progress]' }
      $memoLines += "  - #$($i.number) $($i.title) $note"
    }
    if ($memoLines.Count -gt 0) {
      $allCount = @($memoRes.items).Count
      if ($memoRes.incomplete_results -eq $true -or ($null -ne $memoRes.total_count -and [int]$memoRes.total_count -gt $allCount)) {
        $memoLines += '  (first 100 memo issues scanned; more exist)'
      }
      $memoParts += "$liplusRepo - memo issues at or past review_by, or without one:`n" + ($memoLines -join "`n")
    }
  } catch { $memoParts = @() }
}
# NTL tickets: active tickets whose `review_by` field is today or earlier, read
# through the NTL catalogue CLI (`list-tickets --due`, read-only, catalogue
# fields only), kept in the order the CLI returns. The CLI is `ntlib` on PATH,
# else the Windows installer's NTL.exe at its default location. An owner on the
# ticket is its claim, named on the line. A ticket without `review_by` is not
# read. No CLI, no database, a failing call or nothing due = silent; the memo
# issue part above is unaffected.
$ntlCmd = $null
$ntlArgs = @()
$ntlib = Get-Command ntlib -CommandType Application, ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
if ($ntlib) { $ntlCmd = $ntlib.Source; $ntlArgs = @('list-tickets') }
elseif ($env:LOCALAPPDATA) {
  $ntlExe = Join-Path $env:LOCALAPPDATA 'Programs/Neuron Tickets Library/NTL.exe'
  if (Test-Path -LiteralPath $ntlExe -PathType Leaf) { $ntlCmd = $ntlExe; $ntlArgs = @('--list-tickets') }
}
if ($ntlCmd) {
  try {
    $ntlRaw = & $ntlCmd @ntlArgs --due --as-of $memoToday --sort review_by 2>$null
    if ($ntlRaw) {
      $ntlRes = ($ntlRaw -join "`n") | ConvertFrom-Json
      $ntlLines = @()
      foreach ($t in @($ntlRes.tickets)) {
        if ($null -eq $t -or -not ($t.ticket_id -is [string]) -or $t.state -cne 'active') { continue }
        $due = if ($t.review_by -is [string]) { $t.review_by } else { '' }
        if ($due -cnotmatch '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' -or [string]::CompareOrdinal($due, $memoToday) -gt 0) { continue }
        $note = "(review_by $due, DUE)"
        if ($t.owner -is [string] -and $t.owner) { $note += " [claimed by $($t.owner)]" }
        $ntlLines += "  - $($t.ticket_id) $($t.title) $note"
      }
      if ($ntlLines.Count -gt 0) {
        if ($null -ne $ntlRes.remaining -and [int]$ntlRes.remaining -gt 0) {
          $ntlLines += "  (first $($ntlLines.Count) due tickets listed; more exist)"
        }
        $memoParts += "NTL - memo tickets at or past review_by:`n" + ($ntlLines -join "`n")
      }
    }
  } catch { }
}
if ($memoParts.Count -gt 0) {
  $memoBody = ($memoParts -join "`n") + "`nSurfacing is observation, not auto-action. The review follows`nrules/operations/main-agent-procedures.md Memo review."
}

# --- self-evolution observation surface (due / overdue) ---
# Implements rules/evolution/cold-start-synthesis.md "Self-Evolution Observation
# Surface" (#1537). Port of the same block in adapter/claude/hooks/on-session-start.sh:
#   next_check <= today AND verdict_state == pending -> "observation due"
#   expires    <  today AND verdict_state == pending -> "observation overdue,
#                                                       human judgment needed"
#
# Deliberately NOT passed through Register-Section: the trigger is date-driven
# while the body is content-driven, so an unresolved entry keeps a byte-identical
# body and a fingerprint comparison would surface it once and then suppress it
# for the whole period it still needs attention. Empty body = silent skip.
# An entry past expires is reported as OVERDUE only (overdue carries the
# escalation; reporting it on both axes is noise). CompareOrdinal on ISO
# YYYY-MM-DD is order-preserving and culture-independent.
$observationBody = ''
$observationFile = ''
if ($memoryDir) {
  $obsCand = Join-Path $memoryDir 'self-evolution-observation.md'
  if (Test-Path -LiteralPath $obsCand) { $observationFile = $obsCand }
}
if ($observationFile) {
  $today = (Get-Date).ToString('yyyy-MM-dd')
  $entries = @()
  $cur = $null
  # -cmatch / -cne (not -match / -ne): PowerShell comparison is case-insensitive
  # by default, while the awk ports in the two on-session-start.sh hooks are
  # case-sensitive. Without the c-prefix, `PR:` / `Verdict_State:` / `Pending`
  # would be accepted here and rejected there — same input, different output.
  foreach ($l in (Get-Content -Encoding UTF8 -LiteralPath $observationFile -ErrorAction SilentlyContinue)) {
    if ($l -cmatch '^##\s+observation:\s*(.*)$') {
      if ($cur) { $entries += $cur }
      $cur = @{ name = $matches[1].Trim(); pr = ''; expires = ''; next = ''; state = '' }
      continue
    }
    if ($l -cmatch '^##\s') { if ($cur) { $entries += $cur; $cur = $null }; continue }
    if (-not $cur) { continue }
    if ($l -cmatch '^\s*pr:\s*(.*)$')            { $cur.pr      = $matches[1].Trim(); continue }
    if ($l -cmatch '^\s*expires:\s*(.*)$')       { $cur.expires = $matches[1].Trim(); continue }
    if ($l -cmatch '^\s*next_check:\s*(.*)$')    { $cur.next    = $matches[1].Trim(); continue }
    if ($l -cmatch '^\s*verdict_state:\s*(.*)$') { $cur.state   = $matches[1].Trim(); continue }
  }
  if ($cur) { $entries += $cur }

  $observationList = ''
  foreach ($e in $entries) {
    # Empty descriptor = malformed header; the awk ports drop it in flush().
    if (-not $e.name) { continue }
    if ($e.state -cne 'pending') { continue }
    $label = ''
    if ($e.expires -and ([string]::CompareOrdinal($e.expires, $today) -lt 0)) {
      $label = "OVERDUE (expires $($e.expires), human judgment needed)"
    } elseif ($e.next -and ([string]::CompareOrdinal($e.next, $today) -le 0)) {
      $label = "DUE (next_check $($e.next))"
    }
    if ($label) {
      $suffix = if ($e.pr) { " [PR #$($e.pr)]" } else { '' }
      $observationList += "  - $($label): $($e.name)$suffix`n"
    }
  }
  if ($observationList) {
    $observationBody = "memory/self-evolution-observation.md - entries whose check window has opened:`n" +
      $observationList +
      "Surfacing is observation, not auto-action. Verdict transition (settle / revert /`n" +
      "supersede) follows skills/evolution-observation-entry/SKILL.md."
  }
}

. Resolve-DateSurfacesTallyFile
if ($tallyFile) {
  $today = (Get-Date).ToString('yyyy-MM-dd')
  $clusters = @()
  $curC = $null
  # -cmatch (not -match): same case-sensitivity parity with the awk ports as the
  # observation block above.
  foreach ($l in (Get-Content -Encoding UTF8 -LiteralPath $tallyFile -ErrorAction SilentlyContinue)) {
    if ($l -cmatch '^##\s+cluster:\s*(.*)$') {
      if ($curC) { $clusters += $curC }
      $curC = @{ name = $matches[1].Trim(); expires = ''; occ = 0; inOcc = $false }
      continue
    }
    if ($l -cmatch '^##\s') { if ($curC) { $clusters += $curC; $curC = $null }; continue }
    if (-not $curC) { continue }
    if ($l -cmatch '^\s*expires:\s*(.*)$')   { $curC.expires = $matches[1].Trim(); $curC.inOcc = $false; continue }
    # occurrences: opens the counted region; the region closes at the first
    # line that is neither a "- " bullet nor blank, not at every subsequent
    # "- " line. occurrences: and notes: both use "- " bullets, so counting
    # unconditionally double-counts notes: lines into occ.
    #
    # The close condition reads the region's own content, not the shape of
    # whatever is placed next: everything inside occurrences: is a "- " bullet,
    # so anything else means the region has ended. Closing on a top-level key:
    # alone left the closing role with the neighbour -- a
    # "<!-- disposition log -->" section placed directly after a cluster whose
    # last field is occurrences: is neither a key: line nor a "##" heading, so
    # its bullets were counted into that cluster (#1958).
    #
    # Blank lines do not close: occurrence bullets are separated by blank lines
    # in practice, and closing there would under-count instead.
    if ($l -cmatch '^\s*occurrences:\s*$')   { $curC.inOcc = $true; continue }
    if ($curC.inOcc -and $l -cmatch '^\s*-\s') { $curC.occ++; continue }
    if ($curC.inOcc -and $l -cmatch '^\s*$') { continue }
    if ($curC.inOcc)                         { $curC.inOcc = $false }
    if ($l -cmatch '^\S+:')                  { $curC.inOcc = $false; continue }
  }
  if ($curC) { $clusters += $curC }

  $tallyList = ''
  foreach ($c in $clusters) {
    # Empty descriptor = malformed header; the awk ports drop it in flush().
    if (-not $c.name) { continue }
    $label = ''
    if ($c.expires -and ([string]::CompareOrdinal($c.expires, $today) -lt 0)) {
      $label = "OVERDUE (expires $($c.expires), threshold judgment not taken)"
    } elseif ($c.expires -and ([string]::CompareOrdinal($c.expires, $today) -le 0)) {
      $label = "DUE (expires $($c.expires))"
    }
    if ($label) {
      $tallyList += "  - $($label): $($c.name) [occurrences: $($c.occ)]`n"
    }
  }
  if ($tallyList) {
    $tallyBody = "$tallyFile - clusters whose 3d window has closed:`n" +
      $tallyList +
      "Surfacing is observation, not auto-action. The threshold judgment (issue`n" +
      "creation / merge into an existing promotion-marker issue / deletion) follows`n" +
      "rules/evolution/promotion-judgment.md Threshold Rules."
  }
}

# --- memory consolidate due surface ---
# Implements rules/evolution/cold-start-synthesis.md "Consolidate Due Surface"
# (#2165). Port of the same block in adapter/claude/hooks/on-session-start.sh;
# the rationale for staying out of the diff set, for the read-only scope and for
# the resolution is there. The firing condition is
# rules/evolution/memory-entry-format.md Consolidate Trigger.
#
# Parity with the awk ports: only the head of the index -- its first non-blank
# line -- is read, and a record line below it is no line. The one head read as
# a date is the ASCII line `**Last consolidate run:** YYYY-MM-DD` and nothing
# else (#2182): no space or tab ahead of the label, exactly one space after it,
# nothing after the date (\z, not $, which would also stop ahead of a final
# LF); every other head is no line. -cmatch is case-sensitive like awk; a
# blank line is [ \t] only, not \s, which admits every Unicode space where the
# awk ports read space and tab only; [0-9] rather than \d, which would admit
# non-ASCII digits. A date TryParseExact rejects counts as no line, as the awk
# day_number() rejecting it does, year 0000 included; MEMORY.md absent inside a
# resolved $memoryDir is no line; a date later than today is not due. The file
# is read whole and split at LF only, with one CR before the LF dropped, and any
# other CR kept in the line, because awk ends a line
# at LF only: Get-Content also ends one at a lone CR, which split the ports on
# identical input (#2181). The bytes are decoded as UTF-8 only, with a leading
# UTF-8 BOM dropped by hand as the awk ports do. ReadAllText is not used: it
# re-detects the encoding from any BOM and decodes a UTF-16 index the awk ports
# read as bytes (observed on PowerShell 7.6 and 5.1, 2026-10-11, #2181).
$consolidateDays = 14
$consolidateBody = ''
if ($memoryDir -and (Test-Path -LiteralPath $memoryDir -PathType Container)) {
  $consolidateIndex = Join-Path $memoryDir 'MEMORY.md'
  $consolidateLast = ''
  if (Test-Path -LiteralPath $consolidateIndex -PathType Leaf) {
    $consolidateText = ''
    try {
      $consolidateBytes = [System.IO.File]::ReadAllBytes($consolidateIndex)
      $consolidateOffset = 0
      if ($consolidateBytes.Length -ge 3 -and $consolidateBytes[0] -eq 0xEF -and
          $consolidateBytes[1] -eq 0xBB -and $consolidateBytes[2] -eq 0xBF) { $consolidateOffset = 3 }
      $consolidateText = (New-Object System.Text.UTF8Encoding($false)).GetString(
        $consolidateBytes, $consolidateOffset, $consolidateBytes.Length - $consolidateOffset)
    } catch { $consolidateText = '' }
    foreach ($l in ($consolidateText -csplit "`n")) {
      $l = $l -creplace "`r$", ''
      if ($l -cmatch '^[ \t]*$') { continue }
      if ($l -cmatch '^\*\*Last consolidate run:\*\* ([0-9]{4}-[0-9]{2}-[0-9]{2})\z') {
        $consolidateLast = $matches[1]
      }
      break
    }
  }
  $consolidateParsed = [datetime]::MinValue
  $consolidateReadable = $consolidateLast -and [datetime]::TryParseExact(
    $consolidateLast, 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture,
    [System.Globalization.DateTimeStyles]::None, [ref]$consolidateParsed)
  $consolidateLine = ''
  if (-not $consolidateReadable) {
    $consolidateLine = "  - DUE (no readable **Last consolidate run:** line)`n"
  } else {
    $consolidateAge = ((Get-Date).Date - $consolidateParsed.Date).Days
    if ($consolidateAge -ge $consolidateDays) {
      $consolidateLine = "  - DUE (last run $consolidateLast, $consolidateAge days ago)`n"
    }
  }
  if ($consolidateLine) {
    $consolidateBody = "$consolidateIndex - memory consolidate is due:`n" +
      $consolidateLine +
      "Surfacing is observation, not auto-action. The pass follows`n" +
      "rules/evolution/memory-entry-format.md Consolidate Trigger."
  }
}
}

# Emit: the four surfaces in this order, each silent on an empty body. Sets
# $memoEmitted / $observationEmitted / $tallyEmitted / $consolidateEmitted,
# which the no-new-material marker at session start reads.
function Write-DateSurfaces {
$memoEmitted = $false
if ($memoBody) {
  Emit-Section 'Memo expiry (due)' $memoBody
  $memoEmitted = $true
}

# Emitted before the diff sections so a due/overdue entry is not buried under
# whatever else changed.
$observationEmitted = $false
if ($observationBody) {
  Emit-Section 'Self-evolution observation (due / overdue)' $observationBody
  $observationEmitted = $true
}

# Emitted next to the observation surface, before the diff sections, for the
# same reason: a closed window must not be buried under whatever else changed.
$tallyEmitted = $false
if ($tallyBody) {
  Emit-Section 'Tally expiry (due / overdue)' $tallyBody
  $tallyEmitted = $true
}

# Emitted next to the two surfaces above, before the diff sections, for the same
# reason: an open consolidate window must not be buried under whatever else
# changed.
$consolidateEmitted = $false
if ($consolidateBody) {
  Emit-Section 'Memory consolidate (due)' $consolidateBody
  $consolidateEmitted = $true
}
}

# Day record (#2325): $stateDir/date-surfaces-last-run.txt, one line per
# LI_PLUS_AGENT_KEY, `<key><TAB><local time YYYY-MM-DDTHH:MM>`. Same file
# shape, same key mapping (tab, CR and LF written as `_`) and same
# read-merge-write as the bash ports, which hold the rationale. Written as UTF-8
# without a BOM through System.IO.File, with LF line ends, so the three ports
# write the same bytes; the time is formatted with the invariant culture so no
# culture's calendar or digits enter it.
function Write-DateSurfacesRecord {
  $recordFile = Join-Path $stateDir 'date-surfaces-last-run.txt'
  $recordKey = $agentKey -creplace "[`t`r`n]", '_'
  $recordStamp = (Get-Date).ToString("yyyy-MM-dd'T'HH:mm", [System.Globalization.CultureInfo]::InvariantCulture)
  $recordTmp = "$recordFile.$PID"
  try {
    $recordEnc = New-Object System.Text.UTF8Encoding($false)
    [void][System.IO.Directory]::CreateDirectory($stateDir)
    $recordKept = New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $recordFile -PathType Leaf) {
      foreach ($recordLine in ([System.IO.File]::ReadAllText($recordFile, $recordEnc) -csplit "`n")) {
        if ($recordLine.Length -eq 0) { continue }
        if (($recordLine -csplit "`t", 2)[0] -ceq $recordKey) { continue }
        $recordKept.Add($recordLine)
      }
    }
    $recordKept.Add("$recordKey`t$recordStamp")
    [System.IO.File]::WriteAllText($recordTmp, (($recordKept -join "`n") + "`n"), $recordEnc)
    Move-Item -LiteralPath $recordTmp -Destination $recordFile -Force -ErrorAction Stop
  } catch {
    if (Test-Path -LiteralPath $recordTmp) { Remove-Item -LiteralPath $recordTmp -Force -ErrorAction SilentlyContinue }
  }
}

if ($dateSurfacesOnly) {
  . Resolve-DateSurfacesMemory
  . Get-DateSurfaces
  . Write-DateSurfaces
  . Write-DateSurfacesRecord
  # Raw UTF-8 bytes, no BOM: on-user-prompt.ps1 reads this stream as UTF-8.
  $dateSurfacesBytes = [System.Text.Encoding]::UTF8.GetBytes($script:BUFFER.ToString())
  $dateSurfacesOut = [System.Console]::OpenStandardOutput()
  $dateSurfacesOut.Write($dateSurfacesBytes, 0, $dateSurfacesBytes.Length); $dateSurfacesOut.Flush()
  exit 0
}

# ---------- guard: liplus source not resolved yet (pre-bootstrap) ----------
# api mode holds no clone by design, so a missing clone is not "unresolved" there.
if ($liplusMode -cne 'api' -and -not (Test-Path -LiteralPath $liplusDir)) {
  Emit '━━━ Li+ update status ━━━'
  Emit 'LI_PLUS_UPDATE_STATUS=needed reason=liplus-source-unresolved'
  Emit "$liplusRepoName clone not found under workspace root. Run the Li+config / Li+update walkthrough."
  Emit '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━'
  Flush-Json
  exit 0
}

# ===================================================================
# Ref-pinned source extraction (#1982): skills/ and docs/
# content below resolves against the clone's object database at the
# adapter's OWN installed sentinel tag, not against the clone's working
# tree. The clone's HEAD/working tree is shared with other sessions and
# with Phase 5's USER_REPO dev-checkout of this same repository
# (Li+update.md Phase 5.1), and its position is no longer a resolution
# surface Li+update or this hook may depend on (Li+update.md Phase 3.2).
# $adapterTag is read from this file's own rendered sentinel, so a
# workspace mid-way between two tags still reads the tag its OWN installed
# hook was generated from, not whatever tag happens to be newest.
# An unresolved tag (or missing git/sentinel) retains the pre-#1982 fallback.
# Once resolved, extraction failure stops rather than reading the working tree.
$adapterTag = ''
if (Test-Path -LiteralPath $adapterFile) {
  $line = Select-String -Encoding UTF8 -LiteralPath $adapterFile -CaseSensitive -Pattern '^# --- Li\+ BEGIN \(([^)]*)\) ---' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($line) { $adapterTag = $line.Matches[0].Groups[1].Value }
}
#
# api mode (#2031): the same tag's tree comes from the GitHub tarball instead of
# the clone, cached at {workspace_root}/.liplus-extract/<tag>/ — the directory
# Li+update.md Phase 3.2 resolves source into in both modes. Mirrors the claude
# port; the rationale for the cache and the partial-then-rename step is there.
# The gh -> tar pipe runs inside the platform shell, not a PowerShell pipeline:
# Windows PowerShell 5.1 decodes a native command's stdout as text, which
# corrupts a gzip stream. The shell runs in the partial directory, so no path
# is quoted into its command line.
# The rename is Directory.Move, not Move-Item (#2033): Move-Item onto a directory
# a peer session renamed into place first nests the partial inside it, while
# Directory.Move fails on an existing destination and leaves the partial for
# the removal below.
$sourceRoot = $liplusDir
$gitTreeTmp = $null
if ($liplusMode -ceq 'api') {
  if ($adapterTag) {
    $extractRoot = Join-Path $projectRoot '.liplus-extract'
    $tagDir = Join-Path $extractRoot $adapterTag
    if (-not (Test-Path -LiteralPath $tagDir) -and (Get-Command gh -ErrorAction SilentlyContinue) -and (Get-Command tar -ErrorAction SilentlyContinue)) {
      $partialDir = Join-Path $extractRoot ('.partial-' + $PID)
      New-Item -ItemType Directory -Path $partialDir -Force -ErrorAction SilentlyContinue | Out-Null
      $tarballApi = "repos/$liplusRepo/tarball/$adapterTag"
      $pushed = $false
      try {
        Push-Location -LiteralPath $partialDir -ErrorAction Stop
        $pushed = $true
        if ($env:OS -eq 'Windows_NT') {
          $env:LIPLUS_TARBALL_API = $tarballApi
          & cmd.exe /d /c 'gh api %LIPLUS_TARBALL_API% 2>nul | tar -xzf - --strip-components=1 2>nul'
        } else {
          & sh -c 'gh api "$1" 2>/dev/null | tar -xzf - --strip-components=1 2>/dev/null' sh $tarballApi
        }
      } catch {
      } finally {
        if ($pushed) { Pop-Location }
        Remove-Item Env:LIPLUS_TARBALL_API -ErrorAction SilentlyContinue
      }
      if (Test-Path -LiteralPath (Join-Path $partialDir 'rules')) {
        try { [System.IO.Directory]::Move($partialDir, $tagDir) } catch {}
      }
      Remove-Item -LiteralPath $partialDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $tagDir) { $sourceRoot = $tagDir }
  }
} elseif ($adapterTag -and (Test-Path -LiteralPath (Join-Path $liplusDir '.git')) -and (Get-Command git -ErrorAction SilentlyContinue)) {
  & git -C $liplusDir rev-parse --verify "$adapterTag^{commit}" 2>$null | Out-Null
  if ($LASTEXITCODE -eq 0) {
    $candidateTmp = Join-Path ([System.IO.Path]::GetTempPath()) ('liplus-tree-' + [System.Guid]::NewGuid().ToString('N'))
    $archiveFile = Join-Path $candidateTmp 'source.tar'
    $archiveOk = $false
    try {
      New-Item -ItemType Directory -Path $candidateTmp -ErrorAction Stop | Out-Null
      # --output keeps native binary stdout out of the PS5.1 text pipeline.
      & git -C $liplusDir archive "--output=$archiveFile" $adapterTag -- skills docs 2>$null
      if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $archiveFile -PathType Leaf)) { throw 'git archive failed' }
      & tar -xf $archiveFile -C $candidateTmp 2>$null
      if ($LASTEXITCODE -ne 0) { throw 'tar failed' }
      if (-not ((Test-Path -LiteralPath (Join-Path $candidateTmp 'docs/records/Decision-Structure.md') -PathType Leaf) -or
                (Test-Path -LiteralPath (Join-Path $candidateTmp 'docs/Decision-Structure.md') -PathType Leaf)) -or
          -not @(Get-ChildItem -LiteralPath (Join-Path $candidateTmp 'skills') -Recurse -Filter 'SKILL.md' -File -ErrorAction Stop).Count) {
        throw 'required extracted source absent'
      }
      $archiveOk = $true
    } catch { $archiveOk = $false }
    finally { Remove-Item -LiteralPath $archiveFile -Force -ErrorAction SilentlyContinue }
    if ($archiveOk) {
      $sourceRoot = $candidateTmp
      $gitTreeTmp = $candidateTmp
    } else {
      Remove-TaggedTree $candidateTmp
      Emit '━━━ Li+ update status ━━━'
      Emit 'LI_PLUS_UPDATE_STATUS=needed reason=liplus-source-unresolved'
      Emit 'Installed sentinel tag resolved, but skills/docs extraction failed. Check git/tar and the tagged source.'
      Emit '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━'
      Flush-Json
      exit 0
    }
  }
}
$rulesRoot = Join-Path $projectRoot '.codex/rules'
$coldstartMd = Join-Path $rulesRoot 'evolution/cold-start-synthesis.md'
$rulesPresent = $false
try {
  $ruleManifest = Get-Content -LiteralPath (Join-Path $stateDir 'liplus-rules.json') -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
  if (($ruleManifest.version -isnot [int] -and $ruleManifest.version -isnot [long]) -or
      $ruleManifest.version -cne 1 -or $ruleManifest.files -isnot [System.Management.Automation.PSCustomObject] -or
      -not $ruleManifest.files.PSObject.Properties['evolution/cold-start-synthesis.md']) {
    throw 'Invalid installed rule manifest'
  }
  foreach ($entry in $ruleManifest.files.PSObject.Properties) {
    $relative = $entry.Name
    $segments = $relative.Split('/')
    if ($relative.StartsWith('/') -or $relative.Contains('\') -or $relative.Contains(':') -or
        -not $relative.EndsWith('.md', [System.StringComparison]::Ordinal) -or
        $relative -ceq 'model/character_Instance.md' -or
        @($segments | Where-Object { $_ -ceq '' -or $_ -ceq '.' -or $_ -ceq '..' }).Count -gt 0 -or
        $entry.Value -isnot [string] -or $entry.Value -cnotmatch '^[0-9a-f]{64}$' -or
        -not (Test-Path -LiteralPath (Join-Path $rulesRoot $relative) -PathType Leaf)) {
      throw 'Invalid or missing installed rule'
    }
  }
  $rulesPresent = $true
} catch { $rulesPresent = $false }
if (-not $rulesPresent) {
  Emit '━━━ Li+ update status ━━━'
  Emit 'LI_PLUS_UPDATE_STATUS=needed reason=installed-rules-missing'
  Emit 'Install the .codex/rules mirror through Li+update Phase 4 codex.'
  Emit '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━'
  Flush-Json
  if ($gitTreeTmp) { Remove-TaggedTree $gitTreeTmp }
  exit 0
}
# The index moved to docs/records/ (#2303); a source tree from an earlier tag
# still carries it at the top-level docs/ path.
$decisionStruct = Join-Path $sourceRoot 'docs/records/Decision-Structure.md'
if (-not (Test-Path -LiteralPath $decisionStruct -PathType Leaf)) { $decisionStruct = Join-Path $sourceRoot 'docs/Decision-Structure.md' }

# ===================================================================
# RULES INJECTION (Codex-only; substitute for Claude .claude/rules/)
# ===================================================================
# Read installed .codex/rules/**/*.md and emit the literal bodies. This is
# the always-on rules surface for Codex. Runs on EVERY matcher (startup and
# resume/clear/compact) because Codex has no folder-level persistence — the
# only always-on substrate is re-injection per session boundary.
# Ordered on the forward-slashed relative path with an ordinal comparer, so the
# emission order matches the bash ports' `find rules ... | LC_ALL=C sort` on both
# axes at once: `Sort-Object` is culture-aware, and `FullName` would order on the
# native separator instead of the `/` the bash ports compare.
if (Test-Path -LiteralPath $rulesRoot) {
  $ruleFiles = [string[]]@(
    Get-ChildItem -LiteralPath $rulesRoot -Recurse -Filter '*.md' -File -ErrorAction SilentlyContinue |
      Where-Object { $_.FullName -cne (Join-Path $rulesRoot 'model/character_Instance.md') } |
      ForEach-Object { $_.FullName.Substring($rulesRoot.Length).TrimStart('\', '/') -replace '\\', '/' })
  if ($ruleFiles.Count -gt 0) {
    [Array]::Sort($ruleFiles, [System.StringComparer]::Ordinal)
    Emit '━━━ Li+ rules (always-on; injected because Codex has no .claude/rules equivalent) ━━━'
    foreach ($rel in $ruleFiles) {
      $content = Get-Content -Encoding UTF8 -LiteralPath (Join-Path $rulesRoot $rel) -Raw -ErrorAction SilentlyContinue
      Emit "----- .codex/rules/$rel -----"
      Emit $content
      Emit ''
    }
    Emit '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━'
    Emit ''
  }
}

# ===================================================================
# Language contract values (every matcher)
# ===================================================================
# Issue #1575. Resolved outside the startup-only block below because the values
# must be in context on every session entry point, the same way the always-on
# rules above are re-injected on every matcher. The startup-only axis 3 check
# reuses what this block resolved.
# -CaseSensitive is required for parity with the two bash ports, whose `sed`
# extraction is case-sensitive; without it PowerShell resolves a lowercase key
# spelling that the bash ports leave unset, and one Li+config.md would yield
# two different language contracts depending on the host adapter.
#
# This applies to EVERY Li+config.md / sentinel-tag extraction in this file, not
# only to the language pair below. It was stated here when the language keys were
# pinned (#1581) but left unapplied to the other three (#1632 F5): with
# `li_plus_channel=tag` spelled lowercase, `.ps1` resolved `tag` and queried
# `git ls-remote` while `.sh` left it unset and fell back to the `release`
# default and `gh release list` — so LI_PLUS_UPDATE_STATUS differed by host for
# one and the same workspace. The four sites are: the language pair below, the
# adapter sentinel tag, LI_PLUS_CHANNEL, and the legacy-schema probe.
# Memory-file scans elsewhere in this file match `^## ` and carry no letters, so
# the flag would be inert there.
$baseLang = ''
$projLang = ''
if (Test-Path -LiteralPath $configFile) {
  $bl = Select-String -Encoding UTF8 -LiteralPath $configFile -CaseSensitive -Pattern '^\s*LI_PLUS_BASE_LANGUAGE\s*=\s*(.*)$' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($bl) { $baseLang = $bl.Matches[0].Groups[1].Value.Trim() }
  $pl = Select-String -Encoding UTF8 -LiteralPath $configFile -CaseSensitive -Pattern '^\s*LI_PLUS_PROJECT_LANGUAGE\s*=\s*(.*)$' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($pl) { $projLang = $pl.Matches[0].Groups[1].Value.Trim() }
}

# ===================================================================
# Update sentinel-skip verification (axes 1-3) — startup matcher only.
# On resume/clear/compact the work context is continuous, so we do not re-run
# the update-status verification. Rules were already re-injected above, and the
# language contract block above is emitted on every matcher; the Claude port
# re-emits its update status on every matcher too, so this startup gate is a
# Codex-side choice, not a shared design.
# ===================================================================
if ($matcher -ceq 'startup') {
  $updateReasons = @()

  # --- axis 1: adapter sentinel tag vs current target tag ---
  # $adapterTag was already extracted above (ref-pinned source extraction,
  # #1982) — every matcher needs it, not just startup, so it is not
  # re-extracted here.

  $channel = ''
  if (Test-Path -LiteralPath $configFile) {
    $cl = Select-String -Encoding UTF8 -LiteralPath $configFile -CaseSensitive -Pattern '^\s*LI_PLUS_CHANNEL\s*=\s*(.*)$' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cl) { $channel = $cl.Matches[0].Groups[1].Value.Trim() }
  }
  if (-not $channel) { $channel = 'release' }

  # -CaseSensitive: PowerShell `switch` matches case-insensitively by default,
  # while the `case` statements in the two on-session-start.sh ports are
  # case-sensitive. Without the flag, `LI_PLUS_CHANNEL=Latest` resolved a tag
  # here and resolved nothing there, so one workspace produced two different
  # LI_PLUS_UPDATE_STATUS values depending on which host adapter ran (#1804).
  $targetTag = ''
  switch -CaseSensitive ($channel) {
    'latest' { $targetTag = (gh release view --repo $liplusRepo --json tagName --jq '.tagName' 2>$null) }
    'release' { $targetTag = (gh release list --repo $liplusRepo --limit 1 --json tagName --jq '.[0].tagName' 2>$null) }
    'tag' {
      # ls-remote is the only source of truth (stale local clone must not emit a
      # false "unnecessary"). On failure leave empty -> forces "needed".
      # api mode has no clone to ask, so it asks the repository URL directly.
      if ($liplusMode -ceq 'api') {
        $remote = git ls-remote --tags --sort=-v:refname "https://github.com/$liplusRepo" 2>$null
      } else {
        $remote = git -C $liplusDir ls-remote --tags --sort=-v:refname origin 2>$null
      }
      if ($remote) {
        $targetTag = ($remote -split "`n" |
          ForEach-Object { if ($_ -match 'refs/tags/(.+?)(\^\{\})?$') { $matches[1] } } |
          Select-Object -First 1)
      }
    }
  }
  if ($targetTag) { $targetTag = $targetTag.Trim() }

  if (-not $adapterTag -or -not $targetTag -or ($adapterTag -ne $targetTag)) {
    $at = if ($adapterTag) { $adapterTag } else { 'unknown' }
    $tt = if ($targetTag) { $targetTag } else { 'unknown' }
    $updateReasons += "sentinel-tag(adapter=$at,target=$tt)"
  }

  # --- axis 2: Li+config.md schema canonical (no legacy keys) ---
  if (Test-Path -LiteralPath $configFile) {
    $legacy = Select-String -Encoding UTF8 -LiteralPath $configFile -CaseSensitive -Pattern '^\s*(LI_PLUS_REPOSITORY|USER_REPOSITORY|USER_REPOSITORY_EXECUTION_MODE)\s*=|^\s*[^#\s][^=]*_EXECUTION_MODE\s*=' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($legacy) { $updateReasons += 'legacy-schema-keys-present' }
  }

  # --- axis 3: language contract resolved (values resolved above, every matcher) ---
  if (-not $baseLang -or -not $projLang) {
    $b = if ($baseLang) { $baseLang } else { 'unset' }
    $p = if ($projLang) { $projLang } else { 'unset' }
    $updateReasons += "language-contract-unresolved(base=$b,project=$p)"
  }

  # --- emit update status marker ---
  if ($updateReasons.Count -eq 0) {
    Emit '━━━ Li+ update status ━━━'
    Emit "LI_PLUS_UPDATE_STATUS=unnecessary tag=$targetTag channel=$channel"
    Emit 'Sentinel-skip applies: AI skips Li+update.md re-execution this session. Li+config.md spot read (Read for value lookup, do not execute contents) is permitted.'
    Emit 'Override: Master input containing "Li+configを実行" / "Li+config を実行" forces the full walkthrough.'
    Emit '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━'
    Emit ''
  } else {
    $reasonStr = ($updateReasons -join ',')
    Emit '━━━ Li+ update status ━━━'
    Emit "LI_PLUS_UPDATE_STATUS=needed reason=$reasonStr"
    Emit 'AI must read Li+config.md and execute Li+update.md walkthrough this session.'
    Emit '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━'
    Emit ''
  }

  # --- update status state for the per-turn re-emit (#1987) ---
  # Mirrors the claude port: needed -> one line at $stateDir/update-status.txt,
  # unnecessary -> removed. Read by on-user-prompt.ps1 / .sh every turn.
  # Workspace-level: not partitioned by $agentKey. Written BOM-less so the .sh
  # reader's anchored match sees `status=` at column 0.
  $updateStateFile = Join-Path $stateDir 'update-status.txt'
  if ($updateReasons.Count -ne 0) {
    try {
      if (-not (Test-Path -LiteralPath $stateDir)) { New-Item -ItemType Directory -Path $stateDir -Force | Out-Null }
      [System.IO.File]::WriteAllText($updateStateFile, "status=needed target=$targetTag adapter=$adapterTag`n")
    } catch { }
  } else {
    Remove-Item -LiteralPath $updateStateFile -Force -ErrorAction SilentlyContinue
  }

  # --- unrecognized config value surfacing (#1804) ---
  # Rationale is in the claude port this one mirrors. -cne, not -ne: see the
  # -CaseSensitive note on the switch above.
  if ($channel -cne 'latest' -and $channel -cne 'release' -and $channel -cne 'tag') {
    Emit '━━━ Li+config: unrecognized value ━━━'
    Emit "LI_PLUS_CHANNEL=$channel is not one of: latest / release / tag. Values are case-sensitive. No target tag resolved, so the update status above is ""needed""."
    Emit '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━'
    Emit ''
  }
}

# --- emit language contract values (every matcher) ---
# Issue #1575: the contract text is always in context (adapter AGENTS.md) but
# its values were not, because resolving them was written as "read
# Li+config.md" and that file is not auto-loaded. Emitting the values the hook
# already holds removes the read step without baking anything into a generated
# file. Emitted on every path that reaches here, with an unresolved value
# rendered as 'unset', so inside a bootstrapped session the block's absence
# never has to be distinguished from an unresolved value. The unresolved-source
# guard exits well before this point and emits no language marker at all; the
# adapter Workspace_Language_Contract routes that state to the same ask-human
# branch as 'unset'.
$emitBase = if ($baseLang) { $baseLang } else { 'unset' }
$emitProj = if ($projLang) { $projLang } else { 'unset' }
Emit '━━━ Li+ language contract ━━━'
Emit "LI_PLUS_BASE_LANGUAGE=$emitBase"
Emit "LI_PLUS_PROJECT_LANGUAGE=$emitProj"
Emit 'Resolved from Li+config.md at session start. Definitions, scope and precedence: Workspace_Language_Contract (adapter AGENTS.md).'
Emit '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━'
Emit ''

# ===================================================================
# Cold-start material gathering
# ===================================================================

# --- coldstart anchor block (ALWAYS emitted; drift recovery anchor) ---
# Anchor = the H1 preamble only, cut at the first H2 semantic tag. The rule file
# is always-on loaded, so emitting it whole put the same text in one session's
# context twice. A file with no H2 section emits whole. Contract source =
# docs/requirements/adapter.md R-6 (anchor cut).
$coldstartLiteral = ''
if (Test-Path -LiteralPath $coldstartMd) {
  $lines = Get-Content -Encoding UTF8 -LiteralPath $coldstartMd -ErrorAction SilentlyContinue
  # Strip frontmatter (between first two --- markers) and a leading H1 line.
  $dashCount = 0
  $afterFm = @()
  $seenH1 = $false
  foreach ($l in $lines) {
    if ($l -eq '---') { $dashCount++; continue }
    if ($dashCount -lt 2) { continue }
    if ($seenH1 -and $l -match '^<[a-z0-9-]+>$') { break }
    if ($l -match '^# ') { $seenH1 = $true }
    $afterFm += $l
  }
  # Drop a leading H1, then drop leading and trailing blank lines.
  if ($afterFm.Count -gt 0 -and $afterFm[0] -match '^# ') { $afterFm = @($afterFm | Select-Object -Skip 1) }
  while ($afterFm.Count -gt 0 -and $afterFm[0].Trim() -eq '') { $afterFm = @($afterFm | Select-Object -Skip 1) }
  while ($afterFm.Count -gt 0 -and $afterFm[-1].Trim() -eq '') { $afterFm = @($afterFm | Select-Object -First ($afterFm.Count - 1)) }
  $coldstartLiteral = ($afterFm -join "`n")
}
Emit-Section 'Cold-start Synthesis (rules/evolution/cold-start-synthesis.md anchor)' $coldstartLiteral

# ===================================================================
# Date-driven surfaces (every matcher, #2279, #2280, #2325)
# ===================================================================
# Memo expiry, self-evolution observation, promotion tally expiry and memory
# consolidate due, gathered and emitted here, ahead of the non-startup exit:
# a seat that restarts itself reopens the same conversation and arrives as
# `resume`. The memory directory two of them read is resolved here for the same
# reason; the promotion detectors below the exit read the same $memoryDir.
# Every matcher records the run as this day's (#2325), so the first turn after
# it does not repeat it. The functions are shared with the
# first-turn-of-the-day run (Date-driven surfaces block above); the trim stays
# here: rules/evolution/promotion-judgment.md Tally places it in this hook.
. Resolve-DateSurfacesMemory
. Resolve-DateSurfacesTallyFile

# --- disposition log retention (#2107) ---
# Port of the bash block of the same name; the contract and the reasons for
# placing the trim at session start rather than at the write are stated there
# and are not repeated here.
#
# Same scope as the awk ports: bullets after the `<!-- disposition log -->`
# marker up to a following `##` heading; a bullet whose leading date does not
# parse as a calendar date is kept. ParseExact with the invariant culture
# rejects the same impossible dates the awk day_number() rejects (month 13,
# February 30). -cmatch keeps the marker and heading matches case-sensitive,
# as in the awk ports.
#
# Read and written as UTF-8 without a BOM through System.IO.File, not
# Get-Content / Set-Content: Windows PowerShell 5.1 (the `powershell` that
# hooks.json commandWindows launches) writes a BOM under -Encoding UTF8 --
# about_Character_Encoding for 5.1 lists "UTF8 Uses UTF-8 (with BOM)"
# (https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_character_encoding?view=powershell-5.1).
# Splitting on LF and rejoining with LF writes every kept line back as read,
# CR included. Rewritten only when a line was removed, through a temporary file
# in the same directory moved over it.
$tallyRetentionDays = 14
if ($tallyFile) {
  $trimTmp = ''
  try {
    $trimEnc = New-Object System.Text.UTF8Encoding($false)
    $trimNow = (Get-Date).Date
    $trimLines = [System.IO.File]::ReadAllText($tallyFile, $trimEnc) -split "`n"
    $trimKept = New-Object System.Collections.Generic.List[string]
    $trimInLog = $false
    $trimRemoved = 0
    foreach ($raw in $trimLines) {
      $line = $raw.TrimEnd("`r")
      if ($line -cmatch '^\s*<!--\s*disposition log\s*-->\s*$') { $trimInLog = $true; $trimKept.Add($raw); continue }
      if ($line -cmatch '^##\s') { $trimInLog = $false }
      if ($trimInLog -and $line -cmatch '^\s*-\s+([0-9]{4}-[0-9]{2}-[0-9]{2})([^0-9]|$)') {
        $lineDate = [datetime]::MinValue
        if ([datetime]::TryParseExact($matches[1], 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$lineDate)) {
          if (($trimNow - $lineDate).Days -gt $tallyRetentionDays) { $trimRemoved++; continue }
        }
      }
      $trimKept.Add($raw)
    }
    if ($trimRemoved -gt 0) {
      $trimTmp = "$tallyFile.trim.$PID"
      [System.IO.File]::WriteAllText($trimTmp, ($trimKept -join "`n"), $trimEnc)
      Move-Item -LiteralPath $trimTmp -Destination $tallyFile -Force -ErrorAction Stop
    }
  } catch {
    if ($trimTmp -and (Test-Path -LiteralPath $trimTmp)) { Remove-Item -LiteralPath $trimTmp -Force -ErrorAction SilentlyContinue }
  }
}

. Get-DateSurfaces
. Write-DateSurfaces
. Write-DateSurfacesRecord

# --- clone branch fetch surface (outside the diff-only set) ---
# Implements rules/evolution/cold-start-synthesis.md "Clone Branch Fetch
# Surface". Port of the same block in
# adapter/claude/hooks/on-session-start.sh; the rationale for the placement, for
# staying out of the diff set, and for staying off LI_PLUS_UPDATE_STATUS is
# there. State-driven trigger, so nothing here reads a date and nothing has to
# be removed: the emission stops when the condition stops holding.
# -cmatch, not -match: git ref names are case-sensitive and the two bash ports
# compare case-sensitively.
$cloneRefspecEmitted = $false
if ((Test-Path -LiteralPath (Join-Path $liplusDir '.git')) -and (Get-Command git -ErrorAction SilentlyContinue)) {
  $cloneFetchRefspecs = @(git -C $liplusDir config --get-all remote.origin.fetch 2>$null)
  # Source side only, as in the two bash ports: the src half of [+]<src>:<dst>,
  # skipping ^<pattern> exclusions. Ordinal comparison, not StartsWith's
  # culture-sensitive default -- git ref names are case-sensitive.
  $cloneBranchMapped = $false
  foreach ($cloneRefspec in $cloneFetchRefspecs) {
    if (-not $cloneRefspec) { continue }
    $spec = $cloneRefspec.Trim()
    if (-not $spec -or $spec.StartsWith('^', [System.StringComparison]::Ordinal)) { continue }
    $src = $spec.TrimStart('+')
    $colon = $src.IndexOf(':')
    if ($colon -ge 0) { $src = $src.Substring(0, $colon) }
    if ($src.StartsWith('refs/heads/', [System.StringComparison]::Ordinal)) { $cloneBranchMapped = $true }
  }
  if (-not $cloneBranchMapped) {
    $configured = if ($cloneFetchRefspecs -and ($cloneFetchRefspecs -join ' ').Trim()) { ($cloneFetchRefspecs -join ' ').Trim() } else { '(none)' }
    Emit-Section 'Clone cannot fetch branches' @"
$liplusDir - remote.origin.fetch maps no branch.
  configured: $configured
  expected: at least one refspec whose source side is under refs/heads/
Tags still resolve, so fetch --tags succeeds and a bare git fetch origin is a
silent no-op; local branches never advance, so a worktree or a build taken from
a local branch is taken from a stale tree.
Surfacing is observation, not auto-action. The repair (one git config --add
remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*' line) writes shared
local git state and is taken on a human go-sign; name this to the human and stop
there. Contract = rules/evolution/cold-start-synthesis.md Clone Branch Fetch
Surface.
"@
    $cloneRefspecEmitted = $true
  }
}

# Non-startup matchers: rules were re-injected, the cold-start anchor and the
# surfaces outside the diff-only set emitted; stop.
if ($matcher -cne 'startup') {
  Emit '━━━ Cold-start Synthesis: instruction ━━━'
  Emit "Matcher = $matcher. Session is continuous (resume/clear/compact). Rules were"
  Emit 'reinjected and the cold-start rule anchor re-anchored above. Treat the prior'
  Emit "session's in-context state as authoritative; do not re-orient from scratch."
  Emit '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━'
  if ($gitTreeTmp) { Remove-TaggedTree $gitTreeTmp }
  Flush-Json
  exit 0
}

# --- register diff-only sections (startup only) ---
$sectionKeys    = @()
$sectionBanners = @()
$sectionBodies  = @()
function Register-Section([string]$key, [string]$banner, [string]$body) {
  $script:sectionKeys    += $key
  $script:sectionBanners += $banner
  $script:sectionBodies  += $body
}

# decision structure index head
$decisionHead = ''
if (Test-Path -LiteralPath $decisionStruct) {
  $decisionHead = (Get-Content -Encoding UTF8 -LiteralPath $decisionStruct -TotalCount 20 -ErrorAction SilentlyContinue) -join "`n"
}
Register-Section 'decision_structure_head' 'Decision structure index (docs/records/Decision-Structure.md head)' $decisionHead

# rules tree (fetch address table)
$rulesTree = ''
if (Test-Path -LiteralPath $rulesRoot) {
  # Ordinal, to match the bash ports' `LC_ALL=C sort`; `Sort-Object` is
  # culture-aware and would reorder this list under some locales.
  $rel = [string[]]@(
    Get-ChildItem -LiteralPath $rulesRoot -Recurse -Filter '*.md' -File -ErrorAction SilentlyContinue |
      Where-Object { $_.FullName -cne (Join-Path $rulesRoot 'model/character_Instance.md') } |
      ForEach-Object { '.codex/rules/' + ($_.FullName.Substring($rulesRoot.Length).TrimStart('\','/') -replace '\\','/') })
  if ($rel.Count -gt 0) { [Array]::Sort($rel, [System.StringComparer]::Ordinal) }
  $rulesTree = ($rel -join "`n")
}
Register-Section 'rules_tree' 'Rules tree (fetch address table for rules/ cache)' $rulesTree

# recent releases (includes prereleases)
$recentReleases = ''
$rr = gh release list -R $liplusRepo --limit 3 2>$null
if ($rr) { $recentReleases = (($rr -split "`n") | Select-Object -First 3) -join "`n" }
Register-Section 'recent_releases' 'Recent releases (includes prereleases)' $recentReleases

# open issues at status In progress (max 5)
$openIssues = ''
$oi = gh api "search/issues?q=repo:$liplusRepo+is:issue+is:open+status:%22In+progress%22&per_page=5" --jq '.items[] | "#\(.number) \(.title) [\(.labels | map(.name) | join(","))]"' 2>$null
if ($oi) { $openIssues = ($oi -split "`n" | Where-Object { $_ }) -join "`n" }
Register-Section 'open_in_progress_issues' 'Open issues at status In progress (max 5)' $openIssues

# open issues blocked by an open issue (dependency ordering surface)
# Contract = rules/evolution/cold-start-synthesis.md Dependency Ordering Surface
# (which issues surface); the query, scan cap and silent-skip conditions =
# docs/requirements/adapter.md R-6.
# GraphQL through `gh api`, so no gh CLI dependency flag is needed.
# The query carries no double quote, so it survives native argument passing on
# every PowerShell edition. JSON is parsed natively; the filter matches the bash
# ports: only OPEN blockers count, another repository's blocker keeps owner/repo.
$blockedByOpen = ''
$blockedQuery = 'query($owner:String!,$name:String!){repository(owner:$owner,name:$name){issues(states:OPEN,first:100,orderBy:{field:CREATED_AT,direction:ASC}){pageInfo{hasNextPage} nodes{number title blockedBy(first:50,orderBy:{field:CREATED_AT,direction:ASC}){nodes{number state repository{nameWithOwner}}}}}}}'
$blockedRaw = gh api graphql -f "owner=$liplusRepoOwner" -f "name=$liplusRepoName" -f "query=$blockedQuery" 2>$null
if ($blockedRaw) {
  try {
    $blockedIssues = (($blockedRaw -join "`n") | ConvertFrom-Json).data.repository.issues
    $blockedLines = @()
    foreach ($n in @($blockedIssues.nodes)) {
      if ($null -eq $n) { continue }
      $open = @()
      foreach ($b in @($n.blockedBy.nodes)) {
        if ($null -eq $b -or $b.state -cne 'OPEN') { continue }
        $repo = $b.repository.nameWithOwner
        $prefix = if ($repo -and $repo -ne $liplusRepo) { $repo } else { '' }
        $open += "$prefix#$($b.number)"
      }
      if ($open.Count -gt 0) { $blockedLines += "#$($n.number) $($n.title) <- blocked by $($open -join ', ')" }
    }
    if ($blockedIssues.pageInfo.hasNextPage -eq $true) { $blockedLines += '(first 100 open issues scanned; more exist)' }
    $blockedByOpen = $blockedLines -join "`n"
  } catch { $blockedByOpen = '' }
}
Register-Section 'open_blocked_by_open_issues' 'Open issues blocked by an open issue' $blockedByOpen

# self-evaluation log head ($selfEvalFound is resolved ahead of the non-startup exit)
$selfEvalHead = ''
if ($selfEvalFound) {
  $selfEvalHead = (Get-Content -Encoding UTF8 -LiteralPath $selfEvalFound -TotalCount 15 -ErrorAction SilentlyContinue) -join "`n"
}
Register-Section 'self_eval_head' 'Self-evaluation log head (most recent)' $selfEvalHead

# promotion candidates (memory -> Li+ source)
# Evolution Loop observe stage: surface pattern-detection candidates at cold-start
# so that AI sees promotion candidates without waiting for passive noticing.
# rules/evolution/evolution.md "Pattern Detection Surfacing At Cold-start" fixes
# the three detection targets (self-evaluation log repetition / recent memory
# additions / keyword overlap with Li+ source) and delegates the thresholds and
# the concrete logic to the adapter, which is this block.
#
# #1632 F3 / #1636: every detector below used to read a format nothing writes, so
# the section was empty on every session and an empty surface could not be told
# apart from "nothing crossed the noise floor". Detector 1 matched a
# `root_cause:` / `tags:` line syntax that no spec defines and the log has never
# used; detectors 2 and 3 scanned the flat feedback.md / project.md pair that the
# one-memory-per-file host layout replaced. The formats read below are the ones
# the live artifacts actually carry, and they are the same formats the sibling
# ports read — the detection behavior is deliberately identical across
# adapter/claude/hooks/on-session-start.sh, on-session-start.sh and this file.
#
# Case sensitivity: the bash ports match with awk / sed / `case`, which are
# case-sensitive, so every comparison here that stands in for one of those uses
# the case-sensitive operator (`-cmatch` / `-ccontains` / `-cnotcontains`) or an
# ordinal comparer. Case folding goes through ConvertTo-AsciiLower, the same
# A-Z-only mapping the bash ports' awk `ascii_lower` applies (#1654), and the
# splits that follow a fold are `-csplit`: `-split` matches its pattern
# case-insensitively under the current culture.
$thresholdN = 2
# $surfaceCap bounds the two list-shaped detectors. This is an orientation
# surface read at session opening, and a list past roughly this length stops
# being scannable; the full count is still printed, so a truncated list never
# hides that more exists.
$surfaceCap = 10

# Memory entry files inside a resolved $memoryDir, under the same one-memory-
# per-file layout. Excluded are the index, the two transient operational files
# that have their own dedicated reader, and the tally: MEMORY.md is read by the
# consolidate due surface, self-evaluation_log.md by the self-eval head, and the observation
# surface reads self-evolution-observation.md. promotion_tally.md stays in
# this list on other grounds since #2018: the tally resolves outside memory, so a
# tally left at the pre-#2018 path has no reader here, and scanning it as an entry
# would feed its cluster descriptors into the promotion detectors below — the
# detector reading its own output. Flat feedback.md /
# project.md are NOT excluded, so a workspace that has not migrated is still
# scanned. Ordinal sort, because the detector output is sha256-fingerprinted for
# diff-only emission and must not depend on directory order — and to match the
# bash ports, which pin `LC_ALL=C sort` (#1651) so that their order is bytewise
# by enforcement rather than by whatever locale the session happens to carry.
# Byte order over UTF-8 and ordinal order over UTF-16 agree on the BMP, which is
# the range these names live in.
function Get-MemoryEntryFiles {
  param([string]$Dir)
  $skip = @('MEMORY.md', 'promotion_tally.md', 'self-evaluation_log.md', 'self-evolution-observation.md')
  $names = [string[]]@(
    Get-ChildItem -LiteralPath $Dir -Filter '*.md' -File -ErrorAction SilentlyContinue |
      Where-Object { $skip -cnotcontains $_.Name } |
      ForEach-Object { $_.Name })
  if ($names.Count -eq 0) { return @() }
  [Array]::Sort($names, [System.StringComparer]::Ordinal)
  return @($names | ForEach-Object { Join-Path $Dir $_ })
}

# Title of one memory entry = its frontmatter `name:` (written by the host
# auto-memory) when present, else the filename stem. Under the flat-file layout
# the equivalent unit was a `## ` section header; with one memory per file the
# file itself is the entry, so the title moves to the frontmatter.
function Get-MemoryEntryTitle {
  param([string]$Path)
  $title = ''
  foreach ($line in @(Get-Content -Encoding UTF8 -LiteralPath $Path -TotalCount 10 -ErrorAction SilentlyContinue)) {
    if ($line -cmatch '^name:[ \t]*(.*)$') { $title = $matches[1]; break }
  }
  $title = ($title -replace "`r", '') -replace '\s+$', ''
  if (-not $title) { return [System.IO.Path]::GetFileNameWithoutExtension($Path) }
  return $title
}

# The 10 axes of `skills/evolution-self-eval/SKILL.md`, verbatim and lowercased.
# Canonical vocabulary for the axis-name normal form: a shorthand that is a
# word-boundary prefix of exactly one of these expands to it, which is why no
# alias table exists beside the list.
$axisCanon = @(
  'assumption surfacing', 'contradiction catch', 'deepening axis fit',
  'silence respect', 'loop entry', 'character drift', 'review partition',
  'gist vs literal', 'expansion limit', 'request depth')

# Inline pair-list terminators, in the order the skill lists them.
$axisTerminators = @('。', 'Root cause:', 'Domain:')

# Bracket tokens the scans below track. ASCII and full-width are one class: an
# opener of either kind is closed by a closer of either kind. Tracking a further
# pair is one more entry in these tables, not another character test wired into
# the walk — comparing characters inline is what left the full-width pair
# untracked while the ASCII pair worked.
$axisBracketOpen = @('(', '（')
$axisBracketClose = @(')', '）')

# First index of a bracket opener in $Text, or -1. Matching is not required
# here: the normal form drops the qualifier and everything after it.
function Get-OpenIndex {
  param([string]$Text)
  $best = -1
  foreach ($t in $axisBracketOpen) {
    $p = $Text.IndexOf($t, [System.StringComparison]::Ordinal)
    if ($p -ge 0 -and ($best -lt 0 -or $p -lt $best)) { $best = $p }
  }
  return $best
}

# Bracket occurrences in $Text, positions ascending, with the ones that have no
# partner dropped. Both ends must be present before the span between them counts
# as bracketed: a stray `)` was always ignored, while a stray `(` used to hold
# the rest of the line inside brackets, so every pair written after it went
# uncounted.
function Get-BracketMap {
  param([string]$Text)
  $occ = New-Object System.Collections.Generic.List[psobject]
  $cursor = 0
  while ($cursor -lt $Text.Length) {
    $best = -1
    $bestLen = 0
    $bestOpen = $false
    foreach ($t in $axisBracketOpen) {
      $p = $Text.IndexOf($t, $cursor, [System.StringComparison]::Ordinal)
      if ($p -ge 0 -and ($best -lt 0 -or $p -lt $best)) { $best = $p; $bestLen = $t.Length; $bestOpen = $true }
    }
    foreach ($t in $axisBracketClose) {
      $p = $Text.IndexOf($t, $cursor, [System.StringComparison]::Ordinal)
      if ($p -ge 0 -and ($best -lt 0 -or $p -lt $best)) { $best = $p; $bestLen = $t.Length; $bestOpen = $false }
    }
    if ($best -lt 0) { break }
    $occ.Add([pscustomobject]@{ Pos = $best; IsOpen = $bestOpen; Live = $false })
    $cursor = $best + $bestLen
  }
  $stack = New-Object System.Collections.Generic.Stack[int]
  for ($i = 0; $i -lt $occ.Count; $i++) {
    if ($occ[$i].IsOpen) {
      $stack.Push($i)
    } elseif ($stack.Count -gt 0) {
      $occ[$stack.Pop()].Live = $true
      $occ[$i].Live = $true
    }
  }
  return ,$occ
}

# First index of $Needle in $Hay that sits outside brackets, or -1.
# Ordinal throughout: the `IndexOf(string)` overload without a comparison
# argument is culture-aware and would not agree with the awk ports.
function Get-OuterIndex {
  param([string]$Hay, [string]$Needle)
  $occ = Get-BracketMap $Hay
  $base = 0
  while ($true) {
    if ($base -gt $Hay.Length) { return -1 }
    $pos = $Hay.IndexOf($Needle, $base, [System.StringComparison]::Ordinal)
    if ($pos -lt 0) { return -1 }
    $depth = 0
    foreach ($t in $occ) {
      if ($t.Pos -ge $pos) { break }
      if (-not $t.Live) { continue }
      if ($t.IsOpen) { $depth++ } else { $depth-- }
    }
    if ($depth -eq 0) { return $pos }
    $base = $pos + 1
  }
}

# Inline pair list of one `**Axis tags**:` line, per the skill's "Inline list
# end": the list stops at the first outside-brackets terminator, then splits
# on outside-brackets ' / '. Without the stop the last segment ran to end of
# line and swallowed the free-form trailer, which both fed that prose to the
# miss scan and split a parenthetical ' / ' inside it into a phantom axis.
function Split-AxisPairs {
  param([string]$Rest)
  $best = -1
  foreach ($mark in $axisTerminators) {
    $p = Get-OuterIndex $Rest $mark
    if ($p -ge 0 -and ($best -lt 0 -or $p -lt $best)) { $best = $p }
  }
  if ($best -ge 0) { $Rest = $Rest.Substring(0, $best) }
  $pairs = New-Object System.Collections.Generic.List[string]
  while ($true) {
    $p = Get-OuterIndex $Rest ' / '
    if ($p -lt 0) { break }
    $pairs.Add($Rest.Substring(0, $p))
    $Rest = $Rest.Substring($p + 3)
  }
  $pairs.Add($Rest)
  return $pairs
}

# ASCII-only lowercase (#1654), the counterpart of the bash ports' awk
# `ascii_lower`: A-Z map to a-z and every other character passes through
# unchanged. `ToLowerInvariant` over the whole string also folds non-ASCII
# letters (`Ä` -> `ä`, the Kelvin sign -> `k`), which awk under a C locale does
# not, so it is applied only to runs that are already A-Z, where invariant
# casing is exactly A-Z -> a-z. The regex runs without IgnoreCase, so its
# range is ordinal code points and not the current culture.
function ConvertTo-AsciiLower {
  param([string]$Text)
  return [regex]::Replace($Text, '[A-Z]+',
    [System.Text.RegularExpressions.MatchEvaluator] { param($m) $m.Value.ToLowerInvariant() })
}

# Axis name normal form, step for step as the skill lists it.
function Get-AxisNormalForm {
  param([string]$Axis)
  $name = $Axis -replace '\*', ''
  $p = Get-OpenIndex $name
  if ($p -ge 0) { $name = $name.Substring(0, $p) }
  $name = ConvertTo-AsciiLower ((($name -replace '[-_]', ' ') -replace '\s+', ' ').Trim())
  if (-not $name) { return '' }
  $hits = 0
  $expanded = ''
  foreach ($c in $axisCanon) {
    if ($c -ceq $name) { return $name }
    if ($c.Length -gt $name.Length -and ($c.Substring(0, $name.Length + 1) -ceq ($name + ' '))) {
      $hits++
      $expanded = $c
    }
  }
  # Ambiguous shorthand stays as written; guessing would merge two axes.
  if ($hits -eq 1) { return $expanded }
  return $name
}

# One (axis, verdict) pair out of a self-evaluation entry's axis-tag list.
# Counted only when the verdict carries the word `miss`.
function Add-AxisMiss {
  param([hashtable]$Tally, [string]$Pair)
  $sep = $Pair.IndexOf([char]':')
  if ($sep -lt 0) { return }
  $axis = Get-AxisNormalForm $Pair.Substring(0, $sep)
  $verdict = $Pair.Substring($sep + 1)
  if (-not $axis) { return }
  if ((ConvertTo-AsciiLower $verdict).IndexOf('miss', [System.StringComparison]::Ordinal) -lt 0) { return }
  if ($Tally.ContainsKey($axis)) { $Tally[$axis]++ } else { $Tally[$axis] = 1 }
}

$promotionBody = ''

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
if ($selfEvalFound -and (Test-Path -LiteralPath $selfEvalFound)) {
  # Ordinal comparer to match the awk arrays of the bash ports, which key
  # case-sensitively while a `@{}` literal does not. Get-AxisNormalForm folds
  # only A-Z (#1654), so a non-ASCII capital reaches this table as written:
  # `Ärger` and `ärger` are two keys in awk and must stay two here. The
  # comparer does not stand in for the fold itself — ports that folded
  # differently would produce different keys, not case variants of one.
  $axisCount = New-Object System.Collections.Hashtable ([System.StringComparer]::Ordinal)
  $inAxisBlock = $false
  foreach ($l in @(Get-Content -Encoding UTF8 -LiteralPath $selfEvalFound -ErrorAction SilentlyContinue)) {
    if ($l -cmatch '^\s*\*\*Axis tags') {
      # Everything past the closing "**:" of the label is the inline pair list;
      # an empty remainder means the bullet layout follows.
      $labelEnd = $l.IndexOf('**:', [System.StringComparison]::Ordinal)
      $rest = if ($labelEnd -ge 0) { $l.Substring($labelEnd + 3) } else { '' }
      if ($rest -match '\S') {
        foreach ($part in (Split-AxisPairs $rest)) { Add-AxisMiss $axisCount $part }
        $inAxisBlock = $false
      } else {
        $inAxisBlock = $true
      }
      continue
    }
    if ($inAxisBlock -and ($l -match '^\s*-\s')) {
      # One bullet is one pair: the line break already ends the verdict, so the
      # inline terminator does not apply here.
      Add-AxisMiss $axisCount ($l -replace '^\s*-\s*', '')
      continue
    }
    if ($inAxisBlock) { $inAxisBlock = $false }
  }
  $axisLines = [string[]]@(
    $axisCount.Keys |
      Where-Object { $axisCount[$_] -ge $thresholdN } |
      ForEach-Object { '  - axis "{0}" tagged miss x{1}' -f $_, $axisCount[$_] })
  if ($axisLines.Count -gt 0) {
    [Array]::Sort($axisLines, [System.StringComparer]::Ordinal)
    $promotionBody += "repeated self-evaluation axis misses:`n" + ($axisLines -join "`n") + "`n"
  }
}

# Detector 2: memory entries written or rewritten within the last 7 days.
# One memory is one file, so the entry is the unit of recency and file mtime is
# the signal; the flat-file era counted '## ' sections inside two files instead.
# Flagged when the count reaches $thresholdN.
#
# Note: this 7d window is the memory-scan recency window (Cold-start observe
# stage surface), independent from the 3d cluster window in
# rules/evolution/promotion-judgment.md. The two timers serve different axes:
#   - 7d here = "did anything new land in memory recently? show it for AI review"
#   - 3d there = "has the same cluster crossed the noise floor for promotion?"
# Do not unify the two values; they intentionally sit on different axes.
if ($memoryDir -and (Test-Path -LiteralPath $memoryDir)) {
  $recentEntries = ''
  $recentCount = 0
  $recentCutoff = (Get-Date).AddDays(-7)
  foreach ($mf in (Get-MemoryEntryFiles $memoryDir)) {
    $mtime = (Get-Item -LiteralPath $mf -ErrorAction SilentlyContinue).LastWriteTime
    if ($mtime -and $mtime -ge $recentCutoff) {
      $recentCount++
      if ($recentCount -le $surfaceCap) {
        $recentEntries += "  - $(Split-Path -Leaf $mf) [$(Get-MemoryEntryTitle $mf)]`n"
      }
    }
  }
  if ($recentCount -ge $thresholdN) {
    # A consolidate pass rewrites every entry at once, so the cap is a normal
    # occurrence rather than an edge case.
    if ($recentCount -gt $surfaceCap) {
      $recentEntries += "  - ... and $($recentCount - $surfaceCap) more`n"
    }
    $promotionBody += "recent memory additions (<= 7d, $recentCount entries):`n$recentEntries"
  }
}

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
# A pair is reported only once at least $thresholdN distinct title tokens land in
# the same source file. One shared common word ("identity", "answer") is
# coincidence at this corpus size and produced hundreds of lines when measured
# against the live memory set; two independent words of one title meeting in one
# file is topical adjacency, which is what this detector is looking for.
#
# The source is named by its path relative to the clone, not by basename: every
# skill file is called SKILL.md, so a basename label identifies nothing.
#
# Matching is on whole words, not substrings: each source file is split on
# non-alphanumeric runs exactly as the titles are, so `user` no longer hits
# inside `users` and the two bash ports and this one agree on what a hit is.
# The rank prefix (inverted token count, zero padded) makes a plain ordinal sort
# order strongest adjacency first, and the cap is applied after the sort —
# capping an unordered set would pick a different subset per run and churn the
# sha256 the diff-only emission compares against.
if ($memoryDir -and (Test-Path -LiteralPath $memoryDir)) {
  # Parallel arrays, deliberately not de-duplicated: a token repeated inside one
  # title counts twice, matching the bash ports.
  $tokenLabels = @()
  $tokenNames = @()
  foreach ($mf in (Get-MemoryEntryFiles $memoryDir)) {
    $entryTitle = Get-MemoryEntryTitle $mf
    $entryLabel = "$(Split-Path -Leaf $mf) [$entryTitle]"
    foreach ($tok in ((ConvertTo-AsciiLower $entryTitle) -csplit '[^a-z0-9]+')) {
      if ($tok.Length -lt 4) { continue }
      if (@('feedback', 'project', 'reference', 'user') -ccontains $tok) { continue }
      $tokenLabels += $entryLabel
      $tokenNames += $tok
    }
  }
  $srcFiles = @()
  if (Test-Path -LiteralPath $rulesRoot) {
    $srcFiles += @(Get-ChildItem -LiteralPath $rulesRoot -Recurse -Filter '*.md' -File -ErrorAction SilentlyContinue |
      Where-Object { $_.FullName -cne (Join-Path $rulesRoot 'model/character_Instance.md') })
  }
  $skillsRoot = Join-Path $sourceRoot 'skills'
  if (Test-Path -LiteralPath $skillsRoot) {
    $srcFiles += @(Get-ChildItem -LiteralPath $skillsRoot -Recurse -Depth 1 -Filter 'SKILL.md' -File -ErrorAction SilentlyContinue)
  }
  if ($tokenNames.Count -gt 0 -and $srcFiles.Count -gt 0) {
    $wanted = @{}
    foreach ($tok in $tokenNames) { $wanted[$tok] = $true }
    $srcHits = @{}
    $rootPrefix = ($sourceRoot -replace '\\', '/').TrimEnd('/') + '/'
    foreach ($sf in $srcFiles) {
      $rel = $sf.FullName -replace '\\', '/'
      if ($sf.FullName.StartsWith($rulesRoot + [System.IO.Path]::DirectorySeparatorChar)) {
        $rel = '.codex/rules/' + ($sf.FullName.Substring($rulesRoot.Length).TrimStart('\','/') -replace '\\','/')
      } elseif ($rel.StartsWith($rootPrefix)) { $rel = $rel.Substring($rootPrefix.Length) }
      $content = Get-Content -Encoding UTF8 -LiteralPath $sf.FullName -Raw -ErrorAction SilentlyContinue
      if (-not $content) { continue }
      $seen = @{}
      foreach ($word in ((ConvertTo-AsciiLower $content) -csplit '[^a-z0-9]+')) {
        if (-not $wanted.ContainsKey($word)) { continue }
        if ($seen.ContainsKey($word)) { continue }
        $seen[$word] = $true
        if (-not $srcHits.ContainsKey($word)) { $srcHits[$word] = @() }
        $srcHits[$word] += $rel
      }
    }
    # Ordinal comparer, not the `@{}` literal: a PowerShell hashtable literal
    # keys case-insensitively, while the awk arrays the bash ports use are
    # case-sensitive. This key carries the entry title and the source path at
    # their original case, so the literal would merge two pairs the bash ports
    # keep apart. ($wanted / $seen / $srcHits key on already-lowercased tokens,
    # so the default comparer is equivalent there.)
    $pairs = New-Object System.Collections.Hashtable ([System.StringComparer]::Ordinal)
    for ($j = 0; $j -lt $tokenNames.Count; $j++) {
      $tok = $tokenNames[$j]
      if (-not $srcHits.ContainsKey($tok)) { continue }
      foreach ($rel in $srcHits[$tok]) {
        $key = $tokenLabels[$j] + [char]28 + $rel
        if ($pairs.ContainsKey($key)) {
          $pairs[$key].Tokens += " $tok"
          $pairs[$key].Depth++
        } else {
          $pairs[$key] = [pscustomobject]@{
            Label  = $tokenLabels[$j]
            Rel    = $rel
            Tokens = " $tok"
            Depth  = 1
          }
        }
      }
    }
    $overlapRanked = [string[]]@(
      $pairs.Values |
        Where-Object { $_.Depth -ge $thresholdN } |
        ForEach-Object { ('{0:d3}' -f (999 - $_.Depth)) + "`t" + "  - $($_.Label) ~ $($_.Rel) (tokens:$($_.Tokens))" })
    if ($overlapRanked.Count -gt 0) {
      [Array]::Sort($overlapRanked, [System.StringComparer]::Ordinal)
      $overlapCount = $overlapRanked.Count
      $overlapText = (@($overlapRanked |
        Select-Object -First $surfaceCap |
        ForEach-Object { $_.Substring($_.IndexOf("`t") + 1) }) -join "`n")
      if ($overlapCount -gt $surfaceCap) {
        $overlapText += "`n  - ... and $($overlapCount - $surfaceCap) more"
      }
      $promotionBody += "possible keyword overlap with Li+ source ($overlapCount pairs):`n$overlapText`n"
    }
  }
}
Register-Section 'promotion_candidates' 'Promotion candidates (memory → Li+ source)' $promotionBody

# ===================================================================
# Diff-only emission (startup matcher)
# ===================================================================
$failSafeFull = $false
$failSafeReason = ''

# Read prior state, scoped to this run's own $agentKey partition
# (state.agents.<agentKey>) — a sibling partition under a different key is
# invisible here by design (#1811). $priorEmitAt is left empty when the
# state holds no well-formed stamp, which only drops the read-back line
# below and never forces a full emit.
$priorFp = @{}
$priorEmitAt = ''
if (Test-Path -LiteralPath $stateFile) {
  try {
    $priorRaw = Get-Content -Encoding UTF8 -LiteralPath $stateFile -Raw
    $prior = $priorRaw | ConvertFrom-Json
    if (-not ($prior -and $prior.agents)) {
      # Legacy pre-#1811 single-partition shape ({sections,last_emit_at} at
      # the root, no "agents" map at all) — nothing to migrate byte for
      # byte; the write below re-establishes the new shape instead.
      $failSafeFull = $true; $failSafeReason = 'legacy single-partition state schema, migrating to per-agent partition (#1811)'
    } else {
      $entry = $prior.agents.PSObject.Properties[$agentKey]
      if (-not $entry) {
        # This agent key has never been recorded (first use of this key —
        # including "default" itself, the very first time any session reads
        # a state file already written under the new #1811 shape).
        $failSafeFull = $true; $failSafeReason = "no recorded state for agent key '$agentKey' (first use of this key)"
      } else {
        $entryVal = $entry.Value
        if ($entryVal.sections) {
          foreach ($prop in $entryVal.sections.PSObject.Properties) { $priorFp[$prop.Name] = $prop.Value }
        }
        # Taken from the raw text, not from the parsed object: ConvertFrom-Json
        # coerces an ISO-8601 stamp into [datetime], and coerces several
        # malformed shapes along with it. Reading the text keeps the accepted
        # shape byte-identical to the regex the bash ports apply. Scoped to
        # this entry's own last_emit_at occurrence, not the first in the file,
        # so a sibling partition's stamp is never picked up by mistake.
        $entryRaw = $entryVal | ConvertTo-Json -Depth 5 -Compress
        if ($entryRaw -cmatch '"last_emit_at"\s*:\s*"([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z)"') {
          $priorEmitAt = $matches[1]
        }
      }
    }
  } catch {
    $failSafeFull = $true; $failSafeReason = 'state file malformed JSON'
  }
} else {
  $failSafeFull = $true; $failSafeReason = 'state file absent (first run or post-cleanup)'
}

$emittedAny = $false
$newSections = @{}
for ($i = 0; $i -lt $sectionKeys.Count; $i++) {
  $key = $sectionKeys[$i]; $banner = $sectionBanners[$i]; $body = $sectionBodies[$i]
  if (-not $body) { continue }
  $curFp = Sha256Of $body
  $newSections[$key] = $curFp
  $pf = if ($priorFp.ContainsKey($key)) { $priorFp[$key] } else { '' }
  if ($failSafeFull -or ($curFp -ne $pf)) {
    Emit-Section $banner $body
    $emittedAny = $true
  }
}

# The five surfaces outside the diff-only set count as material: pairing a
# just-emitted overdue entry, an expired tally cluster, a due consolidate, a
# clone that cannot fetch branches or a due memo with "No new orientation material" would be
# self-contradictory output.
$markerEmitted = $false
if (-not $emittedAny -and -not $observationEmitted -and -not $tallyEmitted -and -not $consolidateEmitted -and -not $cloneRefspecEmitted -and -not $memoEmitted -and -not $failSafeFull) {
  Emit-Section 'Orientation diff' 'No new orientation material since last session. Prior in-context state remains authoritative.'
  $markerEmitted = $true
}

# Prior-baseline read-back. Emitted in the diff-only state only: under full emit
# nothing was suppressed, so the prior time is not judgment material, and under
# the no-new-material marker the session boundary is already stated in one line.
#
# Signal, not detector. The state file carries no identifier, so "another session
# in this shared workspace consumed the baseline" and "this session was reopened"
# read identically here.
if (-not $failSafeFull -and -not $markerEmitted -and $priorEmitAt) {
  Emit-Section 'Prior baseline' ("Diff baseline last consumed at $priorEmitAt (UTC).`n" +
    'No identifier is recorded, so this does not say who consumed it.')
}

# Persist new state (best-effort). Read-merge-write: this run only owns its
# own $agentKey partition. A sibling partition (another agent key already
# recorded in "agents") must survive this write untouched, or the fix above
# (each key keeps its own baseline) would be undone at the very last step. A
# legacy pre-#1811 root-level {sections,last_emit_at} shape, or any other
# unrecognized shape, is intentionally NOT carried forward into "agents" —
# the fail-safe full emit above already treated it as consumed this run.
try {
  if (-not (Test-Path -LiteralPath $stateDir)) { New-Item -ItemType Directory -Path $stateDir -Force | Out-Null }
  $ts = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  $agents = @{}
  if (Test-Path -LiteralPath $stateFile) {
    try {
      $existingRaw = Get-Content -Encoding UTF8 -LiteralPath $stateFile -Raw
      $existing = $existingRaw | ConvertFrom-Json
      if ($existing -and $existing.agents) {
        foreach ($prop in $existing.agents.PSObject.Properties) { $agents[$prop.Name] = $prop.Value }
      }
    } catch { }
  }
  $agents[$agentKey] = @{ sections = $newSections; last_emit_at = $ts }
  $stateObj = @{ agents = $agents }
  $stateObj | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $stateFile -Encoding UTF8
} catch { }

# --- instruction to the AI ---
if ($failSafeFull) {
  Emit '━━━ Cold-start Synthesis: instruction ━━━'
  Emit "Fail-safe full emit (reason: $failSafeReason). All available material is shown"
  Emit 'above. Using it, perform Cold-start Synthesis through Character_Instance:'
  Emit '1. Summarize the current Li+ state (active tag, recent structural shifts, unresolved threads).'
  Emit '2. Report synthesis to the human as the opening orientation.'
  Emit 'The hook only gathers material. Judgment and expression belong to the AI.'
  Emit '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━'
} else {
  Emit '━━━ Cold-start Synthesis: instruction ━━━'
  Emit 'Diff-only emission: only sections changed since the prior session are shown'
  Emit 'above (rules + cold-start rule anchor are always re-anchored). Using the diff'
  Emit 'plus your loaded layers, perform Cold-start Synthesis through Character_Instance:'
  Emit '1. Summarize the current Li+ state delta (what changed; unresolved threads).'
  Emit '2. Report synthesis to the human as the opening orientation — apply the'
  Emit '   non-redundancy gate in rules/evolution/cold-start-synthesis.md (silent'
  Emit '   skip when no unique insight remains after synthesis).'
  Emit 'The hook only gathers material. Judgment and expression belong to the AI.'
  Emit '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━'
}

if ($gitTreeTmp) { Remove-TaggedTree $gitTreeTmp }
Flush-Json
exit 0
