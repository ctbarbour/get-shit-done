# gsd-loop

Autonomous execution loop for GSD milestones. Wraps `claude -p` in a bash loop that reads `.planning/STATE.md`, determines the next action, invokes Claude with a targeted prompt, and repeats until the milestone is done or a safety limit is hit.

The loop handles **execution and verification only**. All planning must be done upfront in an interactive Claude Code session.

## Workflow

### 1. Plan interactively (human in the loop)

Open a Claude Code session in your project and set everything up:

```
/gsd:new-project
/gsd:new-milestone
/gsd:plan-phase 1
/gsd:plan-phase 2
/gsd:plan-phase 3
```

You can plan all phases in one session — there's no requirement to plan them sequentially. By the end of this step, every phase should have PLAN.md files in its `.planning/phases/` directory.

### 2. Execute autonomously (machine in the loop)

```bash
gsd-loop
```

The loop picks up where you left off. It reads STATE.md, determines the next execute or verify action, invokes Claude, and advances through phases until the milestone is complete.

If the loop encounters an unplanned phase, it stops with exit code 4 and tells you which phase to plan:

```
[GSD-LOOP 14:30:01] ERROR: Phase 2 (Feature Implementation) needs planning.
[GSD-LOOP 14:30:01] Planning requires human interaction and cannot run autonomously.
[GSD-LOOP 14:30:01] Run this in an interactive Claude Code session first:
[GSD-LOOP 14:30:01]   /gsd:plan-phase 2
[GSD-LOOP 14:30:01] Then re-run gsd-loop to continue execution.
```

### Why this split?

GSD's planning workflows (`/gsd:plan-phase`, `/gsd:discuss-phase`) ask clarifying questions, present choices, and need human judgment. These use `AskUserQuestion` which requires interactive input — impossible in `claude -p` mode.

Execution and verification are fully autonomous. Plans have explicit tasks, success criteria, and verification steps that Claude can follow without guidance.

## Prerequisites

- **Claude CLI** installed and in your PATH (`claude --version` to check)
- A GSD project with `.planning/STATE.md` and `.planning/ROADMAP.md` already set up
- **All phases planned** with PLAN.md files (run `/gsd:plan-phase N` for each)
- Bash 3.2+ (ships with macOS and all common Linux distros)

## Installation

### Run from the repo

```bash
./bin/gsd-loop.sh
```

### Install as a global command

```bash
mkdir -p ~/.local/bin
ln -sf /path/to/get-shit-done/bin/gsd-loop.sh ~/.local/bin/gsd-loop
```

Make sure `~/.local/bin` is in your `PATH`. Then run from any GSD project:

```bash
gsd-loop
```

### Uninstall

```bash
rm ~/.local/bin/gsd-loop
```

## Usage

```
gsd-loop [OPTIONS]
```

**Must be run from the project root** (the directory containing `.planning/`).

### Options

| Flag | Default | Description |
|------|---------|-------------|
| `--verbose` | off | Show detailed pre/post-iteration diagnostics |
| `--dry-run` | off | Print the next prompt without invoking Claude |
| `--max-iterations N` | 50 | Override the maximum iteration limit |
| `--help` | | Show usage information |

### Examples

```bash
# Run with defaults — loops until milestone complete or 50 iterations
gsd-loop

# See what the loop would do next without running Claude
gsd-loop --dry-run

# Run with full diagnostic output
gsd-loop --verbose

# Limit to 10 iterations (useful for testing)
gsd-loop --max-iterations 10

# Combine flags
gsd-loop --verbose --max-iterations 20
```

## How it works

Each iteration follows the same cycle:

1. **Parse** `.planning/STATE.md` to determine the current phase, status, and progress
2. **Decide** the next action based on status keywords
3. **Refuse** if the action is `plan` or `unknown` (exit with instructions)
4. **Build** an action-specific prompt telling Claude to run the appropriate GSD command
5. **Invoke** `claude -p "<prompt>"` and capture output to a log file via `tee`
6. **Detect progress** by comparing the MD5 hash of `STATE.md` before and after
7. **Repeat** or **stop** based on completion, circuit breaker, or iteration limit

### Action routing

The loop reads the `Status:` line in `STATE.md` and routes to one of:

| Status contains | Action | What happens |
|-----------------|--------|--------------|
| `plan` | Refused | Exits with code 4 and tells you to plan interactively |
| `execut` | Execute phase plans | Invokes `/gsd:execute-phase N` |
| `verif` | Verify phase work | Invokes `/gsd:verify-work N` |
| `complete` | Advance to next phase or finish | Checks milestone progress |
| (unknown) | Refused | Exits with code 4 |

