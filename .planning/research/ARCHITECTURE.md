# Architecture Patterns: Autonomous Execution Loop

**Domain:** Autonomous bash execution loop for GSD workflow automation
**Researched:** 2026-02-10

## Recommended Architecture

### High-Level Design

```
┌─────────────────────────────────────────────────────────────┐
│                     Loop Controller (Bash)                   │
│  ┌───────────────────────────────────────────────────────┐  │
│  │ 1. Read State → 2. Build Prompt → 3. Execute Claude   │  │
│  │ 4. Check Progress → 5. Circuit Breaker → 6. Loop/Exit │  │
│  └───────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────┘
                          ↓         ↑
                    ┌─────────────────────┐
                    │   State Manager     │
                    │   (gsd-tools.js)    │
                    └─────────────────────┘
                          ↓         ↑
                    ┌─────────────────────┐
                    │  .planning/ Files   │
                    │  (STATE.md, etc)    │
                    └─────────────────────┘
```

### Component Boundaries

| Component | Responsibility | Input | Output | Depends On |
|-----------|---------------|-------|--------|------------|
| **Loop Controller** | Main orchestration loop; reads state, invokes Claude, monitors progress | CLI args, .planning/STATE.md | Exit code, logs | State Manager, Claude CLI, Circuit Breaker |
| **State Manager** | Read/write STATE.md; atomic state updates | Commands from loop (via gsd-tools.js) | JSON state data | .planning/STATE.md |
| **Prompt Builder** | Translate STATE.md → Claude prompt | STATE.md context, workflow name | Prompt text | GSD workflows (commands/gsd/*.md) |
| **Progress Detector** | Compare STATE.md before/after execution | Pre/post STATE snapshots | Progress boolean + metrics | State Manager |
| **Circuit Breaker** | Detect stagnation; halt on repeated failures | Loop history, progress metrics | OPEN/CLOSED/HALF_OPEN state | Progress Detector |
| **Session Manager** | Maintain Claude session continuity | Session ID, expiry config | Resume/new session decision | Claude CLI --resume flag |
| **Exit Detector** | Identify completion signals | Claude output, STATE.md, fix_plan.md | Exit reason or empty string | Response Analyzer |

### Data Flow

**Loop Initialization:**
```
1. Load config from .ralphrc (if exists) or defaults
2. Validate prompt file exists (.planning/loop/PROMPT.md)
3. Initialize session tracking (.planning/loop/.session)
4. Initialize circuit breaker state (.planning/loop/.circuit_breaker_state)
5. Initialize call counter for rate limiting
```

**Single Loop Iteration:**
```
1. READ STATE
   - Execute: gsd-tools.js state load
   - Extract: current_phase, active_plan, blocker status
   - Store: loop_start_sha (git HEAD) for commit detection

2. BUILD PROMPT
   - Base template: .planning/loop/PROMPT.md
   - Inject context: Loop #N, remaining tasks, previous summary
   - Choose: Embed workflow OR reference /gsd:command

3. EXECUTE CLAUDE
   - Command: claude -p <prompt> --output-format json --resume <session_id> --allowed-tools <tools>
   - Timeout: portable_timeout wrapper (default 15min, configurable)
   - Capture: JSON output with session_id, tool_uses, content

4. ANALYZE RESPONSE
   - Extract: work_summary, exit_signal, error_indicators
   - Detect: Permission denials (highest priority halt)
   - Store: .planning/loop/.response_analysis

5. CHECK PROGRESS
   - Git changes: Uncommitted files OR commits since loop_start_sha
   - State changes: Diff STATE.md pre/post execution
   - Task completion: Count uncompleted items in fix_plan.md
   - Output: files_changed count, has_errors boolean, output_length

6. CIRCUIT BREAKER
   - Record: Loop result with progress metrics
   - Evaluate: No-progress threshold, same-error threshold, output decline
   - Action: If OPEN → halt loop; If HALF_OPEN → test recovery

7. EXIT DETECTION
   - Check: Permission denials (immediate halt)
   - Check: Test saturation (3+ test-only loops)
   - Check: Completion signals (2+ done signals)
   - Check: fix_plan.md all items checked
   - Check: EXIT_SIGNAL=true from Claude + completion indicators >= 2
   - Result: Exit reason string or empty (continue loop)

8. LOOP OR EXIT
   - If exit_reason: Log final stats, reset session, break
   - If circuit OPEN: Log breaker state, halt
   - If success: Sleep 5s, continue
   - If API limit: Prompt user (wait or exit)
   - If failure: Sleep 30s, retry
```

**State File Structure:**
```
.planning/
├── STATE.md                    # GSD state (current phase, plan, blockers)
├── ROADMAP.md                  # Phase definitions
├── config.json                 # Model profiles, git strategy
└── loop/                       # Loop-specific state (NEW)
    ├── PROMPT.md               # Base prompt template
    ├── .session                # Session tracking (session_id, created_at, last_used)
    ├── .session_history        # Last 50 session transitions (JSON array)
    ├── .circuit_breaker_state  # CB state, cooldown, metrics
    ├── .response_analysis      # Last Claude response analysis
    ├── .exit_signals           # Completion signal history
    ├── .call_count             # API calls this hour
    ├── .last_reset             # Timestamp of rate limit reset
    ├── .loop_start_sha         # Git HEAD at loop start
    └── logs/                   # Execution logs (timestamped)
```

## Patterns to Follow

### Pattern 1: State-Driven Execution
**What:** Loop reads STATE.md to determine next action; never assumes context from previous iteration
**When:** Every loop iteration
**Why:** Ensures idempotency; allows manual intervention between loops
**Example:**
```bash
# Read state using gsd-tools
current_state=$(node gsd-tools.js state load)
current_phase=$(echo "$current_state" | jq -r '.current_phase')

# Build prompt based on state
if [[ "$current_phase" == "planning" ]]; then
    prompt_context="Focus on creating PLAN.md for phase 1"
elif [[ "$current_phase" == "executing" ]]; then
    active_plan=$(echo "$current_state" | jq -r '.active_plan')
    prompt_context="Execute tasks from $active_plan"
fi
```

### Pattern 2: Command Reference vs Embedded Logic
**What:** Prompt tells Claude "run /gsd:progress" instead of embedding workflow steps
**When:** For complex multi-step workflows with decision gates
**Why:**
- Leverages GSD's existing workflow definitions (DRY)
- Maintains single source of truth for workflow logic
- Allows workflow updates without changing loop script
- GSD commands handle orchestration, state updates, agent spawning

**Example:**
```markdown
# .planning/loop/PROMPT.md
You are in a GSD autonomous execution loop.

Current state:
- Phase: {{current_phase}}
- Plan: {{active_plan}}
- Tasks remaining: {{tasks_remaining}}

Next action: Run `/gsd:progress` to continue work on the current phase.

The /gsd:progress command will:
1. Analyze STATE.md to determine next action
2. Execute tasks from active plan OR move to next plan
3. Update STATE.md with progress
4. Return control to this loop

Do NOT attempt to manually execute tasks. Always use /gsd:progress.
```

**Alternative (Embedded Logic - NOT RECOMMENDED):**
```markdown
# DON'T DO THIS - embeds workflow logic in loop prompt
1. Read .planning/phases/1/wave-1/PLAN.md
2. Find first uncompleted task
3. Execute task steps
4. Mark task complete
5. Update STATE.md
...
```

### Pattern 3: Circuit Breaker with Cooldown
**What:** Detect stagnation patterns; halt before wasting API calls; require cooldown before reset
**When:** After each loop iteration; record metrics and evaluate thresholds
**Why:** Prevents infinite loops on unsolvable problems; forces human intervention

**Thresholds (from Ralph):**
- No progress: 5 consecutive loops with zero file changes
- Same error: 3 consecutive loops with identical error pattern
- Output decline: 3 consecutive loops with declining output length (< 90% of previous)
- Cooldown: 15 minutes after OPEN before allowing manual reset

**Example:**
```bash
record_loop_result "$loop_count" "$files_changed" "$has_errors" "$output_length"
circuit_result=$?

if [[ $circuit_result -ne 0 ]]; then
    log "Circuit breaker OPEN - halting execution"
    log "Run 'gsd loop --reset-circuit' after addressing issues"
    exit 3
fi
```

### Pattern 4: Session Continuity with Expiration
**What:** Reuse Claude session across loops for context continuity; auto-expire after 24h
**When:** Every loop; initialize/resume session before executing Claude
**Why:**
- Maintains conversation history for better decision-making
- Reduces redundant context loading
- Expires stale sessions to prevent context drift

**Example:**
```bash
# Initialize or resume session
session_id=$(init_claude_session)  # Returns ID or empty string

# Build command with session resume
if [[ -n "$session_id" ]]; then
    claude_cmd="claude -p \"$prompt\" --resume $session_id --output-format json"
else
    claude_cmd="claude -p \"$prompt\" --output-format json"
fi

# After execution, save session ID for next loop
save_claude_session "$output_file"  # Extracts session_id from JSON
```

### Pattern 5: Permission Denial Circuit Breaker
**What:** Immediately halt on permission denials; guide user to fix .ralphrc
**When:** Highest priority check in exit detection
**Why:** Prevents wasted loops when Claude can't execute required tools

**Example:**
```bash
# Check for permission denials FIRST
if [[ -f ".response_analysis" ]]; then
    has_permission_denials=$(jq -r '.analysis.has_permission_denials // false' .response_analysis)
    if [[ "$has_permission_denials" == "true" ]]; then
        denied_cmds=$(jq -r '.analysis.denied_commands | join(", ")' .response_analysis)
        log "ERROR: Permission denied for: $denied_cmds"
        log "Fix: Update ALLOWED_TOOLS in .ralphrc"
        exit 1
    fi
fi
```

### Pattern 6: Graceful Exit Detection
**What:** Detect multiple completion signals; require confirmation before exiting
**When:** After response analysis; check EXIT_SIGNAL + completion indicators + fix_plan.md
**Why:** Prevents premature exit on false positives; balances automation with reliability

**Conditions (ALL must be true for exit):**
1. Claude's EXIT_SIGNAL = true (explicit intent)
2. Completion indicators >= 2 (recent done signals)
3. OR fix_plan.md all items checked
4. OR safety breaker (5 consecutive EXIT_SIGNAL=true)

**Example:**
```bash
claude_exit_signal=$(jq -r '.analysis.exit_signal // false' .response_analysis)
completion_count=$(jq '.completion_indicators | length' .exit_signals)

if [[ $completion_count -ge 2 ]] && [[ "$claude_exit_signal" == "true" ]]; then
    log "SUCCESS: Project complete (exit reason: completion_signals)"
    break
fi
```

### Pattern 7: Tool Permission Control
**What:** Explicitly list allowed tools via --allowedTools flag; no blanket permissions
**When:** Building Claude CLI command
**Why:** Security; prevents unintended commands; enables permission denial detection

**Example:**
```bash
# From .ralphrc or defaults
ALLOWED_TOOLS="Write,Read,Edit,Bash(git *),Bash(npm *),Bash(pytest)"

# Build command array (shell-injection safe)
CLAUDE_CMD_ARGS=("claude" "-p" "$prompt" "--output-format" "json")
CLAUDE_CMD_ARGS+=("--allowedTools")

IFS=',' read -ra tools <<< "$ALLOWED_TOOLS"
for tool in "${tools[@]}"; do
    CLAUDE_CMD_ARGS+=("$tool")
done

# Execute
"${CLAUDE_CMD_ARGS[@]}" > output.json
```

## Anti-Patterns to Avoid

### Anti-Pattern 1: Implicit State Assumptions
**What:** Loop assumes context from previous iteration without reading STATE.md
**Why bad:** Breaks idempotency; fails after manual intervention or loop restart
**Instead:** Always read STATE.md; treat each iteration as standalone
**Example:**
```bash
# BAD - assumes we know current phase
execute_task_5

# GOOD - reads state, determines action
current_phase=$(gsd-tools.js state load | jq -r '.current_phase')
if [[ "$current_phase" == "1.1" ]]; then
    execute_appropriate_action
fi
```

### Anti-Pattern 2: Prompt Embedding Workflow Logic
**What:** Loop prompt contains detailed workflow steps instead of referencing GSD commands
**Why bad:** Duplicates logic; out of sync with workflow definitions; hard to maintain
**Instead:** Prompt says "run /gsd:progress" and let GSD workflows orchestrate
**Example:**
```bash
# BAD - embedded logic in prompt
prompt="1. Read PLAN.md\n2. Execute task 1\n3. Mark complete\n4. Update STATE.md"

# GOOD - reference GSD command
prompt="Run /gsd:progress to continue work on current phase"
```

### Anti-Pattern 3: No Circuit Breaker
**What:** Loop continues indefinitely even when making no progress
**Why bad:** Wastes API calls on unsolvable problems; infinite loops on blockers
**Instead:** Track progress metrics; halt after threshold of no-progress loops
**Consequence:** User discovers infinite loop after burning through API quota

### Anti-Pattern 4: Ignoring Permission Denials
**What:** Loop continues after Claude can't execute required tools
**Why bad:** Wastes loops on "permission denied" errors without guiding user to fix
**Instead:** Detect permission denials; halt immediately with actionable error message

### Anti-Pattern 5: No Session Expiration
**What:** Reuse same Claude session indefinitely without expiration
**Why bad:** Stale context causes unpredictable behavior; context drift over days
**Instead:** Auto-expire sessions after 24 hours (configurable)
**Consequence:** Claude makes decisions based on outdated project state

### Anti-Pattern 6: Single Completion Signal
**What:** Exit loop on first "done" signal from Claude
**Why bad:** False positives; Claude may signal completion prematurely
**Instead:** Require multiple confirmation signals (EXIT_SIGNAL=true + completion_indicators >= 2)

### Anti-Pattern 7: Unvalidated Tool Permissions
**What:** Accept arbitrary tool strings in ALLOWED_TOOLS without validation
**Why bad:** Typos break execution; security risk with unintended tool access
**Instead:** Validate against whitelist of known tool patterns before execution

## Integration with GSD Architecture

### Loop Layer Position

The autonomous loop sits **ABOVE** the Command Layer as a new orchestration tier:

```
┌─────────────────────────────────────────┐
│  Loop Layer (NEW)                       │  ← Autonomous bash script
│  - Loop controller                      │
│  - Session manager                      │
│  - Circuit breaker                      │
└─────────────────────────────────────────┘
              ↓
┌─────────────────────────────────────────┐
│  Command Layer (EXISTING)               │  ← /gsd:* commands
│  - commands/gsd/*.md                    │
│  - User/loop entry points               │
└─────────────────────────────────────────┘
              ↓
┌─────────────────────────────────────────┐
│  Workflow Layer (EXISTING)              │  ← Detailed procedures
│  - get-shit-done/workflows/*.md         │
└─────────────────────────────────────────┘
              ↓
┌─────────────────────────────────────────┐
│  Agent Layer (EXISTING)                 │  ← Specialized executors
│  - agents/*.md                          │
└─────────────────────────────────────────┘
              ↓
┌─────────────────────────────────────────┐
│  Tooling Layer (EXISTING)               │  ← gsd-tools.js
│  - State management                     │
│  - File operations                      │
└─────────────────────────────────────────┘
```

### Communication Pattern

**Loop → GSD Command:**
```bash
# Loop builds prompt that references GSD command
prompt="Current phase: 1.1\nNext action: Run /gsd:progress"

# Claude receives prompt, executes GSD command
claude -p "$prompt" --resume $session_id
# Claude internally: "/gsd:progress detected, loading command..."

# GSD command executes, updates STATE.md, returns
```

**Alternative (NOT RECOMMENDED - Bypasses GSD):**
```bash
# Loop directly calls gsd-tools (bypasses command/workflow layer)
node gsd-tools.js execute-task "task-1"  # BAD - no workflow orchestration
```

### State Management Integration

**Loop uses gsd-tools for state access:**
```bash
# Read state
current_state=$(node gsd-tools.js state load)
current_phase=$(echo "$current_state" | jq -r '.current_phase')

# GSD commands update state during execution
# Loop detects changes by diffing STATE.md pre/post execution
```

**Loop maintains its own state in .planning/loop/:**
- Session tracking
- Circuit breaker metrics
- Call rate limiting
- Response analysis

**Separation of concerns:**
- GSD state = project state (phases, plans, blockers)
- Loop state = execution state (session, circuit breaker, rate limit)

### New GSD Command: `/gsd:progress`

**Purpose:** Autonomous loop entry point; determines next action based on STATE.md

**Responsibilities:**
1. Read STATE.md to identify current phase/plan
2. If phase needs planning: spawn gsd-planner
3. If plan ready: execute next incomplete task
4. If plan complete: move to next plan
5. If wave complete: verify and move to next wave
6. If phase complete: run gsd-verifier
7. Update STATE.md with progress
8. Return structured result to loop

**Frontmatter:**
```yaml
---
name: progress
description: Continue work on current phase/plan (autonomous loop entry point)
agent: gsd-progress-orchestrator
allowed-tools: [Write, Read, Edit, Bash(git *), Bash(npm *), Bash(pytest)]
---
```

**Workflow:**
```markdown
1. Load STATE.md
2. Determine current state:
   - No current phase? → Error: Run /gsd:plan-phase first
   - Phase lacks PLAN.md? → Spawn gsd-planner
   - Plan has incomplete tasks? → Execute next task
   - Plan complete but unverified? → Run verification
   - Plan complete and verified? → Move to next plan
   - All plans complete? → Run phase verification
3. Execute determined action
4. Update STATE.md
5. Return result with progress summary
```

### Integration Touch Points

| GSD Component | Loop Interaction | Data Flow |
|---------------|------------------|-----------|
| STATE.md | Read before loop; detect changes after | Loop → STATE (read), GSD commands → STATE (write) |
| gsd-tools.js | Query state, verify structure | Loop calls gsd-tools for read-only state access |
| /gsd:progress | Primary command invoked by loop | Loop builds prompt → Claude runs command → STATE updated |
| ROADMAP.md | Loop may reference for phase context | Loop → ROADMAP (read-only) |
| config.json | Loop reads model profile, git strategy | Loop → config.json (read-only) |
| .planning/loop/ | Loop-specific state storage | Loop ↔ loop/ (read/write) |

## Build Order (Dependencies)

### Phase 1: Foundation (No GSD Dependencies)
**Components:**
1. Loop directory structure (.planning/loop/)
2. Session manager (init, resume, expire)
3. Call rate limiter (counter, reset logic)
4. Basic loop controller (read prompt, execute Claude, capture output)

**Why first:** Standalone components; no GSD integration needed yet

### Phase 2: State Integration (Depends on gsd-tools)
**Components:**
1. STATE.md reader (via gsd-tools)
2. Progress detector (diff STATE.md pre/post)
3. Git change detector (commit tracking)
4. Prompt builder with state injection

**Why second:** Requires gsd-tools.js for state access; builds on Phase 1 loop controller

### Phase 3: Safety & Monitoring (Depends on Phase 2)
**Components:**
1. Circuit breaker (no-progress, same-error, output-decline detection)
2. Exit detector (permission denials, completion signals, fix_plan.md)
3. Response analyzer (extract work_summary, exit_signal, errors)

**Why third:** Requires progress metrics from Phase 2; adds safety to working loop

### Phase 4: GSD Command Integration (Depends on Phase 2 + new GSD command)
**Components:**
1. /gsd:progress command (new GSD command)
2. Updated PROMPT.md template (references /gsd:progress)
3. Command reference pattern (prompt tells Claude which /gsd: command to run)

**Why fourth:** Requires working loop (Phase 1-3) AND new GSD command; highest integration complexity

### Dependency Graph
```
Phase 1 (Foundation)
  ↓
Phase 2 (State Integration) ← requires gsd-tools.js (exists)
  ↓
Phase 3 (Safety) ← uses Phase 2 metrics
  ↓
Phase 4 (GSD Integration) ← requires Phase 2 + new /gsd:progress command
```

### Incremental Testing Strategy

**Phase 1 test:** Loop executes Claude with static prompt; captures output; exits after 1 iteration
**Phase 2 test:** Loop reads STATE.md; detects changes after Claude execution; logs progress metrics
**Phase 3 test:** Loop detects stagnation (no changes for 3 loops); circuit breaker halts execution
**Phase 4 test:** Prompt references /gsd:progress; Claude executes GSD command; STATE.md updated correctly

## Scalability Considerations

| Concern | At 1 project | At 10 projects | At 100+ projects |
|---------|-------------|----------------|------------------|
| **State file size** | <10KB STATE.md | Same (per-project state) | Same (isolated state) |
| **Session history** | Last 50 transitions | Last 50 (ring buffer) | Last 50 (bounded) |
| **Log files** | ~1MB/day | ~10MB/day (isolated) | Consider log rotation |
| **Circuit breaker memory** | Last 10 loops | Last 10 (bounded) | Last 10 (bounded) |
| **Rate limiting** | 100 calls/hour | 100/hour per project | Global rate limiter needed |

**Architectural decisions for scale:**
- Per-project state isolation (no shared state files)
- Bounded data structures (ring buffers, last-N tracking)
- Log rotation for long-running projects
- Global rate limiter for multi-project environments

## Open Questions & Research Flags

### Question 1: Prompt Strategy
**Issue:** Should loop prompt say "run /gsd:progress" OR embed workflow steps?
**Recommendation:** Reference /gsd:progress (maintains DRY, leverages GSD workflows)
**Confidence:** HIGH (Ralph uses embedded logic, but GSD's workflow layer makes command references superior)

### Question 2: Progress Detection Granularity
**Issue:** What counts as "progress" for circuit breaker?
**Current approach:** File changes (uncommitted OR commits) + STATE.md diff + task completion
**Gap:** May not detect "thinking work" (research, planning) without file changes
**Research flag:** Phase 4 should explore progress indicators beyond file changes (e.g., STATE.md decision logs)

### Question 3: Session Expiration Timing
**Issue:** 24-hour default from Ralph - appropriate for GSD?
**Consideration:** GSD phases may span days/weeks; longer session continuity valuable
**Recommendation:** Make configurable (default 24h); allow override in .planning/config.json
**Research flag:** Phase 3 should test multi-day sessions for context drift

### Question 4: Multi-Project Rate Limiting
**Issue:** Ralph uses per-project rate limit; GSD may run multiple loops simultaneously
**Gap:** No global rate limiter for shared API quota
**Research flag:** Future enhancement (not blocking for single-project MVP)

### Question 5: Loop Recovery After Manual Intervention
**Issue:** User manually updates STATE.md while loop paused - how does loop resume?
**Current approach:** State-driven execution (reads STATE.md every iteration) - should handle cleanly
**Research flag:** Phase 2 should test manual state changes between loops

## Sources

**HIGH confidence sources:**
- Ralph loop implementation: `/Users/tucker/src/github.com/frankbria/ralph-claude-code/ralph_loop.sh` (read 2026-02-10)
  - 1794 lines of production bash
  - Complete circuit breaker implementation
  - Session management patterns
  - Exit detection heuristics
  - Permission denial handling (Issue #101)
  - Progress detection with git commit tracking (Issue #141)

- GSD existing architecture: `/Users/tucker/src/github.com/gsd-build/get-shit-done/.planning/codebase/ARCHITECTURE.md` (read 2026-02-10)
  - Orchestrator-Agent Command Pattern
  - Layered architecture (command/workflow/agent/tooling)
  - State management via gsd-tools.js
  - Checkpoint interaction patterns

**MEDIUM confidence (training data):**
- Autonomous loop patterns (event loop, control loop, OODA loop)
- Circuit breaker patterns (Hystrix, resilience4j concepts)
- Session continuity strategies (stateful vs stateless)

**Areas needing verification:**
- Claude CLI --resume flag behavior (assumed based on Ralph usage, not verified in official docs)
- gsd-tools.js exact API for state access (assumed based on ARCHITECTURE.md, not read directly due to tool permissions)
- Optimal session expiry for multi-day GSD phases (no data, recommendation based on Ralph's 24h default)

## Confidence Assessment

| Area | Confidence | Reason |
|------|------------|--------|
| Component boundaries | HIGH | Ralph provides complete reference; GSD architecture clearly documented |
| Data flow | HIGH | Both source files show explicit state transitions |
| Build order | MEDIUM | Logical dependency analysis; needs validation during implementation |
| GSD integration | MEDIUM | Based on architecture doc; /gsd:progress command is new (doesn't exist yet) |
| Progress detection | HIGH | Ralph's git-based approach proven in production |
| Circuit breaker | HIGH | Complete implementation in Ralph with issue tracking (Issues #101, #141) |
| Session management | HIGH | Ralph shows full lifecycle (init, resume, expire, reset) |
| Permission handling | HIGH | Ralph Issue #101 shows production-tested pattern |

**Overall confidence:** HIGH for loop mechanics, MEDIUM for GSD-specific integration points
