# Phase 2: Circuit Breaker + Safety - Research

**Researched:** 2026-02-10
**Domain:** Bash circuit breaker pattern, stagnation detection, signal handling, safe iteration limits
**Confidence:** HIGH

## Summary

Phase 2 implements safety rails for the GSD loop: circuit breaker to detect stagnation, iteration limits to prevent runaway execution, and graceful signal handling to prevent corrupted state. The core pattern comes from the Ralph project's proven implementation, which uses a three-state circuit breaker (CLOSED → HALF_OPEN → OPEN) to detect when Claude stops making progress. State change detection uses file hashing (md5/md5sum) to compare STATE.md before/after each iteration. Signal trapping (SIGINT/SIGTERM) ensures cleanup happens before exit. All components must work on bash 3.2 (macOS default) while avoiding bash 4+ features like associative arrays.

**Core insight:** The Ralph circuit breaker pattern is production-proven with 19KB of implementation details. We can adapt its core concepts (no-progress threshold, state file hashing, three-state transitions) while keeping GSD's simpler architecture (STATE.md instead of multiple JSON files).

**Primary recommendation:** Implement minimal circuit breaker first (hash STATE.md, count no-progress iterations, halt after 3), validate stagnation detection works, then add completion detection and signal handling. Avoid over-engineering v1 with features that can be refined in Phase 3.

## Standard Stack

### Core Technologies

| Technology | Version | Purpose | Why Standard |
|------------|---------|---------|--------------|
| Bash | 3.2+ | Circuit breaker logic, signal handling | Bash 3.2 is macOS default, ensures broadest compatibility |
| md5/md5sum | System built-in | File hashing for progress detection | Universal on macOS (md5) and Linux (md5sum), zero dependencies |
| trap | POSIX built-in | Signal interception (SIGINT/SIGTERM) | Standard bash mechanism for cleanup on exit |
| Exit codes | POSIX convention | Communicate termination reason to caller | Standard: 0=success, 1=error, 2=max-iterations, 130=SIGINT |

### Supporting Utilities

| Utility | Purpose | When to Use |
|---------|---------|-------------|
| `date +%s` | Timestamp generation for logging | Every iteration, signal handler |
| `grep`/`awk` | Text processing for state analysis | Parsing STATE.md, extracting fields |
| Global variables | Circuit breaker state tracking | Store hash, iteration count, no-progress counter |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| md5/md5sum | shasum, sha256 | More secure but slower, overkill for change detection |
| Global variables | External state file (.circuit_breaker_state) | More robust for multi-process but unnecessary for single-loop |
| Three-state circuit breaker | Simple counter only | Less nuanced, misses recovery opportunities |
| Bash 3.2 compatibility | Require bash 4+ | Adds installation requirement, breaks macOS default |

**No installation needed** - all tools are system built-ins on both macOS and Linux.

## Architecture Patterns

### Recommended Script Structure

```
bin/
├── gsd-loop.sh              # Main loop script (Phase 1 + Phase 2)
└── lib/
    ├── state-parser.sh      # STATE.md parsing (includes get_state_hash)
    ├── prompt-builder.sh    # Action-specific prompts
    └── circuit-breaker.sh   # Optional: Circuit breaker logic (Phase 2)
```

**Note:** Circuit breaker can be integrated directly into gsd-loop.sh or extracted to lib/circuit-breaker.sh. Recommend inline for v1 (simpler), extract if code exceeds 50 lines.

### Pattern 1: State Hash Comparison for Progress Detection

**What:** Hash STATE.md before and after Claude invocation, compare to detect changes
**When to use:** Every iteration, immediately before/after claude -p call
**Bash 3.2 compatible:** Yes

