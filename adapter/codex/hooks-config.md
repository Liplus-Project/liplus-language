# hooks-config.md — Codex hook bindings (hooks.json / config.toml)

Layer = L6 Adapter Layer (Codex binding)
Semantic source = adapter/codex/AGENTS.md trigger contract + L1 Model Layer / L2
Evolution Layer / L3 Task Layer / L4 Operations Layer foreground intake rules.
This file is the Codex counterpart of `adapter/claude/hooks-settings.md`. It
defines the `{workspace_root}/.codex/hooks.json` content (primary) and an
equivalent `config.toml` `[hooks]` snippet (alternate placement).

Bootstrap target: runtime=codex only.
Hook script bodies live as real files under `adapter/codex/hooks/` and are copied
verbatim into `{workspace_root}/.codex/hooks/` at bootstrap time.

## Placement summary (Codex vs Claude)

| Surface | Claude | Codex |
|---|---|---|
| host instruction file | `.claude/CLAUDE.md` | `AGENTS.md` (root) |
| hook registration | `.claude/settings.json` `hooks` | `.codex/hooks.json` (or `config.toml` `[hooks]`) |
| hook script bodies | `.claude/hooks/*.sh` | `.codex/hooks/*.ps1` (+ `*.sh` fallback) |
| skills | `.claude/skills/<name>/SKILL.md` | `.agents/skills/<name>/SKILL.md` |
| procedures (read at the moments a rule names) | `.liplus/procedures/<name>.md` | `.liplus/procedures/<name>.md` |
| subagents | `.claude/agents/*.md` | none: built-in agent, role in the spawn prompt, `model` / `reasoning_effort` at the spawn call |
| always-on rules | `.claude/rules/**/*.md` (folder auto-load) | injected by SessionStart hook (no folder equivalent) |
| diff-only state | `.claude/state/last-cold-start-emit.json` | `.codex/state/last-cold-start-emit.json` |

## One-time GUI trust requirement (Codex-specific friction)

Unlike Claude hooks, **Codex hooks require a one-time GUI trust before they run**:

1. After bootstrap writes `.codex/hooks.json` + `.codex/hooks/*`, open the Codex
   App and go to **Settings → Hooks → (this project row) → trust**.
   - The CLI `/hooks` command does **not** exist in the Codex App — trust is
     GUI-only.
