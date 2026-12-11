# Source: adapter/codex/hooks/on-user-prompt.ps1 ({LI_PLUS_TAG})
# Codex UserPromptSubmit hook (Windows native / PowerShell).
# Port of adapter/claude/hooks/on-user-prompt.sh.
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
# accepts plain text on UserPromptSubmit stdout; Codex does not. So this port
# wraps the gate text into the JSON envelope.
#
# Webhook delivery: the Claude version emits a reminder so the AI calls the
# github-webhook-mcp tool. The poll/channel/mcp_hook switch is read from
# Li+config.md LI_PLUS_WEBHOOK_DELIVERY (default = poll) and gates the call half
# of the webhook block only; the handling half is emitted in every mode.
$ErrorActionPreference = 'SilentlyContinue'

# Read stdin payload (Codex passes JSON: session_id, cwd, hook_event_name, ...).
$raw = [Console]::In.ReadToEnd()
$payload = $null
if ($raw) { try { $payload = $raw | ConvertFrom-Json } catch { $payload = $null } }

# Resolve project root: prefer payload cwd, fall back to CODEX_PROJECT_DIR / PWD.
$projectRoot = $null
if ($payload -and $payload.cwd) { $projectRoot = $payload.cwd }
if (-not $projectRoot -and $env:CODEX_PROJECT_DIR) { $projectRoot = $env:CODEX_PROJECT_DIR }
if (-not $projectRoot) { $projectRoot = (Get-Location).Path }

# --- Webhook delivery mode (poll / channel / mcp_hook) ---
$webhookDelivery = ''
$configFile = Join-Path $projectRoot 'Li+config.md'
if (Test-Path -LiteralPath $configFile) {
  # -CaseSensitive: parity with the two .sh ports, whose `awk` key match is
  # case-sensitive. Without it this port alone picked up a
  # `li_plus_webhook_delivery=` spelling the others leave unset (#1804).
  $line = Select-String -LiteralPath $configFile -CaseSensitive -Pattern '^LI_PLUS_WEBHOOK_DELIVERY=' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($line) { $webhookDelivery = ($line.Line -replace '^LI_PLUS_WEBHOOK_DELIVERY=', '').Trim() }
}

$sb = [System.Text.StringBuilder]::new()

# --- Li+ update status re-emit (#1987) ---
# Mirrors the claude port, reading .codex/state/update-status.txt (written by
# on-session-start.ps1 / .sh) and the sentinel tag in AGENTS.md. Same condition,
# same lines. -cmatch / -ceq / -cne: parity with the .sh ports' byte comparison.
$updateStateFile = Join-Path $projectRoot '.codex/state/update-status.txt'
if (Test-Path -LiteralPath $updateStateFile) {
  $stateLine = Get-Content -LiteralPath $updateStateFile -TotalCount 1 -ErrorAction SilentlyContinue
  if ($stateLine -and ([string]$stateLine).TrimEnd("`r") -cmatch '^status=needed target=([^ ]*) adapter=([^ ]*)$') {
    $recordedTarget = $matches[1]
    $recordedAdapter = $matches[2]
    $currentAdapter = ''
    $agentsFile = Join-Path $projectRoot 'AGENTS.md'
    if (Test-Path -LiteralPath $agentsFile) {
      $al = Select-String -LiteralPath $agentsFile -CaseSensitive -Pattern '^# --- Li\+ BEGIN \(([^)]*)\) ---' -ErrorAction SilentlyContinue | Select-Object -First 1
      if ($al) { $currentAdapter = $al.Matches[0].Groups[1].Value }
    }
    if ($recordedTarget -and ($currentAdapter -cne $recordedTarget) -and ($currentAdapter -ceq $recordedAdapter)) {
      $shownAdapter = if ($currentAdapter) { $currentAdapter } else { 'unknown' }
      [void]$sb.AppendLine('')
      [void]$sb.AppendLine('━━━ Li+ update status ━━━')
      [void]$sb.AppendLine("LI_PLUS_UPDATE_STATUS=needed reason=sentinel-tag(adapter=$shownAdapter,target=$recordedTarget)")
      [void]$sb.AppendLine('AI must read Li+config.md and execute Li+update.md walkthrough this session.')
      [void]$sb.AppendLine('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━')
    }
  }
}

