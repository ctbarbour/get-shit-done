# Phase 1: Core Loop + State Integration - Research

**Researched:** 2026-02-10
**Domain:** Bash loop orchestration, STATE.md parsing, Claude CLI integration
**Confidence:** HIGH

## Summary

Phase 1 implements a bash loop that wraps `claude -p` (non-interactive prompt mode) to execute one GSD action per iteration. The loop reads `.planning/STATE.md` to determine current phase and status, routes to the appropriate action (plan/execute/verify), constructs action-specific prompts, invokes Claude, and validates progress. This is a proven pattern from the ralph-claude-code project, adapted for GSD's existing state management architecture.

**Core insight:** GSD already maintains rich project state in `.planning/` that's designed for fresh Claude instances. The loop becomes a simple orchestrator: read state → determine action → invoke Claude → check output → repeat.

**Primary recommendation:** Start with minimal viable loop (STATE.md parsing + action routing + claude invocation), validate against one full action cycle, then iterate. Avoid over-engineering v1 with features that can be added in Phase 2/3.

## Standard Stack

### Core Technologies

| Technology | Version | Purpose | Why Standard |
|------------|---------|---------|--------------|
| Bash | 4.0+ | Loop orchestration, state parsing | Universal on macOS/Linux, zero dependencies |
| `claude -p` | Claude Code CLI | Non-interactive prompt execution | Official CLI, proven in production |
| gsd-tools.js | Existing | State operations, config parsing | Already handles all STATE.md CRUD |
| grep/sed/awk | POSIX | Text processing for STATE.md | Built-in, reliable, fast |

### Supporting Utilities

| Utility | Purpose | When to Use |
|---------|---------|-------------|
| `shasum` | File hashing for progress detection | Phase 2 (circuit breaker) |
| `jq` | JSON parsing for gsd-tools output | Not needed - gsd-tools outputs shell-friendly formats |
| `cat`/`head`/`tail` | File content extraction | Reading STATE.md, capturing output |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Bash | Python/Node.js | Adds runtime dependency, heavier, but more maintainable for complex logic |
| `claude -p` | `claude --resume` | Resume accumulates stale context - conflicts with design goal |
| grep/sed | jq for JSON parsing | Not needed - STATE.md is markdown, not JSON |

**No installation needed** - all tools are system built-ins.

## Architecture Patterns

### Recommended Script Structure

```
bin/
├── gsd-loop.sh              # Main loop script (Phase 1)
└── lib/
    ├── state-parser.sh      # STATE.md parsing functions
    ├── prompt-builder.sh    # Action-specific prompt construction
    └── circuit-breaker.sh   # Stagnation detection (Phase 2)
```

### Pattern 1: State-Driven Iteration

**What:** Loop iteration driven entirely by STATE.md content - no internal loop state
**When to use:** Always - ensures idempotent, resumable execution

**Example:**
```bash
while true; do
    # Read state (fresh each iteration)
    PHASE=$(grep "^Phase:" .planning/STATE.md | head -1 | awk '{print $2}')
    STATUS=$(grep "^Status:" .planning/STATE.md | head -1 | cut -d: -f2 | xargs)

    # Determine action
    case "$STATUS" in
        "Ready to plan") ACTION="plan" ;;
        "Ready to execute") ACTION="execute" ;;
        "Ready to verify") ACTION="verify" ;;
        *) echo "Unknown status: $STATUS"; exit 1 ;;
    esac

    # Build prompt and invoke Claude
    PROMPT=$(build_prompt "$ACTION" "$PHASE")
    claude -p "$PROMPT"

    # Check for completion
    if grep -q "Status: Milestone complete" .planning/STATE.md; then
        echo "Milestone complete!"
        exit 0
    fi
done
```

### Pattern 2: Prompt Construction

**What:** Different prompt templates for different actions, referencing existing workflow files
**When to use:** Each action type (plan/execute/verify) needs different context