2. Trust is granted **per hook registration**: the event, the matcher, the handler
   definition written in `hooks.json` (command, timeout and its other fields), and
   the handler's position in the file. When one of these changes, that hook needs
   trust again. The contents of the script the command runs are not part of it: a
   build that only regenerates `*.ps1` / `*.sh` / `codex-output-style.py` needs no
   re-trust, so do not ask for it. A difference in whitespace or key order alone is
   not a registration change. Source, Codex 0.177.4:
   [`hook_hash`](https://github.com/openai/codex/blob/rust-v0.177.4/codex-rs/hooks/src/engine/discovery.rs),
   [`hook_key`](https://github.com/openai/codex/blob/rust-v0.177.4/codex-rs/hooks/src/lib.rs).
3. Before trust is granted, hooks do **not** run (and write no log) — this is the
   trust gate stopping execution, not a discovery failure. Skills are unaffected
   (no trust gate).

`docs/guides/installation.md` surfaces it to the human. Without trust,
the SessionStart rules injection and the per-turn gate re-arm silently do nothing —
trust is a hard precondition for Li+ "always-on" behavior on Codex.

## File ownership boundary

`{workspace_root}/.codex/hooks.json` = **Li+ owned**. Bootstrap renders it from
the literal template below (compare-and-overwrite on content drift, same policy
as the Claude `settings.json`).

`{workspace_root}/.codex/config.toml` = **user owned**, including its character
instructions. Character migration is the approved, backed-up save in
`Li+update.md` 4x.0; it is not template regeneration. If the user prefers TOML
placement of hooks over `hooks.json`, the
`[hooks]` snippet below can be merged into `config.toml` instead; do not maintain
both at once (Codex would register the hooks twice). The `hooks.json` template is
the Li+ default; the TOML snippet is the documented alternate.

## Bootstrap behavior

The style handler installer is `scripts/install_codex_output_style.py --source
<source>/scripts/codex_output_style.py --workspace <project>` (read-only plan;
`--apply` saves). It preserves other groups/events/product handlers, tracks
helper/registration ownership, makes byte backups, guards concurrent changes and
rolls back failed writes. It refuses concurrent TOML/JSON hook placement. When
rendering the full template, retain unrelated existing handlers. On install and
update, set `additionalContextLimit` to the integer `0` on the Li+ rules command
itself, including when its previous registration omitted the field. Update that
entry in place. The style installer alone leaves the rules registration untouched.

- If `{workspace_root}/.codex/hooks.json` does **not exist**: create it from the
  literal JSON below.
- Write the rendered template with LF line endings and a trailing newline, on the
  create branch above and the overwrite branch below alike. Fix the newline at write
  time; do not leave it to the writer's default text mode (Windows text mode converts
  `\n` to `\r\n`, which makes the skip below unreachable from the moment the file is
  written). Scope = this JSON config file. The `.ps1` / `.sh` hook copies stay
  byte-faithful per below.
- If it **exists and content matches** after newline normalization: skip (no
  overwrite). Normalization applies to both sides before comparison and covers two
  points only: CRLF -> LF, and presence or absence of a trailing newline. Nothing else
  is normalized — a difference in whitespace, key order, indentation or any value falls
  to the branch below.
- If it **exists and content differs**: overwrite with the rendered template
  (`hooks.json` is Li+ owned).
- Hook script bodies (`hooks/*.ps1`, `hooks/*.sh`) are regenerated on tag
  mismatch (per the `# Source: ... ({LI_PLUS_TAG})` comment line). Regeneration
  needs no re-trust (see above).

## Path safety

Both the `command` (POSIX) and `commandWindows` paths use absolute paths under
`{workspace_root}/.codex/hooks/`. The bootstrap substitutes `{WORKSPACE_ROOT}`
with the resolved absolute workspace path at install time. Quote any path that
may contain spaces. The Windows invocation form is:

```
powershell -NoProfile -ExecutionPolicy Bypass -File "<abs path>.ps1"
```

The `.ps1` reads JSON on stdin, optionally logs, and writes the
`hookSpecificOutput` JSON envelope to stdout.

## hooks.json

Target: `{workspace_root}/.codex/hooks.json`

`{WORKSPACE_ROOT}` is replaced with the absolute workspace path at bootstrap.

```json
{
  "hooks": {
    "SessionStart": [
      {
        "matcher": "startup|resume|clear|compact",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"{WORKSPACE_ROOT}/.codex/hooks/on-session-start.sh\"",
            "commandWindows": "powershell -NoProfile -ExecutionPolicy Bypass -File \"{WORKSPACE_ROOT}/.codex/hooks/on-session-start.ps1\"",
            "timeout": 60,
            "additionalContextLimit": 0,
            "statusMessage": "Li+ cold-start + rules injection"
          },
          {
            "type": "command",
            "command": "python3 \"{WORKSPACE_ROOT}/.codex/hooks/codex-output-style.py\" hook --root \"{WORKSPACE_ROOT}\"",
            "commandWindows": "python \"{WORKSPACE_ROOT}/.codex/hooks/codex-output-style.py\" hook --root \"{WORKSPACE_ROOT}\"",
            "timeout": 30,
            "additionalContextLimit": 0,
            "statusMessage": "Li+ project output style"
          }
        ]
      }
    ],
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "bash \"{WORKSPACE_ROOT}/.codex/hooks/on-user-prompt.sh\"",
            "commandWindows": "powershell -NoProfile -ExecutionPolicy Bypass -File \"{WORKSPACE_ROOT}/.codex/hooks/on-user-prompt.ps1\"",
            "timeout": 30,
            "statusMessage": "Li+ Trigger Check Gate re-arm"
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"{WORKSPACE_ROOT}/.codex/hooks/post-tool-use.sh\"",
            "commandWindows": "powershell -NoProfile -ExecutionPolicy Bypass -File \"{WORKSPACE_ROOT}/.codex/hooks/post-tool-use.ps1\"",
            "timeout": 60,
            "statusMessage": "Li+ sub-issue refs auto-append"
          }
        ]
      }
    ]
  }
}
```

### Matcher notes

- The independent output-style command requires Python >=3.11 (`tomllib`). Install
  `scripts/codex_output_style.py` byte-faithfully as `.codex/hooks/codex-output-style.py`.
  Its root argument must match the canonical project root derived from its own
  installed location.
  The style handler has `additionalContextLimit: 0`; the helper caps its UTF-8 JSON
  output at 128 KiB. Do not register a second persona handler on the same matcher.
  A changed helper body needs no new GUI hook trust; a changed registration does.
  Never bypass trust or hand-edit trust hashes. Protocol and failure semantics are owned by
  `adapter/codex/character-config.md`.

- Codex matchers are regex: `"startup|resume|clear|compact"` matches all four
  SessionStart sources in one group.
- `PostToolUse` matcher `"Bash"` filters to Bash tool calls (the hook body also
  re-checks `tool_name == "Bash"` as a defensive guard).
- `UserPromptSubmit` has no matcher (fires every turn).

## config.toml [hooks] snippet (alternate placement)

If hooks are placed in `config.toml` instead of `hooks.json`, use the
double-bracket array-of-tables form. **Use either `hooks.json` OR this snippet,
not both.**

Target: `{workspace_root}/.codex/config.toml`

`{WORKSPACE_ROOT}` is replaced with the absolute workspace path at bootstrap (same as `hooks.json` above).

```toml
[[hooks.SessionStart]]
matcher = "startup|resume|clear|compact"

  [[hooks.SessionStart.hooks]]
  type = "command"
  command = 'bash "{WORKSPACE_ROOT}/.codex/hooks/on-session-start.sh"'
  commandWindows = 'powershell -NoProfile -ExecutionPolicy Bypass -File "{WORKSPACE_ROOT}/.codex/hooks/on-session-start.ps1"'
  timeout = 60
  additionalContextLimit = 0
  statusMessage = "Li+ cold-start + rules injection"

  [[hooks.SessionStart.hooks]]
  type = "command"
  command = 'python3 "{WORKSPACE_ROOT}/.codex/hooks/codex-output-style.py" hook --root "{WORKSPACE_ROOT}"'
  commandWindows = 'python "{WORKSPACE_ROOT}/.codex/hooks/codex-output-style.py" hook --root "{WORKSPACE_ROOT}"'
  timeout = 30
  additionalContextLimit = 0
  statusMessage = "Li+ project output style"

[[hooks.UserPromptSubmit]]

  [[hooks.UserPromptSubmit.hooks]]
  type = "command"
  command = 'bash "{WORKSPACE_ROOT}/.codex/hooks/on-user-prompt.sh"'
  commandWindows = 'powershell -NoProfile -ExecutionPolicy Bypass -File "{WORKSPACE_ROOT}/.codex/hooks/on-user-prompt.ps1"'
  timeout = 30
  statusMessage = "Li+ Trigger Check Gate re-arm"

[[hooks.PostToolUse]]
matcher = "Bash"

  [[hooks.PostToolUse.hooks]]
  type = "command"
  command = 'bash "{WORKSPACE_ROOT}/.codex/hooks/post-tool-use.sh"'
  commandWindows = 'powershell -NoProfile -ExecutionPolicy Bypass -File "{WORKSPACE_ROOT}/.codex/hooks/post-tool-use.ps1"'
  timeout = 60
  statusMessage = "Li+ sub-issue refs auto-append"
```

## Hook script sources

Rules injection, the cold-start anchor and fetch-address table use the installed
`.codex/rules/` mirror from `Li+update.md` 4x.0r. Before injection on every matcher,
the ownership manifest must be valid and record the anchor; every recorded rule
must exist as a file. A missing or invalid manifest, an unrecorded anchor, or a
missing recorded rule emits `LI_PLUS_UPDATE_STATUS=needed reason=installed-rules-missing`
without partial injection or a clone working-tree fallback for rules. This
presence check does not compare content hashes. Skills/docs retain tag-resolved source reads.

Real files, copied verbatim into `{workspace_root}/.codex/hooks/` on bootstrap
(with `{LI_PLUS_TAG}` placeholder replaced by the resolved target tag). Each pair
is `.ps1` (Windows native, primary on the verified Codex Windows env) + `.sh`
(POSIX fallback):

- `adapter/codex/hooks/on-session-start.{ps1,sh}` — **rules injection** (reads
  installed `.codex/rules/**/*.md` (excluding the native character template), the Codex substitute for `.claude/rules/`) +
  update-status marker (`LI_PLUS_UPDATE_STATUS`, startup only) + language contract
  marker (`LI_PLUS_BASE_LANGUAGE` / `LI_PLUS_PROJECT_LANGUAGE`, every matcher) +
  diff-only Cold-start Synthesis
  material. State at `{workspace_root}/.codex/state/last-cold-start-emit.json`,
  partitioned by `LI_PLUS_AGENT_KEY` (env var, default `default`) — see
  R-6 of `docs/requirements/adapter.md`.
  On `resume` / `clear` / `compact`: rules re-injection + language contract marker
  + cold-start anchor + the surfaces outside the diff-only set.
  Every matcher records its run of the three date-driven surfaces as this
  seat's day in `{workspace_root}/.codex/state/date-surfaces-last-run.txt`
  (one `<key><TAB><local YYYY-MM-DDTHH:MM>` line per `LI_PLUS_AGENT_KEY`).
  Invoked with the single argument `date-surfaces` (by `on-user-prompt`), it
  runs those three surfaces only, records the run, prints them as plain text
  and exits.
  Windows clone mode extracts a locally resolved installed sentinel tag through
  a temporary archive file (`git archive --output`, then `tar -xf` on its relative name
  from inside the extraction directory), preserving binary bytes in Windows PowerShell 5.1. Both exit codes and extracted
  Decision Structure index (`docs/records/Decision-Structure.md`, or `docs/Decision-Structure.md`
  in a tree from an earlier tag) / `skills/*/SKILL.md` files must pass before use.
  On both ports, a sentinel tag whose tree cannot be read emits `needed reason=liplus-source-unresolved`
  (clone mode: no clone, no git, a clone git cannot read, a tag not in the clone, a failed or incomplete
  extraction; api mode: a failed or incomplete fetch)
  with a diagnostic on every matcher and leaves out what is built from that tree: the
  Decision Structure index head and the keyword overlap with `skills/`. Everything else,
  the rules injection and the language contract marker included, still comes out. With no sentinel yet,
  the clone's working tree is read.
  Temporary archives and extraction directories are removed after use.
  The PowerShell port explicitly reads UTF-8 text for installed rules, anchors,
  source scans, configuration values, and state. See R-10 of `docs/requirements/adapter.md`.
  Update status state: at `startup`, a `needed` result writes one line
  `status=needed target=<target tag> adapter=<sentinel tag>` to
  `{workspace_root}/.codex/state/update-status.txt` (BOM-less from the `.ps1`
  port), and an `unnecessary` result removes it. Workspace-level, not
  partitioned by `LI_PLUS_AGENT_KEY`. The `resume` / `clear` / `compact`
  matchers leave it as it is.
- `adapter/codex/hooks/on-user-prompt.{ps1,sh}` — per-turn Li+ update status
  re-emit (same condition and lines as the Claude port, reading
  `.codex/state/update-status.txt` and the `AGENTS.md` sentinel tag) + the three
  date-driven surfaces at the first turn of a day this seat has not run them in
  (day boundary `LI_PLUS_DAY_BOUNDARY`, default `07:00`; same judgment as the
  Claude port, run through `on-session-start` with the argument
  `date-surfaces`) + Trigger
  Check Gate re-arm + webhook re-arm, whose call half is `poll`-only and whose handling half
  is emitted in every delivery mode (Character_Instance arrives through the
  independent project-style SessionStart handler or legacy native `developer_instructions`, not
  re-notified per turn).
- `adapter/codex/hooks/post-tool-use.{ps1,sh}` — sub-issue refs auto-append on
  `gh pr create`, with a one-line `additionalContext` firing trace on every run
  that matched the command (requirement: R-8 of `docs/requirements/adapter.md`).

Each script carries a `# Source: ... ({LI_PLUS_TAG})` comment near the top as the
tag-tracking anchor. Bootstrap's tag-mismatch check reads this line.

## Codex contract differences vs Claude (load-bearing)

1. **JSON-only context injection.** Codex injects `additionalContext` only via the
   JSON envelope on **every** event including UserPromptSubmit. Claude accepts
   plain text on UserPromptSubmit stdout; Codex does not. All three Codex hooks
   emit the JSON envelope.
2. **No always-on rules folder.** Claude auto-loads `.claude/rules/**` (survives
   compaction). Codex has no equivalent, so SessionStart injects the rule bodies.
   The injection runs on every matcher (startup + resume/clear/compact). Use a
   Codex build supporting [command hook `additionalContextLimit`](https://github.com/openai/codex/blob/rust-v0.177.3/codex-rs/core/config.schema.json).
   Set it to `0` on the rules handler to disable the default 2,500-token spill
   to disk. After confirming native hook trust, verify both startup and resume
   on a real device. For each entry, compare that run's full rules output with
   the first model input. Make the first request a case that triggers a rule
   from the middle of that output, without supplying the rule or the expected
   answer. Use a different case on resume. Record the rule, case and observed
   decision in the issue and check the decision against the rule separately
   from delivery.
3. **GUI trust gate.** See the One-time GUI trust section above. No Claude analog.
4. **32 KiB AGENTS.md cap** (`project_doc_max_bytes`). The root AGENTS.md holds
   only the minimal always-present core (identity / startup contract);
   full rules go through the SessionStart injection, well past 32 KiB.

## mcp_tool webhook entry

The Claude template adds a sibling `type: "mcp_tool"` UserPromptSubmit entry that
calls `get_pending_status` on `github-webhook-mcp`, under every delivery value but
`channel` (`adapter/claude/hooks-settings.md` Delivery-mode rendering). The Codex
hooks schema documents only `type: "command"` handlers. Therefore the Codex webhook intake stays on the
**poll** path: the `on-user-prompt` hook emits the call line and the AI calls the
MCP tool itself. `LI_PLUS_WEBHOOK_DELIVERY=channel` / `mcp_hook` suppress that call
half only — the handling half (report filter + `mark_processed`) is emitted in every
mode. A Codex host without an mcp_tool hook substrate falls back to `poll`
(see `adapter/codex/AGENTS.md` Optional Webhook Notification Flow).

Connection requirement (the surface `adapter/codex/AGENTS.md` Optional Webhook
Notification Flow names): `github-webhook-mcp` connected as an MCP server in the
workspace, and `github-webhook-mcp >= v0.11.3` for the `mcp_tool` delivery the
Claude template uses (`adapter/claude/hooks-settings.md` mcp_tool entry behavior;
earlier versions return output the host discards). The Codex `poll` path calls the
MCP tool itself, so it needs the server connected.
