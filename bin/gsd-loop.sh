#!/usr/bin/env bash
# gsd-loop.sh — Main entry point for autonomous GSD loop
# Skeleton implementation — loop logic comes in Plan 02

set -euo pipefail

# Script directory detection (for sourcing lib files)
# Resolve symlinks to find actual script location
SCRIPT_SOURCE="${BASH_SOURCE[0]}"
while [ -L "$SCRIPT_SOURCE" ]; do
    SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_SOURCE")" && pwd)"
    SCRIPT_SOURCE="$(readlink "$SCRIPT_SOURCE")"
    # Handle relative symlinks
    if [[ "$SCRIPT_SOURCE" != /* ]]; then
        SCRIPT_SOURCE="$SCRIPT_DIR/$SCRIPT_SOURCE"
    fi
done
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_SOURCE")" && pwd)"

# Source library files
source "${SCRIPT_DIR}/lib/state-parser.sh"
source "${SCRIPT_DIR}/lib/prompt-builder.sh"

# Default configuration constants
MAX_ITERATIONS=50
ITERATION_DELAY=5  # seconds between iterations
LOG_DIR=".gsd-loop/logs"  # relative to project root

# Circuit breaker configuration (SAFE-01, SAFE-02)
CB_NO_PROGRESS_THRESHOLD=3  # Halt after N consecutive no-progress iterations
consecutive_no_progress=0

# Command-line flags
VERBOSE=false
DRY_RUN=false

# Loop state tracking
exit_reason="unknown"
iteration=0
ITERATION_LOG=""

# log — Print timestamped message with [GSD-LOOP] prefix
log() {
    echo "[GSD-LOOP $(date '+%H:%M:%S')] $*"
}

# cleanup — Called on SIGINT/SIGTERM
cleanup() {
    echo ""
    log "Loop interrupted by signal"
    log "=== GSD Loop Summary ==="
    log "Iterations completed: $iteration"
    log "Exit reason: interrupted"
    log "Circuit breaker: $consecutive_no_progress consecutive no-progress"
    if [ -n "${GSD_PHASE_NUMBER:-}" ]; then
        log "Final state: Phase $GSD_PHASE_NUMBER, Status: ${GSD_STATUS:-unknown}"
    fi
    if [ -n "${ITERATION_LOG:-}" ]; then
        log "Latest log: $ITERATION_LOG"
    fi
    exit 130
}

# print_usage — Display help message
print_usage() {
    cat <<EOF
Usage: gsd-loop.sh [OPTIONS]

Autonomous GSD loop — reads STATE.md, executes actions until phase complete.

OPTIONS:
  --max-iterations N    Override maximum iterations (default: 50)
  --verbose             Enable verbose output
  --dry-run             Show next action without executing (print prompt only)
  --help                Show this help message

DESCRIPTION:
  The GSD loop continuously monitors .planning/STATE.md and executes the
  appropriate action (plan/execute/verify) until the phase is complete.

  Each iteration:
  1. Parse STATE.md for current phase/status
  2. Determine next action (plan/execute/verify)
  3. Build action-specific prompt
  4. Invoke 'claude -p' with the prompt
  5. Wait for completion, check for state changes
  6. Repeat until phase complete or max iterations reached

REQUIREMENTS:
  - Must be run from project root (where .planning/STATE.md exists)
  - 'claude' CLI must be installed and available in PATH

EXAMPLES:
  gsd-loop.sh                    # Run with defaults
  gsd-loop.sh --verbose          # Run with verbose output
  gsd-loop.sh --dry-run          # Show next action without executing
  gsd-loop.sh --max-iterations 10  # Limit to 10 iterations

INSTALLATION:
  To install gsd-loop as a global command:
    mkdir -p ~/.local/bin
    ln -sf "$(cd "$(dirname "$0")" && pwd)/gsd-loop.sh" ~/.local/bin/gsd-loop
    # Ensure ~/.local/bin is in your PATH

  To uninstall:
    rm ~/.local/bin/gsd-loop

EOF
}

# Argument parsing
while [ $# -gt 0 ]; do
    case "$1" in
        --max-iterations)
            shift
            MAX_ITERATIONS="$1"
            shift
            ;;
        --verbose)
            VERBOSE=true
            shift
            ;;
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        --help)
            print_usage
            exit 0
            ;;
        *)
            echo "[ERROR] Unknown option: $1" >&2
            print_usage
            exit 1
            ;;
    esac
done

# Setup signal trap
trap cleanup SIGINT SIGTERM
trap '' PIPE

# Pre-flight validation (CLI-03)

# Check that we're in a GSD project (STATE.md exists)
if [ ! -f ".planning/STATE.md" ]; then
    echo "[ERROR] .planning/STATE.md not found in current directory." >&2
    echo "[ERROR] You must run gsd-loop.sh from the project root." >&2
    exit 1
fi

# Check that claude CLI is available
if ! command -v claude >/dev/null 2>&1; then
    echo "[ERROR] 'claude' command not found in PATH." >&2
    echo "[ERROR] Please install the Claude CLI: https://claude.com/cli" >&2
    exit 1
fi

# Parse STATE.md
if ! parse_state_file ".planning/STATE.md"; then
    echo "[ERROR] Failed to parse .planning/STATE.md" >&2
    exit 1
fi

# Create log directory if it doesn't exist
mkdir -p "$LOG_DIR"

# Print startup banner
log "GSD Loop starting"
log "Phase: ${GSD_PHASE_NUMBER} of ${GSD_TOTAL_PHASES} (${GSD_PHASE_NAME})"
log "Status: ${GSD_STATUS}"
log "Progress: ${GSD_PROGRESS}%"
log "Max iterations: ${MAX_ITERATIONS}"
log "No-progress threshold: ${CB_NO_PROGRESS_THRESHOLD}"

if [ "$VERBOSE" = true ]; then
    log "Verbose mode enabled"
fi

if [ "$DRY_RUN" = true ]; then
    log "Dry-run mode enabled (will not execute)"
fi

echo ""

# Main execution loop
exit_reason="max_iterations"

while [ "$iteration" -lt "$MAX_ITERATIONS" ]; do
    iteration=$((iteration + 1))

    # Warn on last iteration
    if [ "$iteration" -eq "$MAX_ITERATIONS" ]; then
        log "WARNING: This is the final iteration ($MAX_ITERATIONS/$MAX_ITERATIONS)"
    fi

    # Step 1: Re-parse state (LOOP-02)
    # Re-read STATE.md every iteration — never trust previous iteration's state
    if ! parse_state_file ".planning/STATE.md"; then
        log "ERROR: Failed to parse STATE.md on iteration $iteration"
        exit_reason="state_parse_error"
        break
    fi

    # Step 2: Determine next action (LOOP-03)
    action=$(determine_action)
    log "Iteration $iteration: Phase $GSD_PHASE_NUMBER, Action: $action"

    # Step 2.5: Refuse to plan — unless plans already exist on disk (stale STATE.md)
    if [ "$action" = "plan" ] || [ "$action" = "unknown" ]; then
        # Check if plans exist on disk — STATE.md may be stale
        check_phase="$GSD_PHASE_NUMBER"
        # Phase 0 is pre-execution; check Phase 1 instead
        if [ "$check_phase" -eq 0 ] 2>/dev/null; then
            check_phase=1
        fi

        if phase_has_plans "$check_phase"; then
            log "Overriding action: STATE.md says '$action' but PLAN.md files exist for phase $check_phase"
            action="execute"
            GSD_PHASE_NUMBER="$check_phase"
        else
            log "ERROR: Phase $GSD_PHASE_NUMBER ($GSD_PHASE_NAME) needs planning."
            log "Planning requires human interaction and cannot run autonomously."
            log "Run this in an interactive Claude Code session first:"
            log "  /gsd:plan-phase $GSD_PHASE_NUMBER"
            log "Then re-run gsd-loop to continue execution."
            exit_reason="needs_planning"
            break
        fi
    fi

    # Step 3: Check for completion
    if [ "$action" = "complete" ]; then
        # Check if ALL phases are complete or just current one
        if is_milestone_complete; then
            exit_reason="milestone_complete"
            log "Milestone complete! All phases done."
            break
        else
            # Current phase complete, advance to next phase
            log "Phase $GSD_PHASE_NUMBER complete. Advancing..."
            # The next parse_state_file will pick up the new phase
            # GSD workflows handle phase advancement in STATE.md
        fi
    fi

    # Step 3.5: Capture state hash before execution (SAFE-01)
    hash_before=$(get_state_hash)
    if [ -z "$hash_before" ]; then
        log "WARNING: Could not hash STATE.md before iteration"
    fi

    # Step 3.6: Generate iteration log filename (OBSV-01)
    ITERATION_LOG="${LOG_DIR}/$(date '+%Y-%m-%d_%H-%M-%S')_iter-$(printf '%03d' $iteration).log"

    # Step 4: Build prompt (LOOP-04)
    prompt=$(build_prompt "$action")
    if [ -z "$prompt" ]; then
        log "ERROR: Empty prompt for action '$action'"
        exit_reason="empty_prompt"
        break
    fi

    # Step 5: Handle --dry-run
    if [ "$DRY_RUN" = "true" ]; then
        log "DRY RUN — would invoke claude -p with:"
        echo "---"
        echo "$prompt"
        echo "---"
        exit_reason="dry_run"
        break
    fi

    # Step 6: Verbose mode - show detailed pre-invocation context (OBSV-03)
    if [ "$VERBOSE" = "true" ]; then
        log "--- Iteration $iteration Detail ---"
        log "Phase: $GSD_PHASE_NUMBER ($GSD_PHASE_NAME)"
        log "Status: $GSD_STATUS"
        log "Progress: $GSD_PROGRESS%"
        log "Action: $action"
        log "State hash: $hash_before"
        log "Log file: $ITERATION_LOG"
        echo ""
    fi

    # Step 7: Invoke Claude (LOOP-01, LOOP-05, OBSV-01)
    log "Invoking claude -p (iteration $iteration)..."
    claude_exit_code=0
    claude -p "$prompt" 2>&1 | tee -a "$ITERATION_LOG" || true
    claude_exit_code=${PIPESTATUS[0]}

    # Create latest.log symlink
    ln -sf "$(basename "$ITERATION_LOG")" "${LOG_DIR}/latest.log"

    if [ "$claude_exit_code" -ne 0 ]; then
        log "WARNING: claude exited with code $claude_exit_code"
        # Don't fail immediately — Claude might have partially succeeded
        # Circuit breaker (Phase 2) will catch true stagnation
    fi

    # Step 7.5: Circuit breaker — detect stagnation (SAFE-01, SAFE-02)
    hash_after=$(get_state_hash)
    if [ -n "$hash_before" ] && [ -n "$hash_after" ]; then
        if [ "$hash_before" = "$hash_after" ]; then
            consecutive_no_progress=$((consecutive_no_progress + 1))
            log "No STATE.md change detected ($consecutive_no_progress/$CB_NO_PROGRESS_THRESHOLD)"

            if [ "$consecutive_no_progress" -ge "$CB_NO_PROGRESS_THRESHOLD" ]; then
                log "Circuit breaker tripped: No progress for $consecutive_no_progress consecutive iterations"
                exit_reason="circuit_breaker"
                break
            fi
        else
            if [ "$consecutive_no_progress" -gt 0 ]; then
                log "Progress detected after $consecutive_no_progress stale iteration(s), resetting circuit breaker"
            fi
            consecutive_no_progress=0
        fi
    fi

    # Verbose mode - show post-invocation results (OBSV-03)
    if [ "$VERBOSE" = "true" ]; then
        log "Claude exit code: $claude_exit_code"
        log "State hash after: $hash_after"
        if [ "$hash_before" = "$hash_after" ]; then
            log "Progress: No change detected"
        else
            log "Progress: State changed"
        fi
        log "Output saved to: $ITERATION_LOG"
        echo ""
    fi

    # Step 7.6: Re-check milestone completion after Claude may have updated STATE.md (SAFE-03)
    # Re-parse to pick up any changes Claude made this iteration
    if parse_state_file ".planning/STATE.md" 2>/dev/null; then
        if is_milestone_complete; then
            exit_reason="milestone_complete"
            log "Milestone complete detected after iteration $iteration"
            break
        fi
    fi

    # Step 8: Post-iteration delay
    if [ "$iteration" -lt "$MAX_ITERATIONS" ]; then
        log "Sleeping ${ITERATION_DELAY}s before next iteration..."
        sleep "$ITERATION_DELAY"
    fi
done

# Exit summary
echo ""
log "=== GSD Loop Summary ==="
log "Iterations completed: $iteration"
log "Exit reason: $exit_reason"
log "Circuit breaker: $consecutive_no_progress/$CB_NO_PROGRESS_THRESHOLD no-progress"
log "Final state: Phase $GSD_PHASE_NUMBER, Status: $GSD_STATUS"
if [ -d "$LOG_DIR" ]; then
    log_count=$(find "$LOG_DIR" -maxdepth 1 -name "*.log" -type f 2>/dev/null | wc -l | tr -d ' ')
    log "Logs saved: $log_count file(s) in $LOG_DIR/"
    if [ -n "$ITERATION_LOG" ]; then
        log "Latest log: $ITERATION_LOG"
    fi
fi

# Set exit code based on reason
case "$exit_reason" in
    milestone_complete)
        exit 0
        ;;
    dry_run)
        exit 0
        ;;
    state_parse_error)
        exit 1
        ;;
    empty_prompt)
        exit 1
        ;;
    max_iterations)
        exit 2
        ;;
    circuit_breaker)
        exit 3
        ;;
    needs_planning)
        exit 4
        ;;
    *)
        exit 1
        ;;
esac
