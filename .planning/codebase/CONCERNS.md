# Codebase Concerns

**Analysis Date:** 2026-02-10

## Tech Debt

**Silent error swallowing in gsd-tools:**
- Issue: Multiple try-catch blocks silently return empty results or null without logging errors, making debugging difficult
- Files: `get-shit-done/bin/gsd-tools.js` (lines 150-152, 173-205, 211-217, 223-240, 522-547, 560-565)
- Impact: Failed file reads, JSON parse errors, and git operations fail silently. Users see "no data found" instead of actual error messages
- Fix approach: Replace catch blocks that use empty catch (`catch {}`) with logged warnings. Add `--verbose` flag to gsd-tools to print errors to stderr when needed

**Bare shell escaping in execSync calls:**
- Issue: Git commands use manual string escaping with regex test, not shell-safe APIs
- Files: `get-shit-done/bin/gsd-tools.js` lines 224-227, 212
- Impact: Complex commit messages or paths with special characters could break git operations or be interpreted unexpectedly
- Fix approach: Use git library (e.g., `simple-git`) instead of shell escaping, or use execSync with array form and stdio buffering

**Fragile YAML/Frontmatter parsing:**
- Issue: Custom regex-based YAML parser at `get-shit-done/bin/gsd-tools.js` lines 252-290 handles basic cases but doesn't support nested arrays, anchors, or complex types
- Files: `get-shit-done/bin/gsd-tools.js`
- Impact: Plans with complex frontmatter (multi-line strings, nested arrays) fail to parse correctly. Future schema changes could break parsing
- Fix approach: Depend on lightweight YAML library (`yaml` or `js-yaml`) instead of regex parsing

**Synchronous file I/O blocks entire CLI:**
- Issue: All fs operations use sync APIs (readFileSync, writeFileSync, rmSync) throughout codebase
- Files: `bin/install.js`, `get-shit-done/bin/gsd-tools.js`
- Impact: Large installations or manifests cause UI freezes. Cannot show progress for long operations
- Fix approach: Migrate to async operations for manifest generation and bulk file operations. Keep install.js sync for startup simplicity

**Monolithic gsd-tools file (4597 lines):**
- Issue: Single JavaScript file contains all CLI commands, parsing functions, and helpers with no module separation
- Files: `get-shit-done/bin/gsd-tools.js`
- Impact: File is difficult to navigate, test in isolation, and maintain. Adding new commands requires understanding full codebase
- Fix approach: Split into modules: `lib/commands/`, `lib/parsers/`, `lib/git/`, `lib/utils/` with index entry point

**Manifest-based patching system fragility:**
- Issue: Local patch preservation relies on SHA256 hashes in `gsd-file-manifest.json`. If user modifies GSD files during installation, hashes won't match
- Files: `bin/install.js` lines 1140-1241
- Impact: User modifications get backed up but can't be reliably reapplied if they contradict new file structure
- Fix approach: Add timestamp-based conflict detection and prompt user on patch reapply rather than silent merge attempt

## Known Bugs

**Fixed in v1.18.0 but worth monitoring:**
- Windows SessionStart hook spawning race condition - fixed with detached process spawning
- HEREDOC git commits on Windows - replaced with literal newlines
- Files: `bin/install.js` (session start hook construction), various workflow files
- Current risk: Medium - if hook behavior changes, Windows users affected first