**Example:**
```bash
# ALREADY IMPLEMENTED in state-parser.sh:
get_state_hash() {
    local state_file="${1:-.planning/STATE.md}"
    if [ ! -f "$state_file" ]; then
        echo "[ERROR] STATE.md not found" >&2
        return 1
    fi

    # Cross-platform: macOS has 'md5', Linux has 'md5sum'
    if command -v md5 >/dev/null 2>&1; then
        md5 -q "$state_file"      # macOS: md5 -q (quiet, hash only)
    elif command -v md5sum >/dev/null 2>&1; then
        md5sum "$state_file" | awk '{print $1}'  # Linux: extract hash
    else
        echo "[ERROR] Neither md5 nor md5sum found" >&2
        return 1
    fi
}

# Usage in loop:
hash_before=$(get_state_hash)
claude -p "$prompt"
hash_after=$(get_state_hash)

if [ "$hash_before" = "$hash_after" ]; then
    consecutive_no_progress=$((consecutive_no_progress + 1))
else
    consecutive_no_progress=0
fi
```

**Source:** Existing implementation in `/bin/lib/state-parser.sh` lines 116-139

### Pattern 2: Three-State Circuit Breaker

**What:** Closed (normal) → Half-Open (monitoring) → Open (halted) state transitions
**When to use:** When need nuanced stagnation detection with recovery opportunity
**Bash 3.2 compatible:** Yes (use variables, not associative arrays)

**Example from Ralph:**
```bash
# Circuit breaker states (variables, not enums - bash 3.2 compatible)
CB_STATE_CLOSED="CLOSED"        # Normal operation
CB_STATE_HALF_OPEN="HALF_OPEN"  # Monitoring mode (2 no-progress)
CB_STATE_OPEN="OPEN"            # Halted (3+ no-progress)

# Thresholds
CB_NO_PROGRESS_THRESHOLD=3      # Open after 3 consecutive no-progress

current_state="$CB_STATE_CLOSED"
consecutive_no_progress=0

# State transition logic:
case "$current_state" in
    "$CB_STATE_CLOSED")
        if [ $consecutive_no_progress -ge 2 ]; then
            current_state="$CB_STATE_HALF_OPEN"
            log "⚠️  Monitoring: $consecutive_no_progress loops without progress"
        fi
        ;;
    "$CB_STATE_HALF_OPEN")
        if [ $consecutive_no_progress -ge $CB_NO_PROGRESS_THRESHOLD ]; then
            current_state="$CB_STATE_OPEN"
            log "🚨 Circuit breaker opened after $consecutive_no_progress loops"
            exit 1
        elif [ "$hash_before" != "$hash_after" ]; then
            current_state="$CB_STATE_CLOSED"
            log "✅ Progress detected, circuit recovered"
        fi
        ;;
    "$CB_STATE_OPEN")
        log "🚨 Execution halted by circuit breaker"
        exit 1
        ;;
esac
```

**Source:** Adapted from Ralph's `/lib/circuit_breaker.sh` (lines 10-12, 242-274)

### Pattern 3: Signal Trapping for Graceful Shutdown

**What:** Trap SIGINT/SIGTERM and run cleanup function before exit
**When to use:** Always - prevents corrupted state files on Ctrl+C
**Bash 3.2 compatible:** Yes

**Example:**
```bash
# Cleanup function runs on any exit
cleanup() {
    echo ""
    log "Loop interrupted by signal"
    log "=== GSD Loop Summary ==="
    log "Iterations completed: $iteration"
    log "Exit reason: interrupted"
    if [ -n "${GSD_PHASE_NUMBER:-}" ]; then
        log "Final state: Phase $GSD_PHASE_NUMBER, Status: ${GSD_STATUS:-unknown}"
    fi
    # Exit with standard SIGINT code
    exit 130
}

# Trap both SIGINT (Ctrl+C) and SIGTERM (kill)
trap cleanup SIGINT SIGTERM

# Trap EXIT for cleanup on any exit reason (optional, broader)
# trap cleanup EXIT
```

**Best practice:** Use EXIT trap for general cleanup, SIGINT/SIGTERM for user-initiated interruption. GSD loop already implements this pattern (gsd-loop.sh lines 32-43, 112).