# --- Date-driven surfaces, first turn of the day (#2325) ---
# Mirrors the claude port, which holds the rationale: same boundary key and
# default, same judgment over this seat's line in
# .codex/state/date-surfaces-last-run.txt (no line = run here), same
# unrecognized-value line. A time maps to its day through AddMinutes(-boundary),
# the date the awk ports reach by subtracting one day before the boundary;
# ParseExact with the invariant culture rejects what their day_number() rejects.
# The value is read as written, one CR dropped and nothing trimmed, as in the
# bash ports.
# The surfaces are on-session-start.ps1's, run by starting the same PowerShell
# executable on it with the argument `date-surfaces`. Its output is read as
# UTF-8 through Process, not `&`, which would decode it with the console's code
# page on Windows PowerShell 5.1. CODEX_PROJECT_DIR carries the root this hook
# resolved, since that run receives no payload.
$dayBoundary = ''
if (Test-Path -LiteralPath $configFile) {
  $dbLine = Select-String -Encoding UTF8 -LiteralPath $configFile -CaseSensitive -Pattern '^LI_PLUS_DAY_BOUNDARY=' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($dbLine) { $dayBoundary = ($dbLine.Line.Substring(21)) -creplace "`r$", '' }
}
if (-not $dayBoundary) {
  $dayBoundary = '07:00'
} elseif ($dayBoundary -cnotmatch '^([01][0-9]|2[0-3]):[0-5][0-9]\z') {
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('━━━ Li+config: unrecognized value ━━━')
  [void]$sb.AppendLine("LI_PLUS_DAY_BOUNDARY=$dayBoundary is not a 24-hour HH:MM time (00:00-23:59). Falling back to the default (07:00).")
  [void]$sb.AppendLine('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━')
  $dayBoundary = '07:00'
}
$dayStart = [int]$dayBoundary.Substring(0, 2) * 60 + [int]$dayBoundary.Substring(3, 2)
$dayKey = $(if ($env:LI_PLUS_AGENT_KEY) { $env:LI_PLUS_AGENT_KEY } else { 'default' }) -creplace "[`t`r`n]", '_'
$dayRecordFile = Join-Path $projectRoot '.codex/state/date-surfaces-last-run.txt'
$dayDue = $true
if (Test-Path -LiteralPath $dayRecordFile -PathType Leaf) {
  try {
    $dayRecorded = $null
    $dayText = [System.IO.File]::ReadAllText($dayRecordFile, (New-Object System.Text.UTF8Encoding($false)))
    foreach ($dayLine in ($dayText -csplit "`n")) {
      $dayLine = $dayLine -creplace "`r$", ''
      if ($dayLine.Length -eq 0) { continue }
      $dayFields = $dayLine -csplit "`t"
      if ($dayFields[0] -ceq $dayKey) { $dayRecorded = $(if ($dayFields.Count -gt 1) { $dayFields[1] } else { '' }) }
    }
    if ($null -eq $dayRecorded) {
      $dayDue = $true
    } else {
      $dayCulture = [System.Globalization.CultureInfo]::InvariantCulture
      $dayNow = Get-Date
      $dayToday = $dayNow.AddMinutes(-$dayStart).Date
      $dayParsed = [datetime]::MinValue
      if ($dayRecorded -cnotmatch '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}\z' -or
          -not [datetime]::TryParseExact($dayRecorded, "yyyy-MM-dd'T'HH:mm", $dayCulture, [System.Globalization.DateTimeStyles]::None, [ref]$dayParsed)) {
        $dayDue = $true
      } elseif ($dayParsed.Ticks -lt [long]$dayStart * [TimeSpan]::TicksPerMinute) {
        # Before the boundary on 0001-01-01: its day precedes every date a
        # DateTime holds, so it is earlier than today.
        $dayDue = $true
      } else {
        $dayDue = ($dayParsed.AddMinutes(-$dayStart).Date -lt $dayToday)
      }
    }
  } catch { $dayDue = $false }
}
if ($dayDue) {
  $sessionStartHook = Join-Path $PSScriptRoot 'on-session-start.ps1'
  if (Test-Path -LiteralPath $sessionStartHook -PathType Leaf) {
    try {
      $env:CODEX_PROJECT_DIR = $projectRoot
      $psi = New-Object System.Diagnostics.ProcessStartInfo
      $psi.FileName = (Get-Process -Id $PID).Path
      $psi.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $sessionStartHook + '" date-surfaces'
      $psi.UseShellExecute = $false
      $psi.RedirectStandardInput = $true
      $psi.RedirectStandardOutput = $true
      $psi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
      $proc = [System.Diagnostics.Process]::Start($psi)
      $proc.StandardInput.Close()
      $dateSurfacesOut = $proc.StandardOutput.ReadToEnd()
      $proc.WaitForExit()
      $dateSurfacesOut = $dateSurfacesOut.TrimEnd("`r", "`n")
      if ($dateSurfacesOut) {
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine($dateSurfacesOut)
      }
    } catch { }
  }
}

