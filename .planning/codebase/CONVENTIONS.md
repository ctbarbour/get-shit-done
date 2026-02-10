# Coding Conventions

**Analysis Date:** 2026-02-10

## Naming Patterns

**Files:**
- Kebab-case for Node.js scripts: `gsd-tools.js`, `gsd-check-update.js`, `gsd-statusline.js`
- Kebab-case for CLI commands: `build-hooks.js`, `install.js`
- File names match their primary purpose: `gsd-tools.test.js` for tests

**Functions:**
- camelCase for all functions: `expandTilde()`, `getGlobalDir()`, `copyWithPathReplacement()`, `verifyInstalled()`
- Helper functions prefixed clearly: `getOpencodeGlobalDir()`, `parseConfigDirArg()`, `convertToolName()`
- Single responsibility per function with descriptive names: `cleanupOrphanedFiles()`, `processAttribution()`

**Variables:**
- camelCase for regular variables: `selectedRuntimes`, `targetDir`, `locationLabel`
- UPPER_SNAKE_CASE for constants: `HOOKS_DIR`, `DIST_DIR`, `PATCHES_DIR_NAME`, `MANIFEST_NAME`, `HOOKS_TO_COPY`
- Constant dictionaries use descriptive names: `colorNameToHex`, `claudeToOpencodeTools`, `claudeToGeminiTools`

**Classes/Objects:**
- Constructor functions use PascalCase if defined (not found in this codebase)
- Exported objects use descriptive names

## Code Style

**Formatting:**
- 2-space indentation (consistent throughout)
- No auto-formatter configured (no .prettierrc or eslint)
- Manual consistency through code review

**Line Length:**
- Lines often exceed 80 characters, typical max observed: 150+ characters
- No strict line length enforcement

**Linting:**
- No ESLint configuration detected
- No built-in validation tool; relies on runtime testing

**Comments:**
- JSDoc style for complex functions:
  ```javascript
  /**
   * Get the global config directory for a runtime
   * @param {string} runtime - 'claude', 'opencode', or 'gemini'
   * @param {string|null} explicitDir - Explicit directory from --config-dir flag
   */
  ```
- Inline comments explain non-obvious logic: `// Color name to hex mapping for opencode compatibility`
- Section separators use visual dashes: `// ──────────────────────────────────────`

## Import Organization

**Order:**
1. Node.js built-in modules (`fs`, `path`, `os`, `readline`, `crypto`)
2. No external dependencies (zero-dependency design)

**Example from `install.js`:**
```javascript
const fs = require('fs');
const path = require('path');
const os = require('os');
const readline = require('readline');
const crypto = require('crypto');
```

**Path Usage:**
- Absolute paths preferred in production code
- Relative paths in documentation
- Path manipulation via `path.join()` for cross-platform compatibility

## Error Handling

**Patterns:**
- Try-catch blocks for JSON parsing with graceful fallback:
  ```javascript
  try {
    return JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
  } catch {
    return [];
  }
  ```
- Validation via guard clauses before operations:
  ```javascript
  if (!fs.existsSync(filePath)) {
    return []; // Safe default
  }
  ```
- Error messages to stderr via `console.error()`
- Exit codes for CLI failures: `process.exit(1)` for errors, `process.exit(0)` for success

**No Exception Throwing:**
- Functions return empty objects/arrays on errors rather than throwing
- Allows graceful degradation when optional files missing

## Logging

**Framework:** console (built-in)

**Patterns:**
- Color-coded output for CLI readability:
  ```javascript
  const cyan = '\x1b[36m';
  const green = '\x1b[32m';
  const yellow = '\x1b[33m';
  const dim = '\x1b[2m';
  console.log(`  ${green}✓${reset} Installed commands/gsd`);
  ```
- Status indicators: `✓` for success, `✗` for failure, `⚠` for warnings
- Progress via console.log with indentation: `  ${green}✓${reset} ...`
- Structured output via JSON when needed: `console.log(JSON.stringify(output))`

## Function Design

**Size:** Functions range 5-150 lines; most under 50
- Complex operations broken into smaller helpers
- Example: `install()` at line 1269 is 220 lines due to many sequential steps, but each step is a separate function call

**Parameters:**
- Positional parameters preferred
- Optional parameters at end with default values: `function install(isGlobal, runtime = 'claude')`
- No parameter destructuring observed

**Return Values:**
- Explicit object returns for structured data:
  ```javascript
  return { success: true, output: result.trim() };
  return { settingsPath, settings, statuslineCommand, runtime };
  ```
- Empty arrays `[]` or objects `{}` for missing data instead of null
- Null used specifically when removal is meaningful: `attribution === null` to remove Co-Authored-By

## Module Design

**Exports:**
- Scripts use `#!/usr/bin/env node` shebang for CLI execution
- No module.exports; scripts execute directly
- Shared utility functions defined at module scope before usage

**Code Organization:**
- Helper functions defined before use (top-down)
- Main execution logic at bottom of file
- Related functions grouped: install functions together, path conversion functions together

**Cross-File Dependencies:**
- `bin/install.js`: Standalone, requires `../package.json` only
- `get-shit-done/bin/gsd-tools.js`: Standalone CLI tool
- `scripts/build-hooks.js`: Simple utility, no dependencies

## String Handling

**Path Strings:**
- Use forward slashes internally for consistency: `.replace(/\\/g, '/')`
- `path.join()` for file operations
- Tilde expansion via helper: `expandTilde()` to convert `~/` to home directory

**Multiline Strings:**
- Template literals for long content
- String concatenation for banner/help text:
  ```javascript
  const banner = '\n' +
    cyan + '   ██████╗ ███████╗██████╗\n' +
    ...
  ```

**Special Characters:**
- ANSI color codes inline: `\x1b[36m` for cyan
- Escaped regex: `\/gsd:/g` as `\/gsd-/g`
- JSON.stringify for safe output: `${JSON.stringify(description)}`

## Configuration

**Environment Variables:**
- Read via `process.env`: `process.env.CLAUDE_CONFIG_DIR`, `process.env.XDG_CONFIG_HOME`
- Priority order enforced in code (documented in comments)
- Home directory expansion before use

**Defaults:**
- Hardcoded defaults for missing env vars
- No separate config file for conventions (behavior is inline)

---

*Convention analysis: 2026-02-10*
