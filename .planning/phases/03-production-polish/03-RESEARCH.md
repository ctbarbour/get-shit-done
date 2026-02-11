# Phase 3: Production Polish - Research

**Researched:** 2026-02-11
**Domain:** Bash scripting - CLI tooling, logging infrastructure, and test coverage
**Confidence:** HIGH

## Summary

Phase 3 transforms the working autonomous loop into a production-ready CLI tool with professional logging, flexible command-line interface, and test coverage. The core technical challenges are: (1) per-iteration log capture without breaking real-time feedback, (2) making the script globally accessible via symlink or PATH, and (3) testing bash scripts with existing zero-dependency infrastructure.

Research reveals standard approaches for each requirement: `tee` for dual logging to file and stdout, bash process substitution for capturing output streams, symlinks to /usr/local/bin or ~/.local/bin for global installation, and either inline verification tests or bats-core framework for comprehensive testing. All approaches are compatible with bash 3.2 on macOS and maintain the project's zero-external-dependency philosophy.

**Primary recommendation:** Use `tee -a` with process substitution for per-iteration logging, extend existing argument parsing with getopts, create symlink installer, and leverage Node.js `node:test` framework for bash script testing (consistent with existing gsd-tools.test.js pattern).

## Standard Stack

### Core Tools (Built-in)

| Tool | Version | Purpose | Why Standard |
|------|---------|---------|--------------|
| tee | POSIX standard | Dual output to file and stdout | Universal Unix tool, handles streaming output, supports append mode |
| bash process substitution | bash 3.2+ | Redirect output to tee without blocking | Available in bash 3.2 on macOS, clean syntax for output capture |
| date | POSIX standard | Timestamp generation for log files | Universal, reliable, supports format specifiers for sortable filenames |
| ln -s | POSIX standard | Symlink creation for global access | Standard approach for CLI tool installation on Unix-like systems |

### Testing Options

| Framework | Version | Purpose | When to Use |
|-----------|---------|---------|-------------|
| Node.js test harness | Built-in (Node 16+) | Execute bash scripts and verify output | Already in use for gsd-tools.test.js, zero new dependencies |
| Inline verification | N/A | Self-testing via --dry-run and bash -n | Lightweight, already partially implemented in existing loop |
| bats-core | Latest (1.4+) | Full-featured bash testing framework | If comprehensive test coverage needed, requires installation |

### Log Format Standards

| Format | Example | Purpose | Sortability |
|--------|---------|---------|-------------|
| ISO-8601 timestamp | 2026-02-11_14-30-45 | Filename-safe, sortable | Excellent - lexicographic sort matches chronological |
| Iteration number | iteration-00042 | Sequential tracking | Good - zero-padded for correct sort |
| Combined format | 2026-02-11_14-30-45_iter-042.log | Both timestamp and sequence | Excellent - sortable and debuggable |

**Installation approach:**
No npm dependencies - use bash script or manual symlink creation. GSD already has install.js pattern for symlink management.

## Architecture Patterns

### Recommended Log Structure
```
.gsd-loop/
├── logs/
│   ├── 2026-02-11_14-30-45_iter-001.log    # First iteration
│   ├── 2026-02-11_14-32-18_iter-002.log    # Second iteration
│   └── 2026-02-11_14-35-03_iter-003.log    # Third iteration
└── latest -> logs/2026-02-11_14-35-03_iter-003.log  # Symlink to most recent
```

### Pattern 1: Per-Iteration Logging with tee

**What:** Capture Claude's output to timestamped file while preserving real-time terminal output

**When to use:** OBSV-01 requirement - every iteration needs persistent log

**Example:**
```bash
# From Ralph's approach - using process substitution
ITERATION_LOG="${LOG_DIR}/$(date '+%Y-%m-%d_%H-%M-%S')_iter-$(printf '%03d' $iteration).log"

# Capture claude output to both file and stdout
claude -p "$prompt" 2>&1 | tee -a "$ITERATION_LOG"
```

**Key details:**
- `tee -a` appends to file while writing to stdout
- `2>&1` merges stderr into stdout so all output is captured
- Process substitution `>(tee file)` works in bash 3.2+
- Zero-padded iteration number ensures correct lexicographic sort

### Pattern 2: Exit Summary with Structured Output

**What:** Print comprehensive summary on all exit paths (success, error, interrupt, max iterations)

**When to use:** OBSV-02 requirement - user needs clear final status

