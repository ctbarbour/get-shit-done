# Requirements: GSD Ralph Loop

**Defined:** 2026-02-10
**Core Value:** Fully autonomous milestone execution — Claude reads state, does one action, exits, loop continues until done.

## v1 Requirements

Requirements for initial release. Each maps to roadmap phases.

### Core Loop

- [ ] **LOOP-01**: Script executes a while loop calling `claude -p` with a constructed prompt each iteration
- [ ] **LOOP-02**: Script reads STATE.md to determine current phase number and phase status
- [ ] **LOOP-03**: Script routes to correct action based on phase status (plan, execute, or verify)
- [ ] **LOOP-04**: Script builds action-specific prompts (different context for plan vs execute vs verify)
- [ ] **LOOP-05**: Script passes prompt to `claude -p` and captures exit code

### Safety

- [ ] **SAFE-01**: Script captures STATE.md hash before and after each iteration to detect progress
- [ ] **SAFE-02**: Script implements circuit breaker that halts after N consecutive no-progress iterations (default 3)
- [ ] **SAFE-03**: Script detects milestone completion from STATE.md and exits with success
- [ ] **SAFE-04**: Script enforces maximum iteration limit (default 50) and exits with limit-reached status
- [ ] **SAFE-05**: Script handles SIGINT/SIGTERM gracefully without corrupting state

### Observability

- [ ] **OBSV-01**: Script saves Claude's output to a per-iteration log file
- [ ] **OBSV-02**: Script prints exit summary showing iteration count, final state, and reason for exit
- [ ] **OBSV-03**: Script supports --verbose flag for detailed per-iteration progress output

### CLI

- [ ] **CLI-01**: Script is invocable as `gsd-loop` (or `./bin/gsd-loop.sh`)
- [ ] **CLI-02**: Script accepts --max-iterations flag to override default iteration limit
- [ ] **CLI-03**: Script validates .planning/STATE.md exists before starting

## v2 Requirements

Deferred to future release. Tracked but not in current roadmap.

### Enhanced CLI

- **CLI-04**: Script accepts --cooldown flag for seconds between iterations
- **CLI-05**: Script supports --dry-run to show next action without executing

### Monitoring

- **OBSV-04**: Dry-run mode shows what action would be taken without invoking Claude
- **OBSV-05**: Log rotation keeping last N iteration logs

### Advanced Safety

- **SAFE-06**: Circuit breaker half-open state with automatic recovery attempt after cooldown
- **SAFE-07**: Configurable circuit breaker threshold via CLI flag

## Out of Scope

| Feature | Reason |
|---------|--------|
| Session resumption (--resume) | Full context reset is the design; --resume accumulates stale context |
| Tmux dashboard | Over-engineering for v1; tail the log instead |
| Rate limiting | Claude Code handles its own rate limits |
| Live streaming output | Adds jq dependency; not needed for unattended mode |
| Interactive approval gates | Defeats "fully autonomous" goal |
| Per-project config file (.gsd-looprc) | CLI flags sufficient for v1 |
| JSON parsing of Claude output | Fragile; STATE.md diffing is more reliable |
| Cross-platform compatibility | Not needed for v1; macOS focus first |

## Traceability

Which phases cover which requirements. Updated during roadmap creation.

| Requirement | Phase | Status |
|-------------|-------|--------|
| LOOP-01 | Phase 1 | Pending |
| LOOP-02 | Phase 1 | Pending |
| LOOP-03 | Phase 1 | Pending |
| LOOP-04 | Phase 1 | Pending |
| LOOP-05 | Phase 1 | Pending |
| CLI-03 | Phase 1 | Pending |
| SAFE-01 | Phase 2 | Pending |
| SAFE-02 | Phase 2 | Pending |
| SAFE-03 | Phase 2 | Pending |
| SAFE-04 | Phase 2 | Pending |
| SAFE-05 | Phase 2 | Pending |
| OBSV-01 | Phase 3 | Pending |
| OBSV-02 | Phase 3 | Pending |
| OBSV-03 | Phase 3 | Pending |
| CLI-01 | Phase 3 | Pending |
| CLI-02 | Phase 3 | Pending |

**Coverage:**
- v1 requirements: 16 total
- Mapped to phases: 16
- Unmapped: 0

---
*Requirements defined: 2026-02-10*
*Last updated: 2026-02-10 after roadmap creation*