# Unknown-value surfacing (#1804). Rationale is in the claude port this one
# mirrors. -cne throughout: see the comparison note below.
if ($webhookDelivery -and
    $webhookDelivery -cne 'poll' -and
    $webhookDelivery -cne 'channel' -and
    $webhookDelivery -cne 'mcp_hook') {
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('━━━ Li+config: unrecognized value ━━━')
  [void]$sb.AppendLine("LI_PLUS_WEBHOOK_DELIVERY=$webhookDelivery is not one of: poll / channel / mcp_hook. Values are case-sensitive. Falling back to the default (poll).")
  [void]$sb.AppendLine('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━')
}

# The call half is poll-only; the handling half is unconditional. Rationale
# and the #1798 failure it repairs are in the claude port this one mirrors.
[void]$sb.AppendLine('')
[void]$sb.AppendLine('━━━ Webhook: check pending notifications ━━━')
# -cne (not -ne): PowerShell comparison is case-insensitive by default, while
# the `!=` in the two .sh ports is not. Without the c-prefix, `Mcp_Hook`
# suppressed the call half here and emitted it there (#1804).
if ($webhookDelivery -cne 'channel' -and $webhookDelivery -cne 'mcp_hook') {
  [void]$sb.AppendLine('Run mcp__github-webhook-mcp__get_pending_status silently.')
}
[void]$sb.AppendLine('Report only foreground-relevant or notable items.')
[void]$sb.AppendLine('mark_processed every consumed event; own-operation arrivals promptly.')
[void]$sb.AppendLine('Intake detail: rules/notifications/notifications.md Foreground webhook notification intake; mark_processed mandate: rules/notifications/notifications.md Delivery shapes (always-on).')
[void]$sb.AppendLine('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━')

# --- Trigger Check Gate re-arm (every turn) ---
[void]$sb.AppendLine('')
[void]$sb.AppendLine('━━━ Trigger Check Gate ━━━')
[void]$sb.AppendLine('Character (when Character_Instance is configured): character tone on every human-facing reply, no system voice; name prefix unless the surface transport already carries the speaker (rules/model/absolute.md).')
[void]$sb.AppendLine('Full gate (5 axes): rules/model/trigger-check-gate.md (always-on).')
[void]$sb.AppendLine('━━━━━━━━━━━━━━━━━━━━━━━━━━')

$context = $sb.ToString()

# Emit Codex JSON envelope (hookSpecificOutput.additionalContext reaches the model).
$out = @{
  hookSpecificOutput = @{
    hookEventName    = 'UserPromptSubmit'
    additionalContext = $context
  }
}
# Write raw UTF-8 bytes to stdout so non-ASCII (banner / Japanese) survives
# Windows PowerShell 5.1, whose default redirected-output encoding is ANSI.
$json = $out | ConvertTo-Json -Depth 5 -Compress
$stdout = [System.Console]::OpenStandardOutput()
$bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
$stdout.Write($bytes, 0, $bytes.Length); $stdout.Flush()
