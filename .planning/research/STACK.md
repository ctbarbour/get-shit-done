# Stack Research

**Domain:** Autonomous AI execution loops (bash-based)
**Researched:** 2026-02-10
**Confidence:** HIGH

## Recommended Stack

### Core Technologies

| Technology | Version | Purpose | Why Recommended |
|------------|---------|---------|-----------------|
| Bash | 3.2+ | Loop orchestrator, state machine | Ships with macOS/Linux; Ralph uses bash successfully at 1800+ lines; no install required |
| Claude Code CLI | latest | AI executor per iteration | `claude -p` provides non-interactive mode with JSON output; the tool we're wrapping |
| GSD state files | existing | Persistent memory between loops | `.planning/STATE.md`, `ROADMAP.md` already maintained by GSD workflows; no new format needed |

### Supporting Tools (bash builtins + coreutils only)

| Tool | Purpose | When to Use |
|------|---------|-------------|
| `md5sum` / `md5` | State file diffing | Compare STATE.md before/after each iteration to detect progress |
| `date` | Timestamps, cooldown tracking | Circuit breaker timing; macOS uses `date` differently than GNU — need compatibility |
| `trap` | Signal handling | Graceful shutdown on SIGINT/SIGTERM; cleanup temp files |
| `mktemp` | Temp file management | Store state snapshots for diffing; auto-cleaned on exit |
| `tee` | Log capture | Save Claude output while processing it |

### Development Tools

| Tool | Purpose | Notes |
|------|---------|-------|
| bats-core | Bash testing | Ralph uses bats for 484 tests; industry standard for bash testing |
| shellcheck | Static analysis | Catches quoting issues, unused vars, portability problems |

## Installation

```bash
# No installation needed — bash + coreutils only
# The script IS the tool

# For development/testing:
brew install bats-core   # macOS
apt install bats         # Linux

# Static analysis:
brew install shellcheck
```

## Alternatives Considered

| Recommended | Alternative | When to Use Alternative |
|-------------|-------------|-------------------------|
| Pure bash | Python wrapper | If JSON parsing becomes too complex; but adds a dependency |
| md5 state diffing | git diff on STATE.md | If git is always available; but adds git dependency on state tracking |
| File-based circuit breaker | In-memory (variables) | Never — state must survive script restart |

## What NOT to Use

| Avoid | Why | Use Instead |
|-------|-----|-------------|
| jq for JSON parsing | External dependency; not installed by default on macOS | `grep`/`sed` for simple field extraction from Claude's JSON output |
| Python/Node subprocess | Adds runtime dependency; breaks zero-dep philosophy | Pure bash with coreutils |
| `--resume` session continuity | Contradicts full-context-reset design; accumulates stale context | Fresh `claude -p` each iteration |
| GNU-specific bash features (4.0+) | macOS ships bash 3.2; breaks cross-platform | POSIX-compatible patterns; arrays limited to indexed |
| `eval` for dynamic commands | Security risk; hard to debug | Functions and explicit command construction |

## Stack Patterns by Variant

**If Claude output needs JSON parsing:**
- Use `--output-format json` with `grep`/`sed` for field extraction
- Ralph's `response_analyzer.sh` shows how to do this reliably
- For simple fields: `grep -o '"field":"[^"]*"' | cut -d'"' -f4`

**If cross-platform date handling needed:**
- Use Ralph's `date_utils.sh` pattern: detect OS, wrap date commands
- macOS: `date -v+30M` vs Linux: `date -d "+30 minutes"`
- Or use epoch seconds everywhere: `date +%s`

## Version Compatibility

| Component | Minimum | Notes |
|-----------|---------|-------|
| Bash | 3.2 | macOS default; avoid associative arrays (bash 4+) |
| Claude Code CLI | latest | Must support `-p` flag and `--output-format json` |
| coreutils | any | `md5sum` (Linux) vs `md5` (macOS) — need abstraction |

## Ralph Reference Patterns

**Ralph's command construction (`ralph_loop.sh:955-1014`):**
- Uses bash arrays for safe argument building (no eval, no word splitting)
- `CLAUDE_CMD_ARGS=("claude" "--output-format" "json" "-p" "$prompt")`
- This is the correct pattern for our loop

**Ralph's state file approach (`.ralph/` directory):**
- Separate files for each concern: `.exit_signals`, `.circuit_breaker_state`, `.call_count`
- We simplify: GSD's STATE.md is our single source of truth

**Ralph's logging (`ralph_loop.sh:1469-1612`):**
- Per-iteration log files: `claude_output_N.log`
- Main log: `ralph.log`
- We should adopt: per-iteration logs help debug stagnation

## Sources

- Ralph implementation: `/Users/tucker/src/github.com/frankbria/ralph-claude-code/ralph_loop.sh`
- Ralph circuit breaker: `/Users/tucker/src/github.com/frankbria/ralph-claude-code/lib/circuit_breaker.sh`
- GSD tools: `/Users/tucker/src/github.com/gsd-build/get-shit-done/get-shit-done/bin/gsd-tools.js`
- Claude Code CLI docs for `-p` and `--output-format` flags

---
*Stack research for: autonomous AI execution loops*
*Researched: 2026-02-10*
