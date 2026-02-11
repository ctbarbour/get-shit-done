---
phase: "03"
plan: "02"
subsystem: "gsd-loop"
tags: ["cli", "testing", "symlinks", "installability"]
dependency-graph:
  requires:
    - "03-01 (per-iteration logging)"
  provides:
    - "Symlink-safe gsd-loop.sh script"
    - "Global installation via ~/.local/bin/gsd-loop"
    - "Automated test suite for CLI behavior"
  affects:
    - "CLI usability"
    - "Testing infrastructure"
tech-stack:
  added:
    - "node:test (built-in test framework)"
  patterns:
    - "Symlink resolution with readlink loop"
    - "Bash 3.2 compatible test infrastructure"
key-files:
  created:
    - "bin/gsd-loop.test.js"
  modified:
    - "bin/gsd-loop.sh"
decisions:
  - "Use readlink loop for symlink resolution: Standard bash pattern, works on both macOS and Linux without external dependencies"
  - "Use node:test over external frameworks: Built-in, no dependencies, same pattern as gsd-tools.test.js"
  - "Use find instead of ls glob: Avoids pipefail errors when no log files exist"
metrics:
  duration: 44
  completed_date: "2026-02-11"
  tasks_completed: 2
  files_created: 1
  files_modified: 1
  tests_added: 9
  commits: 2
one-liner: "Made gsd-loop.sh globally installable via symlink with automated test coverage"
---

# Phase 03 Plan 02: CLI Installation and Testing Summary

**Completed:** 2026-02-11
**Duration:** 44 minutes
**Commits:** 2 (8e1643a3, 5fd082bb)

## Objective Achieved

Made gsd-loop.sh work correctly when invoked via symlink and added comprehensive automated test coverage. The script can now be installed globally via `~/.local/bin/gsd-loop` and works identically whether invoked directly or through a symlink.

## Tasks Completed

### Task 1: Symlink-safe directory resolution and install instructions (8e1643a3)

**Changes:**
- Replaced simple SCRIPT_DIR detection with readlink-based symlink resolution loop
- Added INSTALLATION section to --help output with symlink setup instructions
- Script now follows symlink chain to find actual script location for sourcing lib files

**Implementation:**
```bash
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
```

### Task 2: Automated test suite with Node.js test framework (5fd082bb)

**Test Coverage (9 tests, all passing):**
1. --help flag shows usage and exits with code 0
2. --help works via symlink
3. Exits with error when STATE.md missing
4. Unknown flag exits with error
5. --dry-run shows prompt without executing
6. --max-iterations flag is accepted and displayed
7. Main script has valid bash syntax
8. state-parser.sh has valid bash syntax
9. prompt-builder.sh has valid bash syntax

**Test Infrastructure:**
- Uses Node.js `node:test` framework (no external dependencies)
- Helper functions: `createTempProject()`, `cleanup()`, `run()`
- Tests create isolated tmp directories for each test case
- Follows same pattern as `get-shit-done/bin/gsd-tools.test.js`

## Deviations from Plan

### Auto-fixed Issues (Rule 1 - Bug)

**1. [Rule 3 - Blocking Issue] Fixed exit code bug with log file counting**
- **Found during:** Task 2 - Test development
- **Issue:** Script was exiting with code 1 instead of 0 in dry-run mode. The `ls -1 "$LOG_DIR"/*.log` command failed when no log files existed, and with `set -o pipefail`, this caused the entire script to exit with error code 1, preventing the exit code case statement from executing.
- **Fix:** Replaced `ls -1 "$LOG_DIR"/*.log 2>/dev/null | wc -l` with `find "$LOG_DIR" -maxdepth 1 -name "*.log" -type f 2>/dev/null | wc -l`. The `find` command succeeds even when no files match, returning an empty list that `wc -l` counts as 0.
- **Files modified:** bin/gsd-loop.sh (line 336)
- **Commit:** Included in 5fd082bb
- **Impact:** This bug was critical - it caused all test invocations to fail with exit code 1, making the test suite impossible to pass. The fix was necessary to complete Task 2.

## Verification Results

All verification checks passed:

1. ✓ `bash -n bin/gsd-loop.sh` - No syntax errors
2. ✓ Symlink test - Script works when invoked via symlink
3. ✓ `--help` includes INSTALLATION section
4. ✓ `node --test bin/gsd-loop.test.js` - All 9 tests pass
5. ✓ `grep 'readlink' bin/gsd-loop.sh` - Symlink resolution present
6. ✓ `grep 'node:test' bin/gsd-loop.test.js` - Correct test framework used

## Key Decisions

**1. Symlink resolution pattern**
- Used standard bash readlink loop instead of `realpath` command
- **Rationale:** `realpath` not available by default on all macOS versions
- **Pattern:** Works on bash 3.2+ (macOS default) and all Linux distributions

**2. Test framework choice**
- Used Node.js built-in `node:test` framework
- **Rationale:** No external dependencies, consistent with existing `gsd-tools.test.js`
- **Alternative considered:** bats-core (rejected - adds external dependency)

**3. Installation approach**
- Provided manual symlink instructions in --help
- **Rationale:** Simple, transparent, gives users control
- **Future consideration:** Could add `install.js` wrapper if users request it

## Impact

**CLI Usability:**
- Users can now run `gsd-loop` from anywhere after symlinking to ~/.local/bin
- --help provides clear installation and uninstall instructions
- Script behavior is identical whether invoked directly or via symlink

**Testing Infrastructure:**
- Comprehensive CLI behavior coverage (9 tests)
- Fast test execution (~350ms for full suite)
- Catches syntax errors and basic functionality issues
- Provides confidence for future changes to gsd-loop.sh

**Code Quality:**
- Fixed critical exit code bug that would have affected production usage
- Improved robustness with find instead of ls glob pattern

## Files Created

- **bin/gsd-loop.test.js** (262 lines) - Automated test suite for gsd-loop.sh CLI behavior

## Files Modified

- **bin/gsd-loop.sh** - Added symlink resolution (11 lines), INSTALLATION section (9 lines), log counting fix (1 line)

## Test Results

```
$ node --test bin/gsd-loop.test.js
TAP version 13
ok 1 - --help flag (2/2 tests passed)
ok 2 - error handling (2/2 tests passed)
ok 3 - --dry-run flag (1/1 tests passed)
ok 4 - --max-iterations flag (1/1 tests passed)
ok 5 - bash syntax validation (3/3 tests passed)
1..5
# tests 9
# suites 5
# pass 9
# fail 0
# duration_ms 353
```

## Self-Check: PASSED

**Created files:**
- FOUND: bin/gsd-loop.test.js

**Modified files:**
- FOUND: bin/gsd-loop.sh (symlink resolution, INSTALLATION section, log count fix)

**Commits:**
- FOUND: 8e1643a3 (feat(03-02): add symlink-safe directory resolution and install instructions)
- FOUND: 5fd082bb (feat(03-02): add automated test suite with Node.js test framework)

**Verification:**
- ✓ All 6 verification checks passed
- ✓ All 9 tests passing
- ✓ Script works via symlink
- ✓ Installation instructions in --help
- ✓ No external dependencies added

## Next Steps

This plan is complete. Ready to proceed to:
- **03-03-PLAN.md** - TBD (final Phase 3 plan)