**Example:**
```bash
# Current implementation pattern (from gsd-loop.sh cleanup function)
log() {
    echo "[GSD-LOOP $(date '+%H:%M:%S')] $*"
}

# Exit summary - called on all exit paths
print_exit_summary() {
    echo ""
    log "=== GSD Loop Summary ==="
    log "Iterations completed: $iteration"
    log "Exit reason: $exit_reason"
    log "Circuit breaker: $consecutive_no_progress/$CB_NO_PROGRESS_THRESHOLD no-progress"
    log "Final state: Phase $GSD_PHASE_NUMBER, Status: $GSD_STATUS"

    if [ -n "$ITERATION_LOG" ]; then
        log "Latest log: $ITERATION_LOG"
    fi
}
```

### Pattern 3: Global CLI Installation via Symlink

**What:** Make script accessible as `gsd-loop` command from anywhere

**When to use:** CLI-01 requirement - global command availability

**Example:**
```bash
# Option 1: User-local installation (no sudo)
mkdir -p "$HOME/.local/bin"
ln -sf "$(pwd)/bin/gsd-loop.sh" "$HOME/.local/bin/gsd-loop"
# User must ensure ~/.local/bin is in PATH

# Option 2: System-wide installation (requires sudo)
sudo ln -sf "$(pwd)/bin/gsd-loop.sh" /usr/local/bin/gsd-loop

# Option 3: Already in GSD install.js pattern
# GSD's install.js creates symlinks for workflows in ~/.claude/
# Could extend to create gsd-loop symlink automatically
```

**Best practice from research:**
- Use absolute paths for symlink target (avoid relative paths)
- Use `ln -sf` to force-overwrite existing symlinks
- Prefer user-local (~/.local/bin) over system (/usr/local/bin) for development tools
- Verify target is executable before creating symlink

### Pattern 4: Argument Parsing with getopts

**What:** Parse CLI flags consistently with bash built-in getopts

**When to use:** CLI-02 and OBSV-03 requirements - flexible configuration

**Example:**
```bash
# Already implemented in gsd-loop.sh (manual parsing)
# Could be enhanced with getopts for better error handling

while getopts ":hvm:d-:" opt; do
    case "$opt" in
        h) print_usage; exit 0 ;;
        v) VERBOSE=true ;;
        m) MAX_ITERATIONS="$OPTARG" ;;
        d) DRY_RUN=true ;;
        -) # Long options via --
            case "${OPTARG}" in
                help) print_usage; exit 0 ;;
                verbose) VERBOSE=true ;;
                max-iterations) MAX_ITERATIONS="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
                dry-run) DRY_RUN=true ;;
                *) echo "Unknown option: --${OPTARG}"; exit 1 ;;
            esac
            ;;
        :) echo "Option -$OPTARG requires an argument"; exit 1 ;;
        \?) echo "Unknown option: -$OPTARG"; exit 1 ;;
    esac
done
```

**Note:** Current manual parsing in gsd-loop.sh works fine. getopts primarily adds short-option support (-v vs --verbose) which is optional for v1.

### Anti-Patterns to Avoid

- **Buffering output with > redirect only:** Breaks real-time feedback, defeats OBSV-03 verbose mode
- **Hard-coded log paths:** Use $LOG_DIR variable for flexibility
- **Ignoring stderr:** Always capture both stdout and stderr (2>&1) for complete debugging context
- **Relative symlinks:** Breaks when script is invoked from different directory
- **Missing exit summaries:** Every exit path (success, error, signal) must call summary function

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Per-iteration logging | Custom file redirection with exec | tee with process substitution | Handles dual output, append mode, signal safety |
| Timestamped filenames | Manual date string formatting | date '+%Y-%m-%d_%H-%M-%S' | POSIX standard, sortable, no edge cases |
| Argument parsing | String manipulation on $@ | Current manual parsing or getopts | Built-in, handles edge cases, standard conventions |
| Symlink management | cp or mv scripts | ln -s with absolute paths | Doesn't duplicate file, updates propagate automatically |
| Test framework | Custom assert functions | Node.js test or bats-core | Mature, TAP output, existing patterns in project |

**Key insight:** For bash scripting, "standard library" is POSIX utilities - don't reinvent tee, ln, or date. These are battle-tested across decades and billions of invocations.

## Common Pitfalls

### Pitfall 1: tee Breaking on Signals

**What goes wrong:** When loop receives SIGINT, tee continues writing causing "Broken pipe" errors and corrupted logs

