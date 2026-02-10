#!/usr/bin/env bash
# prompt-builder.sh — Construct action-specific prompts for claude -p
# Requires state-parser.sh to be sourced first (uses GSD_* globals)
#
# VALIDATED: GSD slash commands (/gsd:plan-phase, /gsd:execute-phase, etc.)
# work correctly in claude -p mode. Tested during Plan 01-02 implementation.
# The command-reference prompts are the default and preferred approach.

# build_prompt — Takes action type as $1 (plan/execute/verify), returns prompt on stdout
build_prompt() {
    local action="$1"
    local project_dir
    project_dir=$(pwd)

    case "$action" in
        plan)
            cat <<EOF
You are executing an autonomous GSD loop iteration.

Project directory: ${project_dir}
Current state: Phase ${GSD_PHASE_NUMBER} of ${GSD_TOTAL_PHASES} — ${GSD_PHASE_NAME}
Action: Plan this phase

Instructions:
1. Read .planning/STATE.md to confirm current position
2. Read .planning/ROADMAP.md for phase details
3. Run: /gsd:plan-phase ${GSD_PHASE_NUMBER}
4. The plan-phase command will create PLAN.md files in the phase directory

IMPORTANT:
- You MUST invoke the /gsd:plan-phase command. Do not just analyze — execute.
- After completion, STATE.md should reflect planning is done.
- If /gsd:plan-phase is not available as a command, read the workflow at
  get-shit-done/workflows/plan-phase.md and follow its steps manually.
EOF
            ;;

        execute)
            cat <<EOF
You are executing an autonomous GSD loop iteration.

Project directory: ${project_dir}
Current state: Phase ${GSD_PHASE_NUMBER} of ${GSD_TOTAL_PHASES} — ${GSD_PHASE_NAME}
Action: Execute plans for this phase

Instructions:
1. Read .planning/STATE.md to confirm current position
2. Run: /gsd:execute-phase ${GSD_PHASE_NUMBER}
3. The execute-phase command will run plan tasks and create SUMMARY.md files

IMPORTANT:
- You MUST invoke the /gsd:execute-phase command. Do not just analyze — execute.
- After completion, STATE.md should reflect execution progress.
- If /gsd:execute-phase is not available as a command, read the workflow at
  get-shit-done/workflows/execute-phase.md and follow its steps manually.
EOF
            ;;

        verify)
            cat <<EOF
You are executing an autonomous GSD loop iteration.

Project directory: ${project_dir}
Current state: Phase ${GSD_PHASE_NUMBER} of ${GSD_TOTAL_PHASES} — ${GSD_PHASE_NAME}
Action: Verify this phase's work

Instructions:
1. Read .planning/STATE.md to confirm current position
2. Run: /gsd:verify-work ${GSD_PHASE_NUMBER}
3. The verify-work command will check plan outputs against success criteria

IMPORTANT:
- You MUST invoke the /gsd:verify-work command. Do not just analyze — execute.
- After completion, STATE.md should reflect verification results.
- If /gsd:verify-work is not available as a command, read the workflow at
  get-shit-done/workflows/verify-phase.md and follow its steps manually.
EOF
            ;;

        complete)
            # Return empty string for complete status
            echo ""
            ;;

        unknown)
            cat <<EOF
ERROR: Unable to determine next action from STATE.md

Project directory: ${project_dir}
Current state: Phase ${GSD_PHASE_NUMBER} of ${GSD_TOTAL_PHASES} — ${GSD_PHASE_NAME}
Status: ${GSD_STATUS}

Instructions:
1. Read .planning/STATE.md
2. Determine the appropriate next action based on the current status
3. Update STATE.md if needed to reflect a valid status

Valid statuses: "Ready to plan", "Planning", "Executing", "Verifying", "Complete"
EOF
            ;;

        *)
            echo "[ERROR] Unknown action type: $action" >&2
            return 1
            ;;
    esac

    return 0
}

# build_fallback_prompt — Simpler prompt for when skills may not work in -p mode
# Takes action type as $1
# Instead of referencing /gsd:* commands, instructs Claude to read workflow files
build_fallback_prompt() {
    local action="$1"
    local project_dir
    project_dir=$(pwd)

    case "$action" in
        plan)
            cat <<EOF
You are executing an autonomous GSD loop iteration.

Project directory: ${project_dir}
Current state: Phase ${GSD_PHASE_NUMBER} of ${GSD_TOTAL_PHASES} — ${GSD_PHASE_NAME}
Action: Plan this phase

Instructions:
1. Read .planning/STATE.md to confirm current position
2. Read .planning/ROADMAP.md for phase details
3. Read get-shit-done/workflows/plan-phase.md
4. Follow the workflow steps to create PLAN.md files for this phase
5. Update STATE.md when planning is complete

The workflow will guide you through research, plan creation, and state updates.
EOF
            ;;

        execute)
            cat <<EOF
You are executing an autonomous GSD loop iteration.

Project directory: ${project_dir}
Current state: Phase ${GSD_PHASE_NUMBER} of ${GSD_TOTAL_PHASES} — ${GSD_PHASE_NAME}
Action: Execute plans for this phase

Instructions:
1. Read .planning/STATE.md to confirm current position
2. Read get-shit-done/workflows/execute-phase.md
3. Follow the workflow steps to execute plan tasks
4. Create SUMMARY.md files for completed plans
5. Update STATE.md to reflect execution progress

The workflow will guide you through task execution and verification.
EOF
            ;;

        verify)
            cat <<EOF
You are executing an autonomous GSD loop iteration.

Project directory: ${project_dir}
Current state: Phase ${GSD_PHASE_NUMBER} of ${GSD_TOTAL_PHASES} — ${GSD_PHASE_NAME}
Action: Verify this phase's work

Instructions:
1. Read .planning/STATE.md to confirm current position
2. Read get-shit-done/workflows/verify-phase.md
3. Follow the workflow steps to verify plan outputs
4. Check all success criteria are met
5. Update STATE.md with verification results

The workflow will guide you through verification and phase completion.
EOF
            ;;

        complete)
            echo ""
            ;;

        unknown)
            cat <<EOF
ERROR: Unable to determine next action from STATE.md

Project directory: ${project_dir}
Current state: Phase ${GSD_PHASE_NUMBER} of ${GSD_TOTAL_PHASES} — ${GSD_PHASE_NAME}
Status: ${GSD_STATUS}

Instructions:
1. Read .planning/STATE.md
2. Determine the appropriate next action based on the current status
3. Update STATE.md if needed to reflect a valid status

Valid statuses: "Ready to plan", "Planning", "Executing", "Verifying", "Complete"
EOF
            ;;

        *)
            echo "[ERROR] Unknown action type: $action" >&2
            return 1
            ;;
    esac

    return 0
}
