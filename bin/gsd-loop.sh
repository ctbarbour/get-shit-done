#!/usr/bin/env bash
# gsd-loop.sh — Main entry point for autonomous GSD loop
# Skeleton implementation — loop logic comes in Plan 02

set -euo pipefail

# Script directory detection (for sourcing lib files)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source library files
source "${SCRIPT_DIR}/lib/state-parser.sh"
source "${SCRIPT_DIR}/lib/prompt-builder.sh"

# Default configuration constants
MAX_ITERATIONS=50
ITERATION_DELAY=5  # seconds between iterations
LOG_DIR=".gsd-loop/logs"  # relative to project root

# Command-line flags
VERBOSE=false
DRY_RUN=false

# cleanup — Called on SIGINT/SIGTERM
cleanup() {
    echo ""
    echo "[GSD-LOOP] Loop interrupted. Exiting cleanly."
    exit 0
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

# Print startup banner
echo "[GSD-LOOP] GSD Loop starting"
echo "[GSD-LOOP] Phase: ${GSD_PHASE_NUMBER} of ${GSD_TOTAL_PHASES} (${GSD_PHASE_NAME})"
echo "[GSD-LOOP] Status: ${GSD_STATUS}"
echo "[GSD-LOOP] Progress: ${GSD_PROGRESS}%"
echo "[GSD-LOOP] Max iterations: ${MAX_ITERATIONS}"

if [ "$VERBOSE" = true ]; then
    echo "[GSD-LOOP] Verbose mode enabled"
fi

if [ "$DRY_RUN" = true ]; then
    echo "[GSD-LOOP] Dry-run mode enabled (will not execute)"
fi

echo ""

# Determine next action
next_action=$(determine_action)
echo "[GSD-LOOP] Next action: ${next_action}"
echo ""

# Main loop placeholder (Plan 02 will fill this in)
echo "[GSD-LOOP] Loop logic not yet implemented. State parsed successfully."
echo "[GSD-LOOP] Phase: $GSD_PHASE_NUMBER, Status: $GSD_STATUS"
echo "[GSD-LOOP] Next action: ${next_action}"

# In dry-run mode, show the prompt that would be used
if [ "$DRY_RUN" = true ]; then
    echo ""
    echo "[GSD-LOOP] Prompt that would be sent to claude -p:"
    echo "---"
    build_prompt "$next_action"
    echo "---"
fi

echo ""
echo "[GSD-LOOP] Exiting (skeleton implementation)."
