# Building a Hands‑Free “Ralph Loop” for Codex

This walkthrough documents how I wired Codex into an autonomous, no-prompt execution loop (“Ralph Loop”) on Jason’s workstation. It’s written for future teammates who need the same behavior quickly and safely.

## Goals
- Run Codex in fully headless mode with `approval_policy=never`.
- Auto-restart the agent after each run, with a short backoff.
- Keep workspace context fixed (e.g., `/home/jason/projects/big-brain`).
- Embed operating rules so the agent doesn’t nag for confirmation.
- Keep secrets safe and avoid leaking draft outputs.

## Components
- **Prompt** (`~/.codex/hooks/ralph-loop.prompt.md`): operating rules for the agent.
- **Runner** (`~/.codex/hooks/ralph-loop.sh` + shareable copy in `~/projects/ralph-loop-runner/ralph-loop.sh`): shell loop that launches Codex with the right flags and pretty output.
- **Docs** (`~/.codex/hooks/README.md` + `~/projects/ralph-loop-runner/README.md`): quick usage notes.

## Why it was needed
Codex’s `exec` command is interactive by default and expects approval for certain actions. Jason wants 99% automation with no “continue?” prompts. The loop enforces:
- Approval policy set to “never”.
- Sandbox bypass (local machine, no secrets in commands).
- Continuous retries to keep progress flowing.

## Implementation steps
1) **Create the autopilot prompt**
   - Path: `~/.codex/hooks/ralph-loop.prompt.md`
   - Content: rules to (a) never pause unless destructive/missing secrets/ambiguous, (b) emit short status after each subtask, (c) default to revenue/brand automation, (d) follow AGENTS.md/CODEX.md safety rules, (e) draft-only for outbound comms.

2) **Add the loop runner**
   - Path: `~/.codex/hooks/ralph-loop.sh`
   - Behavior:
     - Accepts workdir (default: current dir) and optional prompt path.
     - Reads prompt file into a variable and passes it as the Codex `exec` prompt argument.
     - Uses flags: `-C <workdir>`, `--skip-git-repo-check`, `--dangerously-bypass-approvals-and-sandbox`.
     - Repeats forever with configurable sleep (`SLEEP_SECONDS`, default 5s).
     - Environment overrides: `APPROVAL_POLICY`, `SLEEP_SECONDS`, `CODEX_BIN`.
   - Made executable: `chmod +x ~/.codex/hooks/ralph-loop.sh`.

3) **Document usage**
   - Updated `~/.codex/hooks/README.md` with a short “Ralph Loop” section:
     ```
     ~/.codex/hooks/ralph-loop.sh /home/jason/projects/big-brain
     APPPROVAL_POLICY=never SLEEP_SECONDS=5 CODEX_BIN=codex
     ```

4) **Validate the CLI flags**
   - `codex exec` uses `-C` (not `--cwd`).
   - `--skip-git-repo-check` for workspaces without git.
   - `--dangerously-bypass-approvals-and-sandbox` to honor approval_policy=never on trusted local runs.
   - Verified via `codex exec --help`.

5) **Run and verify**
   - Start: `~/.codex/hooks/ralph-loop.sh /home/jason/projects/big-brain`.
   - Check processes:
     - `ps -u $USER -o pid,cmd | grep 'codex exec'`
     - `ps -u $USER -o pid,ppid,cmd | grep ralph-loop.sh`
   - Optional background run:
     - `nohup ~/.codex/hooks/ralph-loop.sh /home/jason/projects/big-brain > /tmp/ralph.log 2>&1 &`
     - Tail logs: `tail -f /tmp/ralph.log`
   - Stop: `pkill -f ralph-loop.sh` (or Ctrl+C if foreground).

## Safety choices
- Kept loop local-only; no secrets are passed on the command line.
- Draft-only rule for outbound comms is baked into the prompt.
- Sandbox bypass is explicit; only do this on trusted, local environments.
- Approval policy remains “never” unless overridden by env var.

## Customization knobs
- `SLEEP_SECONDS`: increase if Codex rate-limits or to reduce CPU.
- `CODEX_BIN`: point to alternate Codex binary if installed elsewhere.
- Prompt file: edit rules/voice without touching the runner.

## Pitfalls to avoid
- Using `--cwd` (invalid) instead of `-C`.
- Forgetting executable bit on the script.
- Running on an untrusted host with `--dangerously-bypass-approvals-and-sandbox`.
- Not tailing logs when backgrounding—harder to see failures.

## Output format (pretty by default)
```
[bead|title] [event_kind] status? exit? message-or-snippet
```
Examples:
```
[jason-ejc|Scaffold Big Brain multi-agent OS] [command_execution] completed exit=0 ls agents
[jason-ejc|Scaffold Big Brain multi-agent OS] [reasoning] Checking AGENTS.md for relevant info
[jason-ejc|Scaffold Big Brain multi-agent OS] [agent_message] pong
```

## Quick start (copy/paste)
```bash
# foreground
~/projects/ralph-loop-runner/ralph-loop.sh /home/jason/projects/big-brain

# background with logging
LOG_FILE=/tmp/ralph.log ~/projects/ralph-loop-runner/start.sh /home/jason/projects/big-brain

# watch processes
ps -u $USER -o pid,cmd | grep 'codex exec'
```

## Healthcheck & ops helpers
- Healthcheck: `~/projects/ralph-loop-runner/healthcheck.sh` (optionally pass a substring like `big-brain`).
- Systemd (user): see `~/projects/ralph-loop-runner/README.md` for a ready-to-paste unit.
- Log rotation: sample logrotate stanza in the README for `/tmp/ralph.log`.

## Next improvements
- Healthcheck: warn if no `codex exec` process is alive.
- Log rotation for `/tmp/ralph.log`.
- Optional systemd user unit for auto-start.

That’s it—Ralph Loop keeps Codex moving without nagging for confirmations, aligned to Jason’s autopilot rules.
### Colors
ANSI colors are enabled by default (`COLOR_OUTPUT=1`) and map to event kinds so you can spot agent responses (`green`), command executions (`cyan`), and lifecycle markers (`yellow`). Disable with `COLOR_OUTPUT=0` if you prefer monochrome logs.
```
COLOR_OUTPUT=1 ~/projects/ralph-loop-runner/ralph-loop.sh /home/jason/projects/big-brain
```
## Bead context automation
Each run now dynamically queries `bd ready --json` to discover the highest-priority bead (prefer `in_progress` entries) and prepends its title/description/labels directly into the prompt. That way the loop always focuses on the bead work you gave it—no need to issue fresh instructions every time.

## Auto-bead generation
The prompt now also tells Codex to create a new bead via `bd create` whenever it surfaces a new feature gap, blocker, or missing integration. The generated bead is mentioned in the status update so you can follow the new work item immediately.