## Safety rails

### Planning gate

The loop will not attempt to plan phases. If it encounters a phase whose status contains "plan" or is unrecognized, it halts immediately and tells you what to do. This prevents the loop from stalling on interactive questions it can't answer.

### Circuit breaker

If `STATE.md` doesn't change for **3 consecutive iterations**, the loop halts. This prevents burning tokens when Claude is stuck in a non-productive loop.

The counter resets whenever a state change is detected.

### Maximum iteration limit

Defaults to 50. Override with `--max-iterations`. When reached, the loop exits with code 2.

### Signal handling

`Ctrl+C` (SIGINT) and SIGTERM are caught cleanly. The loop prints a summary and exits with code 130. No state files are left in a corrupted state.

## Logging

Every Claude invocation's output is saved to a timestamped log file:

```
.gsd-loop/logs/2026-02-11_14-30-05_iter-001.log
.gsd-loop/logs/2026-02-11_14-32-18_iter-002.log
.gsd-loop/logs/latest.log  -> 2026-02-11_14-32-18_iter-002.log
```

- Output is visible in real-time (piped through `tee`)
- `latest.log` is a symlink to the most recent iteration's log
- Logs are never rotated or deleted automatically

### Verbose mode

With `--verbose`, each iteration prints:

**Before Claude runs:**
- Phase number and name
- Current status and progress percentage
- Action being taken
- STATE.md hash (for debugging stagnation)
- Log file path

**After Claude returns:**
- Claude's exit code
- New STATE.md hash
- Whether progress was detected

## Exit codes

| Code | Meaning |
|------|---------|
| 0 | Milestone complete, or dry-run finished |
| 1 | Error (missing STATE.md, parse failure, empty prompt) |
| 2 | Max iterations reached |
| 3 | Circuit breaker tripped (no progress) |
| 4 | Phase needs planning (run `/gsd:plan-phase N` interactively) |
| 130 | Interrupted (SIGINT/SIGTERM) |

## Exit summary

Every run ends with a summary block:

```
[GSD-LOOP 14:45:02] === GSD Loop Summary ===
[GSD-LOOP 14:45:02] Iterations completed: 12
[GSD-LOOP 14:45:02] Exit reason: milestone_complete
[GSD-LOOP 14:45:02] Circuit breaker: 0/3 no-progress
[GSD-LOOP 14:45:02] Final state: Phase 3, Status: Complete
[GSD-LOOP 14:45:02] Logs saved: 12 file(s) in .gsd-loop/logs/
[GSD-LOOP 14:45:02] Latest log: .gsd-loop/logs/2026-02-11_14-44-58_iter-012.log
```

## File structure

```
bin/
  gsd-loop.sh           # Main script
  gsd-loop.test.js      # Test suite (node --test)
  lib/
    state-parser.sh     # STATE.md parsing and hash functions
    prompt-builder.sh   # Action-specific prompt construction
```

At runtime, the loop creates:

```
.gsd-loop/
  logs/
    YYYY-MM-DD_HH-MM-SS_iter-NNN.log
    latest.log -> (most recent)
```

## Running tests

```bash
node --test bin/gsd-loop.test.js
```

Tests cover: `--help` output, symlink invocation, missing STATE.md error, `--dry-run` behavior, `--max-iterations` flag, planning refusal, unknown flag handling, and bash syntax validation.

## Troubleshooting

**"Phase N needs planning"** — The loop hit a phase that hasn't been planned yet. Open an interactive Claude Code session and run `/gsd:plan-phase N`, then re-run the loop.

**"STATE.md not found"** — You're not in the project root. `cd` to the directory containing `.planning/`.

**Circuit breaker trips immediately** — Claude is running but not updating STATE.md. Check the latest log file for errors. Common cause: GSD commands not available in `claude -p` mode (the script includes fallback prompts for this).

**Max iterations reached** — The milestone has more work than 50 iterations can cover. Increase with `--max-iterations 100`, or investigate whether Claude is making partial progress each iteration.

**"claude command not found"** — Install the Claude CLI: https://claude.com/cli

**Symlink doesn't work** — Make sure `~/.local/bin` is in your PATH. Add `export PATH="$HOME/.local/bin:$PATH"` to your shell profile.