**Why it happens:** tee is a separate process in pipeline - doesn't receive cleanup signal

**How to avoid:**
- Trap SIGPIPE and handle gracefully: `trap '' PIPE`
- Use `set +e` around claude invocation to prevent exit on tee errors
- Close log file cleanly in cleanup() handler

**Warning signs:** "Broken pipe" errors on Ctrl+C, truncated final log entry

### Pitfall 2: Log File Name Collisions

**What goes wrong:** Multiple loops run in same second create same filename, overwriting logs

**Why it happens:** Timestamp granularity (seconds) insufficient for rapid iterations

**How to avoid:**
- Include iteration number in filename (already planned): `iter-$(printf '%03d' $iteration)`
- Consider adding PID for true uniqueness: `$(date '+%Y-%m-%d_%H-%M-%S')_$$_iter-001.log`
- OR use millisecond precision if date supports it (not POSIX standard)

**Warning signs:** Missing iteration logs, non-sequential log counts

### Pitfall 3: Symlink Target Changes After Installation

**What goes wrong:** User moves repository after installing symlink, command breaks with "No such file or directory"

**Why it happens:** Symlink uses absolute path to current location, not dynamic resolution

**How to avoid:**
- Document in README that moving repo requires reinstall
- OR create wrapper script in /usr/local/bin that finds repo via marker file
- OR install actual script (not symlink) - trades simplicity for durability

**Warning signs:** Command works after install, breaks after git pull in different directory

### Pitfall 4: Verbose Mode Performance Impact

**What goes wrong:** --verbose flag causes 2x slowdown by duplicating all output

**Why it happens:** tee writes to both terminal and file; verbose mode adds extra logging

**How to avoid:**
- Make verbose conditional: only log prompt when VERBOSE=true
- Don't duplicate claude's output - it's already going to tee
- Verbose should add metadata (iteration count, state hash), not echo existing output

**Warning signs:** Loop takes significantly longer with --verbose, terminal spammed with duplicate lines

### Pitfall 5: Test Coverage Theater

**What goes wrong:** Tests pass but don't verify actual loop behavior - just syntax checks

**Why it happens:** Testing bash scripts is hard; easy to write tests that always pass

**How to avoid:**
- Test actual execution paths: create mock STATE.md, verify loop advances through states
- Test error conditions: simulate STATE.md parse failures, verify exit codes
- Integration tests: full loop execution with mocked claude command
- Don't just test --dry-run - test real invocations with test harness

**Warning signs:** 100% test coverage but bugs in production, tests never fail even with broken code

## Code Examples

Verified patterns from existing codebase and research:

### Per-Iteration Log Capture (OBSV-01)

```bash
# From: Research on tee patterns, adapted from Ralph's approach
# Source: https://www.baeldung.com/linux/bash-parse-command-line-arguments

# Step 1: Generate timestamped log filename with iteration number
ITERATION_LOG="${LOG_DIR}/$(date '+%Y-%m-%d_%H-%M-%S')_iter-$(printf '%03d' $iteration).log"

# Step 2: Invoke claude with output redirected to both file and stdout
# 2>&1 merges stderr into stdout so all output is captured
# tee -a appends to file (preserves existing content if re-run)
claude -p "$prompt" 2>&1 | tee -a "$ITERATION_LOG"
claude_exit_code=${PIPESTATUS[0]}  # Capture claude's exit code, not tee's

# Step 3: Create 'latest' symlink for easy access to most recent log
ln -sf "$ITERATION_LOG" "${LOG_DIR}/latest.log"
```

### Enhanced Exit Summary (OBSV-02)

```bash
# From: Existing gsd-loop.sh cleanup() and exit summary
# Enhanced with log file reference

print_exit_summary() {
    echo ""
    log "=== GSD Loop Summary ==="
    log "Iterations completed: $iteration"
    log "Exit reason: $exit_reason"
    log "Circuit breaker: $consecutive_no_progress/$CB_NO_PROGRESS_THRESHOLD no-progress"
    log "Final state: Phase $GSD_PHASE_NUMBER, Status: $GSD_STATUS"

    # New: Show where logs are stored
    if [ -d "$LOG_DIR" ]; then
        local log_count=$(ls -1 "$LOG_DIR"/*.log 2>/dev/null | wc -l)
        log "Logs saved: $log_count files in $LOG_DIR/"
        if [ -n "$ITERATION_LOG" ]; then
            log "Latest log: $ITERATION_LOG"
        fi
    fi
}

# Call on all exit paths
trap 'exit_reason="interrupted"; print_exit_summary; exit 130' SIGINT SIGTERM
# ... at end of script
exit_reason="milestone_complete"  # or max_iterations, circuit_breaker, etc.
print_exit_summary
exit 0
```