**Sources:**
- [Bash Signal Handling Best Practices](https://www.baeldung.com/linux/bash-signal-handling)
- [Using the trap builtin for graceful event handling](https://www.shellscript.sh/trap.html)
- [Signal Trapping in Bash: Secure Exit and Cleanup](https://medium.com/@agarwaldaksh18/%EF%B8%8F-day-65-signal-trapping-in-bash-secure-exit-and-cleanup-dcf77fff07eb)

### Pattern 4: Exit Code Conventions

**What:** Return different exit codes for different termination reasons
**When to use:** Always - enables caller to distinguish success/failure types
**Standard convention:** 0=success, 1=error, 2+=specific failures, 128+N=signal N

**Example:**
```bash
# Exit codes (POSIX convention)
EXIT_SUCCESS=0              # Milestone complete
EXIT_ERROR=1                # General error (parse failure, etc.)
EXIT_MAX_ITERATIONS=2       # Hit iteration limit
EXIT_CIRCUIT_BREAKER=3      # Circuit breaker opened
EXIT_SIGINT=130             # SIGINT (128 + 2)
EXIT_SIGTERM=143            # SIGTERM (128 + 15)

# Usage:
case "$exit_reason" in
    milestone_complete)
        exit $EXIT_SUCCESS
        ;;
    state_parse_error|empty_prompt)
        exit $EXIT_ERROR
        ;;
    max_iterations)
        exit $EXIT_MAX_ITERATIONS
        ;;
    circuit_breaker)
        exit $EXIT_CIRCUIT_BREAKER
        ;;
esac
```

**GSD loop already implements this** (gsd-loop.sh lines 240-259) with codes: 0 (success), 1 (error), 2 (max iterations), 130 (SIGINT).

**Sources:**
- [Standard Exit Status Codes in Linux](https://www.baeldung.com/linux/status-codes)
- [Exit Code 130 and SIGINT](https://tmuxai.dev/exit-code/exit-code-130/)
- [Bash Exit Codes Explained](https://devops.aibit.im/article/bash-exit-codes-explained)

### Pattern 5: Iteration Limit Enforcement

**What:** Hard cap on loop iterations (default 50) to prevent infinite execution
**When to use:** Always - backstop for circuit breaker failures
**Bash 3.2 compatible:** Yes

**Example:**
```bash
MAX_ITERATIONS=50
iteration=0

while [ "$iteration" -lt "$MAX_ITERATIONS" ]; do
    iteration=$((iteration + 1))
    log "Iteration $iteration of $MAX_ITERATIONS"

    # ... loop body ...

    # Check if limit reached
    if [ "$iteration" -eq "$MAX_ITERATIONS" ]; then
        log "WARNING: Reached maximum iteration limit ($MAX_ITERATIONS)"
        exit_reason="max_iterations"
        break
    fi
done
```

**Already implemented** in gsd-loop.sh (lines 15, 159-230).

### Anti-Patterns to Avoid

- **Using associative arrays:** Bash 3.2 doesn't support `declare -A`. Use regular variables or indexed arrays.
- **Ignoring signal exit codes:** Always exit 130 for SIGINT, 143 for SIGTERM. Caller may depend on these.
- **Hashing entire .planning/ directory:** Too slow, state changes only in STATE.md. Hash one file.
- **No-progress threshold too low:** 1 iteration can be normal (Claude thinking). Minimum 3.
- **Trapping SIGKILL:** Cannot be caught. Only trap SIGINT/SIGTERM.
- **Not resetting no-progress counter:** If progress detected, reset counter to 0 (enables recovery).

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Cross-platform md5 | Custom hash function | get_state_hash() in state-parser.sh | Already handles macOS/Linux differences |
| Signal handling | Raw trap commands inline | cleanup() function + trap | Reusable, testable, maintainable |
| Circuit breaker state | Complex JSON file | Bash variables in loop | Simpler, single-process, no file corruption risk |
| Exit code mapping | Magic numbers | Named constants (EXIT_SUCCESS=0, etc.) | Self-documenting, prevents mistakes |
| Timestamp formatting | date parsing gymnastics | `date '+%H:%M:%S'` for logs | Built-in, fast, portable |

**Key insight:** Bash built-ins and existing state-parser.sh functions solve 90% of requirements. Don't duplicate logic or add dependencies.

## Common Pitfalls

### Pitfall 1: Bash 3.2 Incompatibilities (macOS Default)

**What goes wrong:** Using bash 4+ features (associative arrays, `declare -A`) breaks on macOS default bash
**Why it happens:** Developers test on Linux (bash 4+) and assume macOS has same version
**How to avoid:**
  - Never use `declare -A` (associative arrays)
  - Test on macOS bash 3.2.57 before committing
  - Use regular variables or indexed arrays for state
**Warning signs:** Script works on Linux but fails on macOS with "invalid option" error
**Validation:** Run `bash --version` on macOS - should see 3.2.x

**Source:** [macOS bash 3.2 compatibility with associative arrays](https://dipeshmajumdar.medium.com/associative-array-error-on-macos-for-bash-declare-a-invalid-option-16466534e145)

### Pitfall 2: Platform-Specific md5 Command Output

**What goes wrong:** `md5` (macOS) and `md5sum` (Linux) have different output formats
**Why it happens:** macOS includes filename by default, Linux doesn't (without -q flag mix-up)
**How to avoid:** Use abstraction in get_state_hash() that normalizes both (already done in state-parser.sh)
**Warning signs:** Hash comparison fails on one platform but works on other
**Prevention:** Always use `md5 -q` on macOS, `md5sum | awk '{print $1}'` on Linux

**Example of the problem:**
```bash
# macOS: MD5 (file.txt) = d41d8cd98f00b204e9800998ecf8427e
md5 file.txt

# Linux: d41d8cd98f00b204e9800998ecf8427e  file.txt
md5sum file.txt
```

**Source:** [Mac OS X: Replicating md5sum Output Format](https://raamdev.com/2010/mac-os-x-replicating-md5sum-output-format/)

### Pitfall 3: No-Progress Threshold Too Aggressive

**What goes wrong:** Circuit breaker trips on first no-progress iteration, blocking legitimate pauses
**Why it happens:** Setting threshold to 1 doesn't account for Claude "thinking" iterations
**How to avoid:** Minimum threshold of 3 (Ralph default), allow 2-iteration grace period
**Warning signs:** Circuit breaker opens frequently even when progress happens later
**Ralph evidence:** Uses 3 as default after production testing (CB_NO_PROGRESS_THRESHOLD=3)

**Pattern from Ralph:**
- CLOSED → HALF_OPEN after 2 no-progress (warning state)
- HALF_OPEN → OPEN after 3 total no-progress (halt)
- HALF_OPEN → CLOSED if progress detected (recovery)

**Source:** Ralph circuit_breaker.sh lines 21, 243-258

### Pitfall 4: Signal Handler Race Conditions

**What goes wrong:** Signal arrives during critical section (writing STATE.md), cleanup runs mid-write, file corrupted
**Why it happens:** Bash trap handlers interrupt code at any point
**How to avoid:** GSD loop reads STATE.md BEFORE invoking Claude, never reads during execution
**Warning signs:** Occasional STATE.md corruption after Ctrl+C
**Prevention:** Ensure Claude writes STATE.md atomically (gsd-tools.js already does this)

**Best practice:** Don't read/write shared state in signal handlers. Just set flag and exit.

### Pitfall 5: Not Detecting Milestone Completion

**What goes wrong:** Loop continues past milestone complete, burning tokens on no-op iterations
**Why it happens:** Only checking circuit breaker, not checking if work is actually done
**How to avoid:** Check `is_milestone_complete()` (progress=100%) on every iteration before circuit breaker
**Warning signs:** Loop runs 50 iterations even though phase 3 completed on iteration 20
**Implementation:** Already in gsd-loop.sh lines 175-187 (checks before circuit breaker)

## Code Examples

Verified patterns from existing GSD and Ralph implementations:

### Complete Circuit Breaker Integration

```bash
#!/usr/bin/env bash
# Minimal circuit breaker pattern for GSD loop (Phase 2)

# Circuit breaker configuration
CB_NO_PROGRESS_THRESHOLD=3
consecutive_no_progress=0

# Main loop
iteration=0
MAX_ITERATIONS=50

while [ "$iteration" -lt "$MAX_ITERATIONS" ]; do
    iteration=$((iteration + 1))

    # Parse state
    parse_state_file ".planning/STATE.md" || exit 1

    # Check for milestone completion FIRST
    if is_milestone_complete; then
        log "Milestone complete!"
        exit 0
    fi

    # Capture hash before execution
    hash_before=$(get_state_hash)

    # Build and execute prompt
    action=$(determine_action)
    prompt=$(build_prompt "$action")
    claude -p "$prompt"

    # Capture hash after execution
    hash_after=$(get_state_hash)

    # Circuit breaker: detect stagnation
    if [ "$hash_before" = "$hash_after" ]; then
        consecutive_no_progress=$((consecutive_no_progress + 1))
        log "No progress detected ($consecutive_no_progress/$CB_NO_PROGRESS_THRESHOLD)"

        if [ "$consecutive_no_progress" -ge "$CB_NO_PROGRESS_THRESHOLD" ]; then
            log "🚨 Circuit breaker: No progress for $consecutive_no_progress iterations"
            exit 3  # EXIT_CIRCUIT_BREAKER
        fi
    else
        log "Progress detected, resetting circuit breaker"
        consecutive_no_progress=0
    fi

    # Iteration limit check
    if [ "$iteration" -eq "$MAX_ITERATIONS" ]; then
        log "WARNING: Reached maximum iteration limit"
        exit 2  # EXIT_MAX_ITERATIONS
    fi

    sleep 5
done
```

**Source:** Adapted from gsd-loop.sh (Phase 1) and Ralph circuit_breaker.sh

### Cross-Platform Hash Abstraction (Already Implemented)

```bash
# From state-parser.sh lines 116-139
get_state_hash() {
    local state_file="${1:-.planning/STATE.md}"

    if [ ! -f "$state_file" ]; then
        echo "[ERROR] STATE.md not found at: $state_file" >&2
        return 1
    fi

    # Detect platform and use appropriate md5 command
    if command -v md5 >/dev/null 2>&1; then
        # macOS: Use -q flag for quiet (hash only) output
        md5 -q "$state_file"
    elif command -v md5sum >/dev/null 2>&1; then
        # Linux: Extract hash from "hash filename" output
        md5sum "$state_file" | awk '{print $1}'
    else
        echo "[ERROR] Neither md5 nor md5sum command found" >&2
        return 1
    fi

    return 0
}
```

**Already implemented**, no changes needed for Phase 2.

### Signal Handler with Cleanup (Already Implemented)

```bash
# From gsd-loop.sh lines 32-43
cleanup() {
    echo ""
    log "Loop interrupted by signal"
    log "=== GSD Loop Summary ==="
    log "Iterations completed: $iteration"
    log "Exit reason: interrupted"
    if [ -n "${GSD_PHASE_NUMBER:-}" ]; then
        log "Final state: Phase $GSD_PHASE_NUMBER, Status: ${GSD_STATUS:-unknown}"
    fi
    exit 130  # Standard SIGINT exit code
}

# Setup signal trap (line 112)
trap cleanup SIGINT SIGTERM
```

**Already implemented**, validates against SAFE-05 requirement.

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Simple iteration counter | Three-state circuit breaker | 2024 (Ralph) | Enables recovery, reduces false positives |
| Manual hash comparison | Abstracted get_state_hash() | 2026 (GSD Phase 1) | Cross-platform, DRY principle |
| Exit code 1 for everything | Semantic exit codes (0/1/2/3/130/143) | POSIX standard | Caller can distinguish termination reasons |
| No signal handling | trap + cleanup function | 2024+ (production bash) | Prevents corrupted state files |
| Static thresholds | Configurable via environment vars | 2024 (Ralph) | Project-specific tuning |

**Deprecated/outdated:**
- Single-state on/off circuit breaker: No recovery mechanism, too binary
- sha256 for file change detection: Overkill for simple equality check, md5 is faster
- Bash 4 associative arrays: Breaks macOS default bash, use regular variables
- Ignoring SIGTERM: Process managers (systemd, Docker) use SIGTERM, must handle it

## Ralph Circuit Breaker Deep Dive

The Ralph implementation provides a production-proven reference with 19KB of battle-tested code.

### What to Adopt from Ralph

| Feature | Lines in Ralph | GSD Adaptation | Why |
|---------|----------------|----------------|-----|
| Three-state pattern | 242-274 | Use CLOSED/HALF_OPEN/OPEN variables | Nuanced stagnation detection |
| No-progress threshold=3 | 21 | Use same default | Proven in production |
| Hash-based change detection | 210-228 | Already have get_state_hash() | File-agnostic, fast |
| State transition logging | 328-361 | Use log() with emoji | Clear user feedback |
| Configurable thresholds | 19-26 | Accept --no-progress-threshold flag | Project-specific tuning |

### What NOT to Adopt from Ralph

| Feature | Why Skip | GSD Alternative |
|---------|----------|-----------------|
| JSON state files (.circuit_breaker_state) | Over-engineering, adds jq dependency | Bash variables in loop |
| Cooldown/auto-reset (30min) | Autonomous loop doesn't pause for recovery | Halt immediately on open |
| Permission denial tracking | Claude Code doesn't expose tool permissions to stdout | Not applicable |
| Same-error threshold | GSD doesn't parse Claude errors (yet) | Future: Phase 3 |
| History file (.circuit_breaker_history) | Nice-to-have, not MVP | Future: Phase 3 logging |

### Ralph State Transitions (Reference)

```
CLOSED (normal operation)
  ├─> No progress detected (1-2 iterations): Stay CLOSED
  ├─> No progress detected (2 iterations): HALF_OPEN
  └─> Progress detected: Stay CLOSED, reset counter

HALF_OPEN (monitoring mode)
  ├─> Progress detected: CLOSED (recovery)
  ├─> No progress continues: Count towards threshold
  └─> Threshold reached (3 total): OPEN

OPEN (execution halted)
  ├─> Cooldown elapsed (30min): HALF_OPEN (Ralph only)
  └─> Auto-reset enabled: CLOSED on startup (Ralph only)
```

**GSD simplification:** Skip cooldown/auto-reset. OPEN = halt immediately. User restarts loop manually after fixing issue.

**Source:** Ralph circuit_breaker.sh lines 242-324

## Open Questions

1. **Should GSD adopt Ralph's three-state pattern or simplify to two-state?**
   - What we know: Three-state (CLOSED/HALF_OPEN/OPEN) enables recovery without false positives
   - What's unclear: Is the complexity worth it for v1, or start with simpler on/off?
   - Recommendation: Start with three-state (Ralph-proven), it's only ~20 lines of case logic

2. **What threshold for no-progress detection?**
   - What we know: Ralph uses 3 after production testing, GSD loop has 50 max iterations
   - What's unclear: Does GSD's workflow (plan/execute/verify) have longer "thinking" periods?
   - Recommendation: Start with 3 (conservative), make configurable via --no-progress-threshold flag

3. **Should circuit breaker be in gsd-loop.sh or lib/circuit-breaker.sh?**
   - What we know: Ralph extracts to separate file (464 lines), but has more features (cooldown, history)
   - What's unclear: Is extraction worth it for ~50 lines of GSD circuit breaker logic?
   - Recommendation: Inline for Phase 2 (simpler), extract to lib/ if exceeds 50 lines or needed elsewhere

4. **How to handle circuit breaker during long-running execute-phase?**
   - What we know: Execute-phase can spawn multiple agents, takes 10+ minutes
   - What's unclear: If STATE.md doesn't change for 3 iterations during valid multi-plan execution, false positive?
   - Recommendation: Hash STATE.md, not plan files. Execute-phase updates STATE.md on progress. Test with multi-plan phase.

5. **Should we track "same-error" threshold like Ralph?**
   - What we know: Ralph tracks consecutive errors (threshold=5) and opens circuit
   - What's unclear: Can GSD reliably detect errors from Claude output in -p mode?
   - Recommendation: Skip for Phase 2. Future: Phase 3 can add response analysis if needed.

## Sources

### Primary (HIGH confidence)

- Ralph circuit_breaker.sh implementation (19KB, production-tested): `/Users/tucker/src/github.com/frankbria/ralph-claude-code/lib/circuit_breaker.sh`
- Ralph main loop (1793 lines, signal handling, iteration limits): `/Users/tucker/src/github.com/frankbria/ralph-claude-code/ralph_loop.sh`
- GSD state-parser.sh (get_state_hash implementation): `/Users/tucker/src/github.com/gsd-build/get-shit-done/bin/lib/state-parser.sh`
- GSD gsd-loop.sh (signal handling, cleanup pattern): `/Users/tucker/src/github.com/gsd-build/get-shit-done/bin/gsd-loop.sh`
- GSD Phase 1 Research (loop patterns, testing): `.planning/phases/01-core-loop-state-integration/01-RESEARCH.md`

### Secondary (MEDIUM confidence)

- [Bash Signal Handling | Baeldung on Linux](https://www.baeldung.com/linux/bash-signal-handling)
- [Using the trap builtin for graceful event handling](https://www.shellscript.sh/trap.html)
- [Signal Trapping in Bash: Secure Exit and Cleanup](https://medium.com/@agarwaldaksh18/%EF%B8%8F-day-65-signal-trapping-in-bash-secure-exit-and-cleanup-dcf77fff07eb)
- [Standard Exit Status Codes in Linux | Baeldung](https://www.baeldung.com/linux/status-codes)
- [Exit Code 130 and SIGINT explained](https://tmuxai.dev/exit-code/exit-code-130/)
- [macOS bash 3.2 compatibility with associative arrays](https://dipeshmajumdar.medium.com/associative-array-error-on-macos-for-bash-declare-a-invalid-option-16466534e145)
- [Mac OS X: Replicating md5sum Output Format](https://raamdev.com/2010/mac-os-x-replicating-md5sum-output-format/)

### Tertiary (LOW confidence - requires validation)

- [Circuit Breaker Pattern - Azure Architecture](https://learn.microsoft.com/en-us/azure/architecture/patterns/circuit-breaker) - General pattern, not bash-specific
- [Circuit Breaker Pattern | Martin Fowler](https://martinfowler.com/bliki/CircuitBreaker.html) - Conceptual, not implementation

## Metadata

**Confidence breakdown:**
- Circuit breaker pattern: HIGH - Ralph's 19KB production implementation is reference
- Hash-based progress detection: HIGH - Already implemented in state-parser.sh, cross-platform tested
- Signal handling: HIGH - POSIX standard, well-documented, already implemented in gsd-loop.sh
- Bash 3.2 compatibility: HIGH - Verified bash version on macOS, documented limitations (no associative arrays)
- Exit code conventions: HIGH - POSIX standard, verified in multiple sources
- Three-state vs two-state: MEDIUM - Ralph proves three-state works, but GSD may not need recovery

**Research date:** 2026-02-10
**Valid until:** 2026-03-15 (30 days - stable domain, bash patterns don't change frequently)