**Statusline config path migration (Issue #330):**
- Symptoms: Old `statusline.js` references in settings.json weren't updated during install
- Files: `bin/install.js` lines 754-764
- Current: Covered by `cleanupOrphanedHooks()` function, updated on every install
- Risk: Low - migration path in place, but only activates if hooks section exists

**JSONC parsing robustness (Issue #474):**
- Symptoms: opencode.json with comments or trailing commas would corrupt on save
- Files: `bin/install.js` lines 974-1028
- Current fix: Inline JSONC parser added that handles comments, BOM, trailing commas
- Risk: Low - validated on OpenCode configs, but custom JSONC files might have edge cases

## Security Considerations

**File system writes during install:**
- Risk: `bin/install.js` uses `fs.rmSync(destDir, { recursive: true })` and `fs.writeFileSync()` to copy 100+ files from package to user config. Could overwrite user data if paths are incorrect
- Files: `bin/install.js` lines 654-691, 1353-1360
- Current mitigation: Path validation via `getGlobalDir()` and `getDirName()`. Installation aborted if verification fails
- Recommendations: Add pre-flight check that target directory is under `~/.claude/`, `~/.config/opencode/`, or `~/.gemini/`. Warn user before removing existing installations

**Git command injection via commit messages:**
- Risk: User-provided commit messages passed to `execSync('git ...')` could contain backticks or shell metacharacters
- Files: `get-shit-done/bin/gsd-tools.js` lines 224-227
- Current mitigation: Escaping via single quotes with `replace(/'/g, "'\\''")`, but relies on regex validation at line 225
- Recommendations: Use git library instead of shell commands, or use git's `--message` flag with array form of execSync

**No input validation on phase/plan numbers:**
- Risk: Phase operations accept strings that get used in directory creation without sanitization
- Files: `get-shit-done/bin/gsd-tools.js` - phase operations (cmdPhaseAdd, cmdPhaseRemove, etc.)
- Current mitigation: Path.join() prevents directory traversal, but arbitrary characters could cause issues
- Recommendations: Validate phase format matches `/^\d+(\.\d+)?$/` before any file operations

**API keys potentially logged in error messages:**
- Risk: If Brave search or external API calls fail, error objects might contain auth headers
- Files: `get-shit-done/bin/gsd-tools.js` lines 3700+ (websearch command)
- Current mitigation: Try-catch blocks don't expose error details in output
- Recommendations: Sanitize error objects before logging. Add rule to never include `Authorization`, `X-API-Key`, etc. in error messages

## Performance Bottlenecks

**Repeated git check-ignore calls:**
- Problem: `isGitIgnored()` executes full `git check-ignore` command for every file checked during phase validation
- Files: `get-shit-done/bin/gsd-tools.js` line 210-220
- Cause: No caching of gitignore state. Worst case: O(n) git invocations for n files
- Improvement path: Load `.gitignore` once at startup, parse with library (e.g., `ignore` package), cache result. Only refresh on .gitignore timestamp change

**Manifest generation reads files twice:**
- Problem: `generateManifest()` and `writeManifest()` both walk directory tree and compute SHA256 hashes
- Files: `bin/install.js` lines 1154-1200
- Cause: Called separately during install - could be merged into single pass
- Improvement path: Combine hash generation with manifest writing. Stream large files instead of loading fully into memory

**Roadmap analysis re-parses files for every phase:**
- Problem: `cmdRoadmapAnalyze()` reads and parses ROADMAP.md, then reads every phase directory separately
- Files: `get-shit-done/bin/gsd-tools.js` (roadmap commands)
- Cause: No streaming or incremental parsing. Re-reads ROADMAP.md for each operation
- Improvement path: Cache ROADMAP.md state. Implement incremental updates (parse once, modify in place)

**State snapshot does multiple regex scans:**
- Problem: `cmdStateSnapshot()` runs 10+ regex patterns against full STATE.md content sequentially
- Files: `get-shit-done/bin/gsd-tools.js` lines 1844-1900+
- Cause: Each field extracted with separate regex.match() call
- Improvement path: Single pass with one regex that captures all fields, or switch to YAML parsing

**History digest traverses phases directory twice:**
- Problem: Reads directory structure, then reads/parses each SUMMARY.md separately
- Files: `get-shit-done/bin/gsd-tools.js` lines 667-750
- Cause: Phase directories enumerated once, then summaries enumerated per phase
- Improvement path: Use walkSync pattern to combine directory traversal with file reading

## Fragile Areas

**Custom YAML parser vs. schema changes:**
- Files: `get-shit-done/bin/gsd-tools.js` lines 252-290
- Why fragile: Regex patterns for frontmatter extraction assume specific key formats. If agents start using nested structures or multiline strings, parsing breaks silently
- Safe modification: Before changing any frontmatter schema in agents or commands, add test cases to gsd-tools.test.js. Test multiline values, nested arrays, special characters
- Test coverage: gsd-tools.test.js has 22 tests but mostly for high-level commands. Frontmatter parser has no direct tests

**Phase numbering normalization:**
- Files: `get-shit-done/bin/gsd-tools.js` lines 243-250
- Why fragile: `normalizePhaseName()` assumes `\d+(\.\d+)?` format. Phase operations build new phase numbers but don't validate consistency
- Safe modification: Add validation that phase number is always `\d+(\.\d+)?` after any operation. Add phase consistency check in `cmdValidateConsistency()`
- Test coverage: Phase operations have basic tests, but no tests for edge cases (phase 99 -> 100, decimal overflow)

**Orphaned file cleanup logic:**
- Files: `bin/install.js` lines 697-767
- Why fragile: Hardcoded list of orphaned files at lines 698-701 and 716-722. If hooks are renamed again without updating this list, old files accumulate
- Safe modification: Add migration metadata to package.json (e.g., `"migrations": { "v1.9.0": ["statusline.js"] }`). Reference during cleanup
- Test coverage: No test coverage for orphaned file cleanup

**Attribution setting caching:**
- Files: `bin/install.js` lines 198-242
- Why fragile: `getCommitAttribution()` caches per-runtime settings in map, but cache persists across multiple install() calls. If settings.json is modified between runtimes, second runtime gets stale cache
- Safe modification: Either clear cache between runtimes, or read settings fresh each time (performance cost is minimal)
- Test coverage: No test for multi-runtime scenarios

**JSONC parser edge cases:**
- Files: `bin/install.js` lines 974-1028
- Why fragile: Custom JSONC parser handles comments and trailing commas but not:
  - JSONC line continuations (backslash at end of line)
  - Unicode escape sequences like `\uXXXX`
  - Multiple colons in values (e.g., URLs)
- Safe modification: Test with real opencode.json files from users. Add unit tests for each supported JSONC feature
- Test coverage: No unit tests for parseJsonc function

## Scaling Limits

**Install file manifest size:**
- Current capacity: 1000+ files
- Limit: At 2000+ files, manifest.json becomes large (>1MB), hash computation slow
- Scaling path: Use incremental hashing (only hash modified files), or implement tree-based hash aggregation

**GSD commands directory depth:**
- Current capacity: 3 levels deep (e.g., commands/gsd/debug/start.md)
- Limit: 4+ levels cause issues with `copyFlattenedCommands()` and OpenCode's flat command structure
- Scaling path: Refactor to command registry instead of file-based discovery

**Phase history in STATE.md:**
- Current capacity: ~50 decision entries before STATE.md becomes unwieldy (>10KB)
- Limit: Agents read entire STATE.md into memory for field extraction
- Scaling path: Archive old decisions to STATE-ARCHIVE.md, keep recent 20 in current STATE.md

**Concurrent hook execution:**
- Current capacity: 1 statusline hook + 1 update check hook
- Limit: Adding more hooks causes sequential delays in SessionStart initialization
- Scaling path: Parallelize hook execution (with timeout guards)

## Dependencies at Risk

**No direct production dependencies:**
- Risk: Good news - GSD has zero production dependencies, reducing supply chain risk
- Impact: Long-term stability high, but means custom implementations of complex tasks
- Migration plan: If YAML parsing or git operations become too complex, add lightweight single-purpose deps (e.g., `yaml@2.x`, `simple-git`)

**Development dependency: esbuild:**
- Risk: Used only for hook bundling, no security risk but kept minimal
- Current: esbuild ^0.24.0 in package.json
- Recommendation: Pin to specific version if production stability is concern

## Missing Critical Features

**No rollback mechanism for failed installs:**
- Problem: If installation fails mid-way, old files are already deleted. User left with broken installation
- Blocks: Clean recovery from install failures
- Solution: Implement two-phase commit (verify all files first, then install). Create backup before removing old files

**No version compatibility check:**
- Problem: Agents/commands assume specific gsd-tools version. No way to detect breaking changes after update
- Blocks: Safe multi-version installations in monorepos
- Solution: Add VERSION file check in agents. If gsd-tools VERSION doesn't match expected, warn user

**No command version pinning:**
- Problem: Commands can only reference latest agent versions. Can't pin to specific agent for reproducibility
- Blocks: Reproducible builds across team members
- Solution: Add VERSION comment to each command (e.g., `<!-- gsd-agent-version: 1.18.0 -->`)

**No audit trail for automated decisions:**
- Problem: GSD tools run autonomously but don't log what operations were performed
- Blocks: Understanding why a phase was removed or file modified
- Solution: Add audit log to `.planning/.audit-log.json` with timestamp, command, user, result

## Test Coverage Gaps

**No installation integration tests:**
- What's not tested: Full `npm install && get-shit-done-cc --claude --global` flow on different OS
- Files: `bin/install.js` (no test file exists)
- Risk: Regressions in install process not caught until release
- Priority: High - install is first user interaction

**No Windows path handling tests:**
- What's not tested: Backslash paths, forward slash conversion, tilde expansion on Windows
- Files: `bin/install.js` lines 160-165, 171-175
- Risk: Windows users hit "path not found" errors without notice
- Priority: High - affects 30% of user base

**Frontmatter parser no direct unit tests:**
- What's not tested: Edge cases (multiline, nested arrays, special chars in values)
- Files: `get-shit-done/bin/gsd-tools.js` lines 252-290
- Risk: Agents break when schema changes
- Priority: Medium - covered indirectly by command tests

**Git operations no mock/fixture tests:**
- What's not tested: execGit() with various git error scenarios, commit message escaping
- Files: `get-shit-done/bin/gsd-tools.js` lines 222-241
- Risk: Git errors propagate unexpectedly, shell injection undetected
- Priority: Medium-High - affects all plan commits

**JSONC parser no edge case tests:**
- What's not tested: Comments in different positions, trailing commas in arrays, Unicode escapes
- Files: `bin/install.js` lines 974-1028
- Risk: OpenCode installations break silently on valid-looking configs
- Priority: Medium - only affects OpenCode installations

**Phase operations no decimal conflict tests:**
- What's not tested: Insert/remove operations that conflict with existing phases
- Files: `get-shit-done/bin/gsd-tools.js` (phase commands)
- Risk: Roadmap corruption from race conditions or bad phase math
- Priority: Medium - edge case but data-critical

---

*Concerns audit: 2026-02-10*
