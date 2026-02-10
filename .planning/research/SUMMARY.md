# Project Research Summary

**Project:** GSD Ralph Loop
**Domain:** Autonomous AI execution loops (bash-based)
**Researched:** 2026-02-10
**Confidence:** HIGH

## Executive Summary

The GSD Ralph Loop adds an autonomous execution layer to the existing GSD workflow. A bash script wraps Claude Code in a loop, calling `claude -p` with fresh context each iteration. GSD's `.planning/` state files serve as persistent memory that survives context resets. This is a proven pattern — the ralph-claude-code project demonstrates it works at scale with 1800+ lines of bash and 484 tests.

The recommended approach is deliberately minimal: a ~200-400 line bash script that reads STATE.md, builds an action-specific prompt, runs Claude, and checks for progress. The key differentiator over Ralph is that GSD already maintains rich project state — we don't need Ralph's complex state management (10+ state files). We just need a loop that reads existing state and triggers existing workflows.

The primary risks are: Claude not understanding what action to take (mitigated by explicit prompts), infinite loops burning tokens (mitigated by circuit breaker), and GSD skills not loading in non-interactive mode (must validate in phase 1).

## Key Findings

### Recommended Stack

Pure bash + coreutils. Zero external dependencies. See `STACK.md` for details.

**Core technologies:**
- Bash 3.2+ (macOS compatible) — loop orchestrator and state machine
- Claude Code CLI (`claude -p`) — AI executor, non-interactive mode
- GSD `.planning/` state files — persistent memory between iterations

### Expected Features

See `FEATURES.md` for full analysis.

**Must have (table stakes):**
- Main execution loop (while + claude -p)
- State-based action routing (read STATE.md, determine next action)
- Progress detection (STATE.md hash diffing)
- Circuit breaker (stagnation detection, 3-iteration threshold)
- Milestone completion detection
- Per-iteration logging
- Graceful shutdown (signal traps)

**Differentiators over Ralph:**
- Zero configuration (no .ralphrc needed)
- GSD state integration (existing .planning/ files, no new format)
- Semantic action routing (knows plan/execute/verify lifecycle)
- Minimal footprint (~200-400 lines vs 1800+)

**Defer (v2+):**
- Tmux dashboard
- Notification on completion
- Configurable per-project settings file

### Architecture Approach

Single bash script with sourced library files, organized by concern. See `ARCHITECTURE.md` for full diagrams.

**Major components:**
1. State Reader — parses STATE.md, determines current phase and status
2. Prompt Builder — constructs action-specific prompts for claude -p
3. Circuit Breaker — file-based state machine tracking progress/stagnation
4. Logger — per-iteration log capture with rotation
5. Main Loop — orchestrates the read → prompt → execute → check cycle

**Key design decision:** Loop reads STATE.md (read-only) and builds explicit prompts. Claude executes GSD commands which update STATE.md as a side effect. The loop never writes to STATE.md directly.

### Critical Pitfalls

Top 5 from `PITFALLS.md`:

1. **Silent stagnation** — Claude produces output but makes no state change. Mitigate with explicit prompts requiring tool use and circuit breaker.
2. **Infinite token burn** — No circuit breaker = unlimited API spend. Mitigate by implementing circuit breaker from day one.
3. **Skills not loading in -p mode** — GSD slash commands may not work in non-interactive mode. Mitigate by testing early and having fallback to direct workflow file reading.
4. **Cross-platform incompatibility** — macOS vs Linux coreutils differences. Mitigate with platform abstraction layer.
5. **Prompt doesn't match action type** — Static prompt fails for different lifecycle stages. Mitigate with action-specific prompt templates.

## Implications for Roadmap

Based on research, suggested phase structure:

### Phase 1: Core Loop + State Integration
**Rationale:** Must validate the fundamental pattern works before adding safety features. The biggest risk (skills in -p mode) must be tested first.
**Delivers:** Working loop that can execute one full GSD action (e.g., plan phase 1)
**Addresses:** Main loop, state reading, prompt construction, action routing
**Avoids:** Silent stagnation (explicit prompts), skills-not-loading (early validation), cross-platform issues (platform abstraction)

### Phase 2: Circuit Breaker + Progress Detection
**Rationale:** Once the loop works, it needs safety rails before being left unattended. Circuit breaker prevents infinite token burn.
**Delivers:** Stagnation detection, progress tracking, safe exit conditions
**Addresses:** Circuit breaker, progress detection, milestone completion detection
**Avoids:** Infinite loop (circuit breaker), token waste (max iterations)

### Phase 3: Polish + Testing
**Rationale:** Harden for real-world use. CLI interface, logging, error handling, tests.
**Delivers:** Production-ready script with CLI flags, logging, and bats tests
**Addresses:** Logging, graceful shutdown, CLI interface, cross-platform testing
**Avoids:** Log growth (rotation), debugging difficulty (per-iteration logs)

### Phase Ordering Rationale

- Phase 1 must come first because it validates the core assumption (Claude can execute GSD commands in -p mode)
- Phase 2 depends on Phase 1 (can't test circuit breaker without a working loop)
- Phase 3 is polish that can only happen after the core works

### Research Flags

Phases likely needing deeper research during planning:
- **Phase 1:** "How do GSD skills load in `claude -p` mode? May need to test `--allowedTools` flags and skill invocation patterns."

Phases with standard patterns (skip research-phase):
- **Phase 2:** Circuit breaker is well-documented; Ralph's implementation is a direct reference.
- **Phase 3:** Standard bash CLI/logging patterns; no novel research needed.

## Confidence Assessment

| Area | Confidence | Notes |
|------|------------|-------|
| Stack | HIGH | Bash + coreutils is proven by Ralph; no novel technology choices |
| Features | HIGH | Ralph provides clear precedent for what's needed; GSD simplifies significantly |
| Architecture | HIGH | Pattern is straightforward; GSD's existing state management does most of the work |
| Pitfalls | HIGH | Ralph's 484 tests reveal exactly what goes wrong; we learn from their experience |

**Overall confidence:** HIGH

### Gaps to Address

- **Skills in -p mode:** Must validate that `/gsd:plan-phase`, `/gsd:execute-phase` etc. work when invoked via `claude -p`. If not, need alternative prompt strategy (direct workflow file reading).
- **STATE.md parsing reliability:** Need to understand exact STATE.md format to build robust grep-based parser. Read gsd-tools.js state commands during phase 1 planning.

## Sources

### Primary (HIGH confidence)
- Ralph implementation: `/Users/tucker/src/github.com/frankbria/ralph-claude-code/` (1800+ lines, 484 tests)
- GSD architecture: `/Users/tucker/src/github.com/gsd-build/get-shit-done/.planning/codebase/ARCHITECTURE.md`
- GSD state management: `gsd-tools.js` (60+ subcommands)

### Secondary (MEDIUM confidence)
- Claude Code CLI `-p` mode behavior (needs empirical validation for skill loading)
- Cross-platform bash compatibility (well-known patterns, but must test)

---
*Research completed: 2026-02-10*
*Ready for roadmap: yes*