### Symlink Installation Pattern (CLI-01)

```bash
# From: Research on symlink best practices
# Source: https://gist.github.com/Sithell/49d9fc573572e28d08e690bfb048adaa

install_gsd_loop() {
    local script_path="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/bin/gsd-loop.sh"
    local install_dir="$HOME/.local/bin"
    local symlink_path="$install_dir/gsd-loop"

    # Verify script exists and is executable
    if [ ! -x "$script_path" ]; then
        echo "[ERROR] gsd-loop.sh not found or not executable at: $script_path"
        return 1
    fi

    # Create install directory if needed
    mkdir -p "$install_dir"

    # Create or update symlink (force overwrite)
    ln -sf "$script_path" "$symlink_path"

    echo "[SUCCESS] Installed gsd-loop to $symlink_path"
    echo ""
    echo "Add to PATH if not already present:"
    echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
    echo ""
    echo "Then run: gsd-loop --help"
}

# Could also extend existing bin/install.js to create this symlink
```

### Verbose Mode Implementation (OBSV-03)

```bash
# From: Existing gsd-loop.sh with enhancement for per-iteration detail

# In main loop, before Claude invocation
if [ "$VERBOSE" = "true" ]; then
    log "--- Iteration $iteration Detail ---"
    log "Phase: $GSD_PHASE_NUMBER ($GSD_PHASE_NAME)"
    log "Status: $GSD_STATUS"
    log "Progress: $GSD_PROGRESS%"
    log "Action: $action"
    log "State hash: $(get_state_hash)"
    log "Log file: $ITERATION_LOG"
    echo ""
    log "Prompt to be sent:"
    echo "$prompt" | sed 's/^/  | /'  # Indent for readability
    echo ""
fi

# After Claude invocation
if [ "$VERBOSE" = "true" ]; then
    log "Claude exit code: $claude_exit_code"
    log "State hash after: $(get_state_hash)"
    log "Output saved to: $ITERATION_LOG"
    echo ""
fi
```

### Test Pattern with Node.js

```javascript
// From: Existing get-shit-done/bin/gsd-tools.test.js pattern
// Adapted for testing gsd-loop.sh

const { test, describe } = require('node:test');
const assert = require('node:assert');
const { execSync } = require('child_process');
const fs = require('fs');
const path = require('path');

describe('gsd-loop.sh', () => {
  test('--help flag shows usage', () => {
    const output = execSync('./bin/gsd-loop.sh --help', { encoding: 'utf-8' });
    assert.ok(output.includes('Usage:'), 'Help output should include Usage section');
    assert.ok(output.includes('--verbose'), 'Help should document --verbose flag');
    assert.ok(output.includes('--max-iterations'), 'Help should document --max-iterations flag');
  });

  test('--dry-run shows next action without executing', () => {
    // Requires STATE.md fixture
    const tmpDir = fs.mkdtempSync('/tmp/gsd-loop-test-');
    fs.mkdirSync(path.join(tmpDir, '.planning'));
    fs.writeFileSync(path.join(tmpDir, '.planning/STATE.md'), `
