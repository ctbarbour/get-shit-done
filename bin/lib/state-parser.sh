#!/usr/bin/env bash
# state-parser.sh — Parse GSD's STATE.md format
# Provides functions for extracting phase, plan, status, and progress information

# Global variables set by parse_state_file()
GSD_PHASE_NUMBER=""
GSD_TOTAL_PHASES=""
GSD_PHASE_NAME=""
GSD_PLAN=""
GSD_STATUS=""
GSD_PROGRESS=""

# parse_state_file — Read and parse STATE.md
# Usage: parse_state_file <path-to-STATE.md>
# Returns: 0 on success, 1 if file not found or unparseable
parse_state_file() {
    local state_file="${1:-.planning/STATE.md}"

    if [ ! -f "$state_file" ]; then
        echo "[ERROR] STATE.md not found at: $state_file" >&2
        return 1
    fi

    local content
    content=$(cat "$state_file")

    # Parse "Phase: N of M (Phase Name)"
    local phase_line
    phase_line=$(echo "$content" | grep "^Phase:" | head -1)

    if [ -z "$phase_line" ]; then
        echo "[ERROR] Could not find 'Phase:' line in STATE.md" >&2
        return 1
    fi

    # Extract phase number (N from "Phase: N of M")
    GSD_PHASE_NUMBER=$(echo "$phase_line" | sed -E 's/^Phase: ([0-9]+) of.*/\1/')

    # Extract total phases (M from "Phase: N of M")
    GSD_TOTAL_PHASES=$(echo "$phase_line" | sed -E 's/^Phase: [0-9]+ of ([0-9]+).*/\1/')

    # Extract phase name from parenthetical (Phase Name from "(Phase Name)")
    GSD_PHASE_NAME=$(echo "$phase_line" | sed -E 's/.*\(([^)]+)\).*/\1/')

    # Parse "Plan: ..."
    local plan_line
    plan_line=$(echo "$content" | grep "^Plan:" | head -1)
    GSD_PLAN=$(echo "$plan_line" | sed 's/^Plan: *//')

    # Parse "Status: ..."
    local status_line
    status_line=$(echo "$content" | grep "^Status:" | head -1)
    GSD_STATUS=$(echo "$status_line" | sed 's/^Status: *//')

    # Parse "Progress: [░░░░░░░░░░] N%"
    local progress_line
    progress_line=$(echo "$content" | grep "^Progress:" | head -1)
    GSD_PROGRESS=$(echo "$progress_line" | sed -E 's/.*] ([0-9]+)%.*/\1/')

    # Validation: ensure we got at least the critical fields
    if [ -z "$GSD_PHASE_NUMBER" ] || [ -z "$GSD_STATUS" ]; then
        echo "[ERROR] Failed to parse critical fields from STATE.md" >&2
        return 1
    fi

    return 0
}

# determine_action — Based on parsed state, return next action type
# Returns: "plan", "execute", "verify", "complete", or "unknown"
determine_action() {
    local status_lower
    status_lower=$(echo "$GSD_STATUS" | tr '[:upper:]' '[:lower:]')

    # Check status for action keywords (case-insensitive)
    case "$status_lower" in
        *plan*)
            echo "plan"
            ;;
        *execut*)
            echo "execute"
            ;;
        *verif*)
            echo "verify"
            ;;
        *complete*)
            echo "complete"
            ;;
        "ready to plan")
            echo "plan"
            ;;
        *)
            echo "unknown"
            ;;
    esac

    return 0
}

# is_milestone_complete — Returns 0 (true) if milestone appears complete
# Checks: Progress is 100%
# Returns: 0 if complete, 1 otherwise
is_milestone_complete() {
    if [ -z "$GSD_PROGRESS" ]; then
        return 1
    fi

    if [ "$GSD_PROGRESS" -eq 100 ] 2>/dev/null; then
        return 0
    fi

    return 1
}

# get_state_hash — Returns md5 hash of STATE.md for change detection
# Usage: get_state_hash <path-to-STATE.md>
# Returns: hash string on stdout
get_state_hash() {
    local state_file="${1:-.planning/STATE.md}"

    if [ ! -f "$state_file" ]; then
        echo "[ERROR] STATE.md not found at: $state_file" >&2
        return 1
    fi

    # Detect platform and use appropriate md5 command
    if command -v md5 >/dev/null 2>&1; then
        # macOS
        md5 -q "$state_file"
    elif command -v md5sum >/dev/null 2>&1; then
        # Linux
        md5sum "$state_file" | awk '{print $1}'
    else
        echo "[ERROR] Neither md5 nor md5sum command found" >&2
        return 1
    fi

    return 0
}

# find_phase_dir — Locate the .planning/phases/NN-* directory for a given phase number
# Usage: find_phase_dir <phase_number>
# Returns: path on stdout, exit 1 if not found
find_phase_dir() {
    local phase_num="$1"
    local padded
    padded=$(printf '%02d' "$phase_num")

    local match
    match=$(compgen -G ".planning/phases/${padded}-*" 2>/dev/null | head -1)

    if [ -n "$match" ] && [ -d "$match" ]; then
        echo "$match"
        return 0
    fi

    return 1
}

# phase_has_plans — Check if a phase directory contains PLAN.md files
# Usage: phase_has_plans <phase_number>
# Returns: 0 if at least one *-PLAN.md exists, 1 otherwise
phase_has_plans() {
    local phase_num="$1"
    local phase_dir
    phase_dir=$(find_phase_dir "$phase_num") || return 1

    local plan_files
    plan_files=$(compgen -G "${phase_dir}/*-PLAN.md" 2>/dev/null)

    if [ -n "$plan_files" ]; then
        return 0
    fi

    return 1
}