**Example:**
```bash
build_prompt() {
    local action=$1
    local phase=$2

    case "$action" in
        plan)
            cat <<EOF
Read ~/.claude/get-shit-done/workflows/plan-phase.md for instructions.

Then run: /gsd:plan-phase ${phase}

Load context, spawn researcher if needed, create PLAN.md files, return when complete.
EOF
            ;;
        execute)
            cat <<EOF
Read ~/.claude/get-shit-done/workflows/execute-phase.md for instructions.

Then run: /gsd:execute-phase ${phase}

Load context, spawn executors, handle checkpoints, verify, return when complete.
EOF
            ;;
        verify)
            cat <<EOF
Read ~/.claude/get-shit-done/workflows/verify-phase.md for instructions.

Then run: /gsd:verify-phase ${phase}

Check goal achievement, create VERIFICATION.md, return when complete.
EOF
            ;;
    esac
}
```

### Pattern 3: GSD Tools Integration

**What:** Use gsd-tools.js for all state operations instead of manual parsing
**When to use:** Whenever reading or writing STATE.md, ROADMAP.md, or config.json

**Example:**
```bash
# Load project state
INIT=$(node ~/.claude/get-shit-done/bin/gsd-tools.js init phase-op "current")
PHASE=$(echo "$INIT" | grep -o '"phase_number":[^,}]*' | cut -d: -f2 | tr -d ' "')

# Get phase info
PHASE_INFO=$(node ~/.claude/get-shit-done/bin/gsd-tools.js roadmap get-phase "$PHASE")
PHASE_GOAL=$(echo "$PHASE_INFO" | grep -o '"goal":"[^"]*"' | cut -d: -f2 | tr -d '"')

# Validate phase exists
if ! echo "$PHASE_INFO" | grep -q '"found":true'; then
    echo "Phase $PHASE not found in roadmap"
    exit 1
fi
```

### Anti-Patterns to Avoid

- **Manual STATE.md editing:** Always use gsd-tools.js - handles frontmatter, validation, atomic writes
- **Parsing JSON with grep/sed:** gsd-tools can output shell-friendly format; use it
- **Stateful loop variables:** State lives in STATE.md, not bash variables - enables clean resume
- **Assuming Claude output format:** Parse files Claude creates (PLAN.md, SUMMARY.md), don't parse stdout
- **Complex prompt engineering:** Reference existing workflow files - they already have instructions

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| STATE.md parsing | Custom parser | gsd-tools.js state commands | Already handles edge cases, validation, atomic writes |
| Phase directory lookup | find + grep | gsd-tools.js find-phase | Handles decimal phases, slug matching, validation |
| Progress detection | diff STATE.md | File hashing (shasum) | Reliable, works with binary files, Phase 2 feature |
| Prompt construction | String concatenation | Heredoc with @ refs | Readable, maintainable, follows GSD patterns |
| Config loading | Read config.json | gsd-tools.js state load | Handles defaults, nested values, validation |

**Key insight:** gsd-tools.js already abstracts 90% of what the loop needs. Don't duplicate logic.

## Common Pitfalls

### Pitfall 1: STATE.md Parsing Race Conditions

**What goes wrong:** Loop reads STATE.md while Claude is writing to it, gets partial/corrupted state
**Why it happens:** No file locking on concurrent reads/writes
**How to avoid:** Read STATE.md BEFORE invoking Claude, cache values, don't re-read during Claude execution
**Warning signs:** Intermittent "invalid phase" errors, STATE.md with truncated content

### Pitfall 2: Infinite Loops on Failure