Phase: 1 of 3 (Test Phase)
Plan: Test Plan
Status: Ready to plan
Progress: [░░░░░░░░░░] 0%
`);

    const output = execSync('./bin/gsd-loop.sh --dry-run', {
      cwd: tmpDir,
      encoding: 'utf-8'
    });

    assert.ok(output.includes('DRY RUN'), 'Should indicate dry-run mode');
    assert.ok(output.includes('would invoke claude'), 'Should show what would be executed');

    // Cleanup
    fs.rmSync(tmpDir, { recursive: true });
  });

  test('validates STATE.md exists before running', () => {
    const tmpDir = fs.mkdtempSync('/tmp/gsd-loop-test-');

    try {
      execSync('./bin/gsd-loop.sh --dry-run', { cwd: tmpDir, encoding: 'utf-8' });
      assert.fail('Should have thrown error for missing STATE.md');
    } catch (err) {
      assert.ok(err.stderr.includes('STATE.md not found'), 'Should error on missing STATE.md');
      assert.strictEqual(err.status, 1, 'Should exit with code 1');
    }

    fs.rmSync(tmpDir, { recursive: true });
  });
});
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Manual argument parsing with case statements | getopts for short flags, manual for long | 2020s | Better error handling, standard conventions |
| Background logging with > redirect | tee with process substitution | Always standard | Real-time output + persistent logs |
| Shell script testing with manual execution | Test frameworks (bats, shellspec) | 2010s | Automated CI/CD, regression prevention |
| Global install via sudo cp to /usr/bin | User-local symlink to ~/.local/bin | 2015+ | No sudo required, easy uninstall |

**Deprecated/outdated:**
- **Hard-coding log directory in /var/log:** Modern practice uses project-local .gsd-loop/ for non-system tools
- **Using eval for dynamic prompts:** Security risk, unnecessary - use variables and heredocs
- **Ignoring exit codes in pipelines:** Set -o pipefail or use ${PIPESTATUS[@]} to catch failures

## Open Questions

1. **Should we support log rotation/cleanup?**
   - What we know: Logs accumulate indefinitely in .gsd-loop/logs/
   - What's unclear: User expectations for log retention (keep all? last N? last 24h?)
   - Recommendation: Defer to future phase - document manual cleanup for v1

2. **Global installation: automatic or documented?**
   - What we know: Can extend install.js or provide separate install script
   - What's unclear: User workflow - do they expect `npx get-shit-done-cc` to install gsd-loop?
   - Recommendation: Add to install.js as optional step, document manual symlink approach

3. **Test coverage depth for v1?**
   - What we know: Can test CLI args, dry-run, validation easily; full loop execution harder
   - What's unclear: ROI of comprehensive tests vs inline verification
   - Recommendation: Start with Node.js tests for CLI and validation, defer full integration tests

4. **macOS vs Linux compatibility verification**
   - What we know: Bash 3.2 compatible, POSIX tools used
   - What's unclear: Do we need explicit Linux testing before v1 release?
   - Recommendation: Document macOS as primary, accept bug reports for Linux

## Sources

### Primary (HIGH confidence)

- [Existing codebase](/Users/tucker/src/github.com/gsd-build/get-shit-done/bin/gsd-loop.sh) - Current implementation patterns
- [Existing codebase](/Users/tucker/src/github.com/gsd-build/get-shit-done/bin/lib/state-parser.sh) - State parsing functions
- [Existing codebase](/Users/tucker/src/github.com/gsd-build/get-shit-done/bin/lib/prompt-builder.sh) - Prompt construction
- [Existing tests](/Users/tucker/src/github.com/gsd-build/get-shit-done/get-shit-done/bin/gsd-tools.test.js) - Node.js test pattern
- [Ralph reference](https://github.com/frankbria/ralph-claude-code) - Logging patterns and iteration management

### Secondary (MEDIUM confidence)

- [bats-core documentation](https://github.com/bats-core/bats-core) - Bash testing framework
- [Baeldung - Parse Command Line Arguments in Bash](https://www.baeldung.com/linux/bash-parse-command-line-arguments) - Argument parsing patterns
- [Linux tee Command Guide](https://www.hostinger.com/tutorials/linux-tee-command-with-examples) - tee usage for dual logging
- [Symlink best practices (GitHub Gist)](https://gist.github.com/Sithell/49d9fc573572e28d08e690bfb048adaa) - Installation patterns
- [Timestamped log files (nixCraft)](https://www.cyberciti.biz/tips/shell-scripting-creating-reportlog-file-names-with-date-in-filename.html) - Date format standards

### Tertiary (LOW confidence)

- [Process Substitution (The Engineering Corner)](https://the-engineering-corner.com/bash-in-depth/0026-Process-Substitution.html) - Bash 3.2 compatibility
- [ShellSpec framework](https://shellspec.info/) - Alternative testing approach (not investigated deeply)

## Metadata

**Confidence breakdown:**
- Logging with tee: HIGH - POSIX standard, existing Ralph reference, verified in bash 3.2
- CLI argument parsing: HIGH - Current implementation works, getopts is optional enhancement
- Symlink installation: MEDIUM - Standard approach but installation UX needs design decision
- Testing approach: MEDIUM - Multiple viable options, chose consistency with existing pattern
- Log file format: HIGH - ISO-8601 timestamp is industry standard for sortability

**Research date:** 2026-02-11
**Valid until:** 90 days (bash scripting best practices stable, no fast-moving dependencies)
