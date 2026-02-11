# Roadmap: GSD Ralph Loop

## Overview

Transform GSD from manually-driven to fully autonomous milestone execution through a bash loop that wraps Claude Code. The loop reads GSD's existing state files, constructs action-specific prompts, invokes `claude -p` with fresh context each iteration, and validates progress through state diffing. Circuit breakers prevent infinite loops, while per-iteration logging provides observability. Three phases deliver: working loop with state integration, safety rails via circuit breaker, and production polish with CLI and tests.

## Phases

**Phase Numbering:**
- Integer phases (1, 2, 3): Planned milestone work
- Decimal phases (2.1, 2.2): Urgent insertions (marked with INSERTED)

Decimal phases appear between their surrounding integers in numeric order.

- [x] **Phase 1: Core Loop + State Integration** - Working loop that executes one full GSD action
- [x] **Phase 2: Circuit Breaker + Safety** - Stagnation detection and safe exit conditions
- [x] **Phase 3: Production Polish** - CLI interface, logging, and testing

## Phase Details

### Phase 1: Core Loop + State Integration
**Goal**: Working bash loop that can execute one complete GSD action (plan/execute/verify)
**Depends on**: Nothing (first phase)
**Requirements**: LOOP-01, LOOP-02, LOOP-03, LOOP-04, LOOP-05, CLI-03
**Success Criteria** (what must be TRUE):
  1. Script reads STATE.md and correctly determines current phase number and status
  2. Script constructs different prompts for different action types (plan vs execute vs verify)
  3. Script invokes `claude -p` with constructed prompt and captures output
  4. Script validates that .planning/STATE.md exists before attempting to run
  5. One full GSD action completes end-to-end (e.g., plan phase 1 creates 01-01-PLAN.md)
**Plans:** 2 plans

Plans:
- [x] 01-01-PLAN.md — State parser, prompt builder, and script skeleton
- [x] 01-02-PLAN.md — Main execution loop and end-to-end validation

### Phase 2: Circuit Breaker + Safety
**Goal**: Loop safely detects stagnation, progress, and completion without burning tokens
**Depends on**: Phase 1
**Requirements**: SAFE-01, SAFE-02, SAFE-03, SAFE-04, SAFE-05
**Success Criteria** (what must be TRUE):
  1. Script captures STATE.md hash before and after each iteration to detect changes
  2. Script halts after 3 consecutive iterations with no STATE.md changes (circuit breaker trips)
  3. Script detects when STATE.md shows milestone complete and exits with success
  4. Script enforces maximum iteration limit (default 50) and exits cleanly when reached
  5. Script traps SIGINT/SIGTERM and exits gracefully without leaving corrupted state files
**Plans:** 1 plan

Plans:
- [x] 02-01-PLAN.md — Circuit breaker with hash-based stagnation detection and safety hardening

### Phase 3: Production Polish
**Goal**: Production-ready script with CLI flags, per-iteration logging, and test coverage
**Depends on**: Phase 2
**Requirements**: OBSV-01, OBSV-02, OBSV-03, CLI-01, CLI-02
**Success Criteria** (what must be TRUE):
  1. Script is invocable as `gsd-loop` or `./bin/gsd-loop.sh` from anywhere
  2. Script saves each Claude invocation's output to a timestamped log file
  3. Script prints exit summary showing iteration count, final state, and exit reason
  4. Script supports --verbose flag that displays detailed progress for each iteration
  5. Script accepts --max-iterations flag to override default iteration limit (50)
**Plans:** 2 plans

Plans:
- [x] 03-01-PLAN.md — Per-iteration logging, verbose mode enhancement, exit summary enhancement
- [x] 03-02-PLAN.md — Symlink-safe CLI installation and automated test suite

## Progress

**Execution Order:**
Phases execute in numeric order: 1 → 2 → 3

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 1. Core Loop + State Integration | 2/2 | ✓ Complete | 2026-02-10 |
| 2. Circuit Breaker + Safety | 1/1 | ✓ Complete | 2026-02-11 |
| 3. Production Polish | 2/2 | ✓ Complete | 2026-02-11 |