**What goes wrong:** Claude fails but STATE.md doesn't change, loop repeats forever burning tokens
**Why it happens:** No stagnation detection (that's Phase 2), but still need basic exit conditions
**How to avoid:** Phase 1 should exit on error codes, log failures. Full circuit breaker is Phase 2.
**Warning signs:** Loop runs 20+ iterations with no STATE.md changes

### Pitfall 3: Assuming GSD Commands Work in `-p` Mode

**What goes wrong:** Commands like `/gsd:plan-phase` may not work identically in non-interactive mode
**Why it happens:** Interactive commands assume human feedback loops, may pause for input
**How to avoid:** Test each action type in `-p` mode first. If commands don't work, read workflow files directly and invoke gsd-tools.js programmatically
**Warning signs:** Claude returns immediately with "waiting for input" or similar

### Pitfall 4: Prompt Context Bloat

**What goes wrong:** Constructing massive prompts with all context inlined
**Why it happens:** Trying to avoid Claude reading files
**How to avoid:** Use @ references to workflow files, let Claude read what it needs. Keep prompt < 200 lines
**Warning signs:** Prompts > 1000 lines, context budget errors

### Pitfall 5: Not Validating Prerequisites

**What goes wrong:** Loop starts but .planning/ doesn't exist or is malformed
**Why it happens:** Assuming GSD project is initialized
**How to avoid:** Check .planning/STATE.md exists before loop starts (CLI-03 requirement)
**Warning signs:** Errors on first iteration about missing files

## Code Examples

Verified patterns from existing GSD implementation:

### Reading STATE.md via gsd-tools

```bash
# Get complete state snapshot
STATE_SNAP=$(node ~/.claude/get-shit-done/bin/gsd-tools.js state-snapshot)

# Extract specific fields (shell-friendly output)
CURRENT_PHASE=$(echo "$STATE_SNAP" | grep '"current_phase"' | cut -d: -f2 | tr -d ' ",')
PLAN_COUNT=$(echo "$STATE_SNAP" | grep '"plan_count"' | cut -d: -f2 | tr -d ' ",')

# Check if planning exists
if ! node ~/.claude/get-shit-done/bin/gsd-tools.js verify-path-exists .planning/STATE.md; then
    echo "Error: .planning/STATE.md not found. Run /gsd:new-project first."
    exit 1
fi
```

### Invoking Claude in Non-Interactive Mode

```bash
# Basic invocation
claude -p "Read workflow.md and execute the task"

# With output capture
OUTPUT=$(claude -p "Read workflow.md and execute the task" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -ne 0 ]; then
    echo "Claude failed with exit code $EXIT_CODE"
    echo "Output: $OUTPUT"
    exit 1
fi
```

### Determining Next Action from STATE.md

```bash
# Read current position
PHASE=$(grep "^Phase:" .planning/STATE.md | head -1 | awk '{print $2}' | cut -d' ' -f1)
STATUS=$(grep "^Status:" .planning/STATE.md | head -1 | cut -d: -f2- | xargs)

# Route to action
case "$STATUS" in
    "Ready to plan")
        ACTION="plan"
        COMMAND="/gsd:plan-phase $PHASE"
        ;;
    "Ready to execute" | "Planned")
        ACTION="execute"
        COMMAND="/gsd:execute-phase $PHASE"
        ;;
    "Ready to verify" | "Executed")
        ACTION="verify"
        COMMAND="/gsd:verify-phase $PHASE"
        ;;
    "Milestone complete")
        echo "Milestone complete!"
        exit 0
        ;;
    *)
        echo "Unknown status: $STATUS"
        exit 1
        ;;
esac
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| `claude --resume` | `claude -p` with fresh context | 2024 (Ralph pattern) | Prevents stale context, enables true autonomy |
| Inline prompts | @ reference to workflow files | 2025 (GSD design) | Keeps prompts maintainable, enables reuse |
| Manual state tracking | STATE.md as source of truth | 2025 (GSD design) | Enables resume, multiple tools can read state |
| jq for everything | Shell built-ins where possible | 2026 (zero-dep trend) | Reduces dependencies, faster startup |

**Deprecated/outdated:**
- Session resumption via `--resume`: Accumulates context, causes drift over long sessions
- Interactive loops: Require human monitoring, defeat autonomous goal
- Task tracking in separate database: STATE.md already tracks everything

## Ralph Loop Reference

The ralph-claude-code project (`~/src/github.com/frankbria/ralph-claude-code`) provides a proven implementation of this pattern.

### Key Files to Study

| File | Lines | What to Learn |
|------|-------|---------------|
| `ralph_loop.sh` | 1793 | Main loop structure, state management, exit detection |
| `lib/circuit_breaker.sh` | ~300 | Stagnation detection, three-state pattern (closed/half-open/open) |
| `lib/response_analyzer.sh` | ~400 | Exit signal detection from Claude output |
| `lib/date_utils.sh` | ~100 | Cross-platform timestamp handling |

### Applicable Patterns from Ralph

1. **State File Architecture**
   - `.ralph/status.json` tracks loop state (similar to our STATE.md)
   - `.ralph/progress.json` tracks metrics (we have this in STATE.md)
   - Per-iteration log files in `.ralph/logs/`

2. **Circuit Breaker States**
   - CLOSED: Normal operation, progress detected
   - HALF_OPEN: Monitoring mode, checking for recovery
   - OPEN: Failure detected, execution halted
   - We should adopt this for Phase 2

3. **Progress Detection**
   - Hashes files before/after Claude invocation
   - Detects "no progress" after N iterations
   - We can use this pattern with STATE.md hash

4. **Configuration**
   - `.ralphrc` file for user preferences
   - Environment variable overrides
   - We already have `.planning/config.json` - use it

### What NOT to Copy from Ralph

- **Tmux integration**: Over-engineering for v1, adds complexity
- **Rate limiting**: Claude Code handles its own rate limits
- **Live streaming output**: Not needed for non-interactive mode
- **Session resumption logic**: Ralph uses `--continue`, we use `-p` (fresh context)
- **JSON parsing for Claude output**: We parse files Claude creates, not stdout

## GSD-Specific Considerations

### Existing GSD Workflows Already Handle Everything

The loop doesn't need to know HOW to plan, execute, or verify. Workflows already exist:

- `~/.claude/get-shit-done/workflows/plan-phase.md` - Complete planning orchestration
- `~/.claude/get-shit-done/workflows/execute-phase.md` - Complete execution orchestration
- `~/.claude/get-shit-done/workflows/verify-phase.md` - Complete verification orchestration

**Loop's job:** Determine which workflow to invoke, construct minimal prompt, let Claude read workflow

### GSD Commands in `-p` Mode

**CRITICAL UNKNOWN:** Do `/gsd:*` commands work in non-interactive mode?

**Test needed:**
```bash
claude -p "/gsd:plan-phase 1"
```

**If YES:** Loop can invoke commands directly
**If NO:** Loop must read workflow files and invoke gsd-tools.js programmatically

**Mitigation:** Even if commands work, direct workflow invocation is more predictable:
```bash
claude -p "Read ~/.claude/get-shit-done/workflows/plan-phase.md and follow its instructions to plan phase 1"
```

### STATE.md as Loop State

STATE.md already tracks:
- Current phase number
- Phase status (ready to plan / planned / executed / verified)
- Plan counter
- Last activity timestamp
- Decisions, blockers, todos

**What the loop needs:**
- Phase number → extract with: `grep "^Phase:" .planning/STATE.md`
- Status → extract with: `grep "^Status:" .planning/STATE.md`
- Milestone complete → detect with: `grep -q "Progress: \[█*\] 100%" .planning/STATE.md`

**No loop-specific state needed** - everything is in STATE.md already.

### GSD Tools CLI Surface Area

gsd-tools.js provides everything the loop needs:

| Operation | Command | Returns |
|-----------|---------|---------|
| Load state | `state-snapshot` | JSON with all STATE.md fields |
| Get phase info | `roadmap get-phase N` | JSON with phase details |
| Validate path | `verify-path-exists PATH` | Exit code 0/1 |
| Init workflow | `init plan-phase N` | JSON with all workflow context |

**No bash parsing gymnastics needed** - gsd-tools handles it.

## Testing Strategy

### Phase 1 Testing Checklist

- [ ] Script reads STATE.md correctly (multiple phase numbers, statuses)
- [ ] Script routes to correct action based on status
- [ ] Script constructs valid prompts for each action type
- [ ] Script invokes `claude -p` and captures exit code
- [ ] Script detects when STATE.md doesn't exist
- [ ] One full cycle completes: plan phase 1 → creates PLAN.md
- [ ] Script exits cleanly on error
- [ ] Script exits cleanly on milestone completion

### Manual Testing Protocol

1. **Initialize test project:**
   ```bash
   mkdir /tmp/gsd-loop-test && cd /tmp/gsd-loop-test
   claude
   /gsd:new-project "Test Loop" "Testing the GSD loop"
   ```

2. **Run loop for one iteration:**
   ```bash
   ./bin/gsd-loop.sh --max-iterations 1
   ```

3. **Verify outputs:**
   - STATE.md updated with phase status change
   - Appropriate files created (PLAN.md or SUMMARY.md or VERIFICATION.md)
   - Exit code is 0

4. **Test error handling:**
   - Remove .planning/STATE.md, verify script exits with error
   - Manually set invalid status in STATE.md, verify script exits with error

## Open Questions

1. **Do GSD commands work in `-p` mode?**
   - What we know: Commands are defined in `commands/gsd/*.md` with frontmatter
   - What's unclear: If `/gsd:plan-phase` works in non-interactive prompt mode
   - Recommendation: Test early. If not, use workflow files directly.

2. **How does Claude handle long-running operations in `-p` mode?**
   - What we know: Execute-phase can spawn multiple agents, takes 10+ minutes
   - What's unclear: Does `-p` mode timeout? Do agents work?
   - Recommendation: Test with one full execute-phase cycle before building loop

3. **Should loop log Claude output to file?**
   - What we know: Ralph logs every iteration to `.ralph/logs/{timestamp}.log`
   - What's unclear: Is this needed for v1 or can wait for Phase 3?
   - Recommendation: Phase 1 can skip logging (just stdout), Phase 3 adds it

4. **How to detect "milestone complete" reliably?**
   - What we know: STATE.md has `Progress: [░░░█] N%` bar
   - What's unclear: Best marker (100% progress? specific status? ROADMAP all checked?)
   - Recommendation: Check multiple signals: progress=100% AND all phases in ROADMAP marked complete

## Sources

### Primary (HIGH confidence)

- GSD codebase analysis (2026-02-10): Workflows, gsd-tools.js, STATE.md schema
- Ralph-claude-code project: `~/src/github.com/frankbria/ralph-claude-code` (1793-line reference implementation)
- Claude Code CLI: Existing `-p` flag behavior, agent spawning via Task()
- POSIX bash: grep, sed, awk, shasum built-ins

### Secondary (MEDIUM confidence)

- GSD workflow files: plan-phase.md, execute-phase.md, verify-phase.md (complete instructions)
- gsd-tools.js source: First 200 lines reviewed, command help, MODEL_PROFILES table
- Circuit breaker pattern: lib/circuit_breaker.sh from Ralph (150 lines reviewed)

### Tertiary (LOW confidence - requires validation)

- GSD commands in `-p` mode: Not tested yet, assumption based on workflow file references
- Long-running operations in `-p`: Not validated with multi-agent execution
- State file locking: Assumed no locking based on gsd-tools.js implementation

## Metadata

**Confidence breakdown:**
- Bash loop architecture: HIGH - Standard pattern, proven by Ralph
- STATE.md parsing: HIGH - gsd-tools.js handles it, tested
- Prompt construction: HIGH - Workflow files are reference material
- Claude `-p` integration: MEDIUM - Not fully tested with GSD commands
- Exit conditions: HIGH - STATE.md schema is well-defined

**Research date:** 2026-02-10
**Valid until:** 2026-03-15 (30 days - stable domain)
