# Feature Research

**Domain:** Autonomous AI execution loops (GSD integration)
**Researched:** 2026-02-10
**Confidence:** HIGH

## Feature Landscape

### Table Stakes (Users Expect These)

Features users assume exist. Missing these = loop is unusable.

| Feature | Why Expected | Complexity | Notes |
|---------|--------------|------------|-------|
| Main execution loop | The core product — call claude -p repeatedly | LOW | `while true; do claude -p "$prompt"; done` with exit conditions |
| State-based action routing | Loop must know WHAT to do each iteration | MEDIUM | Read STATE.md, determine next action (plan/execute/verify) |
| Progress detection | Must know if an iteration made progress | LOW | Diff STATE.md before/after each iteration |
| Milestone completion detection | Must know when to stop (success) | LOW | Check STATE.md for "all phases complete" signal |
| Circuit breaker | Must know when to stop (failure/stagnation) | MEDIUM | Ralph-style closed/open/half-open state machine |
| Logging | Must be able to debug failures after the fact | LOW | Per-iteration log files + summary log |
| Graceful shutdown | Ctrl+C shouldn't corrupt state | LOW | `trap` handlers for SIGINT/SIGTERM |
| Exit summary | User needs to know what happened | LOW | Print iteration count, final state, reason for exit |

### Differentiators (Competitive Advantage over Ralph)

Features that set GSD loop apart from Ralph.

| Feature | Value Proposition | Complexity | Notes |
|---------|-------------------|------------|-------|
| GSD state integration | Uses existing .planning/ state — no new format to learn | LOW | Ralph needs `.ralph/fix_plan.md` + `.exit_signals` + `.response_analysis`; GSD already has STATE.md |
| Zero configuration | Works with any GSD project — no setup beyond `gsd-loop` | LOW | Ralph needs `.ralphrc` + `.ralph/PROMPT.md` per project |
| Semantic action routing | Understands GSD phases (plan → execute → verify) | MEDIUM | Ralph just says "keep working"; GSD loop knows the lifecycle |
| Minimal footprint | Single bash script vs Ralph's 1800-line multi-file system | LOW | Ralph has 7 lib files + templates + monitoring; we need ~200-400 lines |
| Context-free iterations | Full reset means no context pollution between iterations | LOW | Ralph uses --resume which can accumulate stale context |

### Anti-Features (Commonly Requested, Often Problematic)

Features that seem good but create problems for v1.

| Feature | Why Requested | Why Problematic | Alternative |
|---------|---------------|-----------------|-------------|
| Session resumption (--resume) | Maintain context between iterations | Accumulates stale context; defeats the purpose of fresh-context loops | Full reset with state files as memory |
| Tmux dashboard | Pretty monitoring | Adds complexity; not needed for unattended execution | Tail the log file: `tail -f .gsd-loop/loop.log` |
| Rate limiting | Prevent API overuse | Claude Code handles its own rate limits; adding another layer creates confusion | Let Claude Code handle it |
| Live streaming output | See what Claude is doing in real-time | Adds jq dependency; complicates output parsing; not needed for unattended mode | Review logs after completion |
| Interactive approval gates | Human review between phases | Defeats "fully autonomous" goal | Review results after milestone completes |
| Response analysis / JSON parsing | Detect errors in Claude's output | Complex; fragile against format changes; STATE.md is more reliable | Trust state file changes as progress signal |
| Per-project config file | Customize loop behavior per project | Over-engineering for v1; CLI flags sufficient | CLI flags (--max-iterations, --cooldown) |

## Feature Dependencies

```
[Main Loop]
    └──requires──> [State-based Action Routing]
                       └──requires──> [Progress Detection]
                                          └──requires──> [Circuit Breaker]

[Milestone Completion Detection]
    └──requires──> [State-based Action Routing]

[Graceful Shutdown] ──independent──

[Logging] ──independent──
```

### Dependency Notes

- **Main Loop requires State-based Action Routing:** Loop is useless without knowing what action to take
- **Action Routing requires Progress Detection:** Must detect if previous action succeeded before choosing next
- **Progress Detection requires Circuit Breaker:** Must escalate when no progress is detected
- **Graceful Shutdown is independent:** Can be implemented at any time
- **Logging is independent:** Can be implemented at any time

## MVP Definition

### Launch With (v1)

Minimum viable product — what's needed to run a milestone autonomously.

- [ ] Main execution loop — `while` loop calling `claude -p`
- [ ] Prompt construction — reads STATE.md, tells Claude what to do
- [ ] State diffing — compares STATE.md before/after for progress
- [ ] Circuit breaker — stops after N iterations with no progress
- [ ] Milestone completion detection — stops when done
- [ ] Per-iteration logging — debug after the fact
- [ ] Graceful shutdown — Ctrl+C safe
- [ ] CLI interface — `gsd-loop [--max-iterations N]`

### Add After Validation (v1.x)

Features to add once core is working.

- [ ] Configurable cooldown between iterations — when rate limits are a concern
- [ ] Verbose mode — more detailed progress output
- [ ] Dry-run mode — show what action would be taken without executing

### Future Consideration (v2+)

Features to defer until the loop pattern is proven.

- [ ] Tmux integration — if users want monitoring
- [ ] Notification on completion — email/webhook when milestone finishes
- [ ] Multi-milestone support — loop across milestones

## Feature Prioritization Matrix

| Feature | User Value | Implementation Cost | Priority |
|---------|------------|---------------------|----------|
| Main execution loop | HIGH | LOW | P1 |
| State-based action routing | HIGH | MEDIUM | P1 |
| Progress detection (state diffing) | HIGH | LOW | P1 |
| Circuit breaker | HIGH | MEDIUM | P1 |
| Milestone completion detection | HIGH | LOW | P1 |
| Logging | MEDIUM | LOW | P1 |
| Graceful shutdown | MEDIUM | LOW | P1 |
| CLI interface | MEDIUM | LOW | P1 |
| Cooldown between iterations | LOW | LOW | P2 |
| Verbose mode | LOW | LOW | P2 |
| Dry-run mode | LOW | LOW | P3 |

## Competitor Feature Analysis

| Feature | Ralph | GSD Loop (Our Approach) |
|---------|-------|------------------------|
| Loop orchestration | 1800-line bash with 7 lib files | ~200-400 line single script |
| State management | Custom `.ralph/` dir with 10+ state files | Existing `.planning/STATE.md` |
| Context between loops | --resume (session continuity) | Full reset (state files as memory) |
| Exit detection | RALPH_STATUS blocks + heuristic pattern matching | STATE.md diffing (simpler, more reliable) |
| Circuit breaker | Full closed/open/half-open with auto-recovery | Simplified: counter-based with configurable threshold |
| Action routing | Generic "keep working on PROMPT.md" | Semantic: knows plan/execute/verify lifecycle |
| Configuration | .ralphrc per-project + CLI flags | CLI flags only (zero config) |
| Testing | 484 bats tests | Proportional to scope (~20-30 tests) |
| Dependencies | bash + jq (optional) + stdbuf (optional) | bash + coreutils only |

## Sources

- Ralph implementation analysis: `/Users/tucker/src/github.com/frankbria/ralph-claude-code/`
- GSD architecture: `/Users/tucker/src/github.com/gsd-build/get-shit-done/.planning/codebase/ARCHITECTURE.md`
- GSD state management: `.planning/STATE.md` format from `gsd-tools.js`
- Claude Code CLI: `-p` flag for non-interactive mode

---
*Feature research for: autonomous AI execution loops*
*Researched: 2026-02-10*
