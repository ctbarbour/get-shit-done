# GSD Ralph Loop

## What This Is

An autonomous execution loop for the GSD workflow that drives milestone completion without human intervention. A bash script wraps Claude Code in a loop, resetting context each iteration and using GSD's `.planning/` state files as persistent memory. Inspired by the [ralph-claude-code](https://github.com/frankbria/ralph-claude-code) project's "ralph loop" pattern.

## Core Value

Fully autonomous milestone execution — Claude reads the project state, does one action, exits, and the loop continues until the milestone is done.

## Requirements

### Validated

- GSD orchestrator-agent architecture with 11 specialized subagents — existing
- Command system with 31 commands in `commands/gsd/` — existing
- State management via `.planning/` directory (STATE.md, ROADMAP.md, config.json) — existing
- Phase-based execution lifecycle: plan, execute, verify — existing
- `gsd-tools.js` CLI utility with 60+ subcommands for state management — existing
- Parallel wave-based plan execution — existing
- Research, planning, and verification agent pipeline — existing
- Codebase mapping with parallel mapper agents — existing
- Zero external runtime dependencies (Node.js built-ins only) — existing

### Active

- [ ] Bash loop script that drives autonomous milestone execution
- [ ] Full context reset between iterations (fresh `claude -p` each time)
- [ ] One atomic action per iteration (plan one phase, execute one plan, or verify one phase)
- [ ] State file diffing to detect progress between iterations
- [ ] Ralph-style circuit breaker for stagnation detection (closed/open/half-open)
- [ ] GSD state files as persistent memory surviving context resets
- [ ] Milestone completion detection from STATE.md
- [ ] Prompt construction that tells Claude to read state and do the next action
- [ ] Integration with existing GSD commands and workflow

### Out of Scope

- Session resumption via `--resume` — full context reset is the design choice
- Human approval gates within the loop — fully autonomous by design
- Web UI or dashboard — CLI-only, consistent with GSD's existing approach
- Tmux integration — Ralph has it, but keep it simple for v1
- Rate limiting — Claude Code handles its own rate limits
- Live streaming output — not needed for non-interactive mode

## Context

**Ralph loop pattern:** The ralph-claude-code project (cloned at `~/src/github.com/frankbria/ralph-claude-code`) implements a bash loop around Claude Code with session continuity, exit signal detection, circuit breakers, and task tracking. Key insight: Claude as autonomous project manager, not just code generator.

**GSD's advantage:** GSD already maintains rich project state in `.planning/` — STATE.md tracks current phase/progress, ROADMAP.md defines the full plan, PLAN.md files specify tasks. This state is designed to be read by fresh Claude instances, making it ideal for context-reset loops.

**Architecture fit:** Each loop iteration maps to one GSD action:
1. Read STATE.md to determine where we are
2. Determine next action (plan phase N, execute phase N plan M, verify phase N)
3. Execute that one action using existing GSD workflows
4. State files get updated as a side effect
5. Loop checks STATE.md for progress

**Key reference:** `ralph_loop.sh` (1,793 lines) is the main orchestrator in the ralph repo. The circuit breaker logic is in `lib/circuit_breaker.sh`. Response analysis is in `lib/response_analyzer.sh`.

## Constraints

- **Language**: Bash — must work on macOS and Linux without additional dependencies
- **Zero deps**: Consistent with GSD's zero-dependency philosophy; no jq, no python, just bash + core utils
- **State format**: Must work with GSD's existing STATE.md format — don't change the state schema
- **Non-interactive**: Claude runs with `-p` flag only, no interactive sessions
- **Idempotent iterations**: Each loop iteration must be safe to retry if interrupted

## Key Decisions

| Decision | Rationale | Outcome |
|----------|-----------|---------|
| Full context reset (not --resume) | Fresh context each iteration prevents context pollution and token accumulation | -- Pending |
| One action per iteration | Keeps each Claude invocation focused and predictable; bash loop handles orchestration | -- Pending |
| STATE.md as progress signal | Already maintained by GSD workflows; no new state format needed | -- Pending |
| Ralph-style circuit breaker | Proven stagnation detection pattern; prevents infinite loops burning tokens | -- Pending |
| Fully autonomous (no pauses) | The whole point is unattended execution; user reviews results after completion | -- Pending |

---
*Last updated: 2026-02-10 after initialization*
