# Testing Patterns

**Analysis Date:** 2026-02-10

## Test Framework

**Runner:**
- Node.js built-in `test` module (no external framework)
- Config: None (uses defaults)

**Assertion Library:**
- Node.js built-in `assert` module (`assert.ok()`, `assert.strictEqual()`, `assert.deepStrictEqual()`)

**Run Commands:**
```bash
npm test                    # Run all tests (gsd-tools.test.js)
```

**Test File Location:**
- `get-shit-done/bin/gsd-tools.test.js` - co-located with source `gsd-tools.js`

**Watch Mode:**
- Not configured; manual rerun required

**Coverage:**
- No coverage tool detected
- No target enforced

## Test File Organization

**Location Pattern:**
- Test files co-located with source
- Naming: `{source}.test.js`
- Example: `gsd-tools.js` tested by `gsd-tools.test.js` in same directory

**File Structure:**
```
get-shit-done/bin/
├── gsd-tools.js           # Source
└── gsd-tools.test.js      # Tests
```

## Test Structure

**Suite Organization:**
```javascript
const { test, describe, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert');

describe('history-digest command', () => {
  let tmpDir;

  beforeEach(() => {
    tmpDir = createTempProject();
  });

  afterEach(() => {
    cleanup(tmpDir);
  });

  test('empty phases directory returns valid schema', () => {
    const result = runGsdTools('history-digest', tmpDir);
    assert.ok(result.success, `Command failed: ${result.error}`);

    const digest = JSON.parse(result.output);
    assert.deepStrictEqual(digest.phases, {}, 'phases should be empty object');
  });
});
```

**Patterns:**
- `describe()` groups related tests by command/feature
- `beforeEach()` creates temporary project structure
- `afterEach()` cleans up temp directories
- `test()` runs individual test cases
- Descriptive test names: `'empty phases directory returns valid schema'` (43 character, very descriptive)

## Setup and Teardown

**BeforeEach Pattern:**
```javascript
beforeEach(() => {
  tmpDir = createTempProject();
});

function createTempProject() {
  const tmpDir = fs.mkdtempSync(path.join(require('os').tmpdir(), 'gsd-test-'));
  fs.mkdirSync(path.join(tmpDir, '.planning', 'phases'), { recursive: true });
  return tmpDir;
}
```

**AfterEach Pattern:**
```javascript
afterEach(() => {
  cleanup(tmpDir);
});

function cleanup(tmpDir) {
  fs.rmSync(tmpDir, { recursive: true, force: true });
}
```

## Test Types

**Unit Tests:**
- Scope: Individual CLI commands in isolation
- Approach: Execute command via subprocess, verify JSON output
- Example: `test('empty phases directory returns empty array', () => { ... })`

**Integration Tests:**
- Scope: Command chains and file system interactions
- Approach: Create project structure, run command, verify files created/modified
- Example: `test('removes phase directory and renumbers subsequent', () => { ... })`

**E2E Tests:**
- Not used; subprocess execution to `gsd-tools` command serves as integration layer

## Mocking

**Framework:** Manual file system manipulation (no mock library)

**Patterns - File System Mocking:**
```javascript
// Create test project structure
const phaseDir = path.join(tmpDir, '.planning', 'phases', '01-foundation');
fs.mkdirSync(phaseDir, { recursive: true });
fs.writeFileSync(path.join(phaseDir, '01-01-PLAN.md'), '# Plan');

// Verify file exists
assert.ok(
  fs.existsSync(path.join(tmpDir, '.planning', 'phases', '01-foundation')),
  'directory should be created'
);

// Verify file contents
const content = fs.readFileSync(path.join(tmpDir, '.planning', 'phases', '02-features', '02-01-PLAN.md'), 'utf-8');
assert.ok(content.includes('Task 1'), 'file should be created');
```

**Patterns - Command Execution:**
```javascript
function runGsdTools(args, cwd = process.cwd()) {
  try {
    const result = execSync(`node "${TOOLS_PATH}" ${args}`, {
      cwd,
      encoding: 'utf-8',
      stdio: ['pipe', 'pipe', 'pipe'],
    });
    return { success: true, output: result.trim() };
  } catch (err) {
    return {
      success: false,
      output: err.stdout?.toString().trim() || '',
      error: err.stderr?.toString().trim() || err.message,
    };
  }
}
```

**What to Mock:**
- File system: Create temp directories and test files
- External processes: Execute CLI tools via `execSync`
- Nothing else (no third-party APIs in this codebase)

**What NOT to Mock:**
- File system operations — verify actual behavior
- Process execution — test real command output
- JSON parsing — verify actual output format

## Fixtures and Test Data

**Test Data Pattern:**
```javascript
test('nested frontmatter fields extracted correctly', () => {
  const summaryContent = `---
phase: "01"
name: "Foundation Setup"
dependency-graph:
  provides:
    - "Database schema"
    - "Auth system"
  affects:
    - "API layer"
tech-stack:
  added:
    - "prisma"
    - "jose"
patterns-established:
  - "Repository pattern"
  - "JWT auth flow"
key-decisions:
  - "Use Prisma over Drizzle"
  - "JWT in httpOnly cookies"
---

# Summary content here
`;
  fs.writeFileSync(path.join(phaseDir, '01-01-SUMMARY.md'), summaryContent);
});
```

**Location:**
- Inline in test cases; no separate fixture files
- Raw strings in test code for readability

**Factories:**
- None used; direct fs operations create test structure
- Helpers exist: `createTempProject()`, `cleanup()`

## Assertions

**Framework:** Node.js `assert` module

**Common Patterns:**

**Existence Assertions:**
```javascript
assert.ok(result.success, `Command failed: ${result.error}`);
assert.ok(
  fs.existsSync(path.join(tmpDir, '.planning', 'phases', '03-api')),
  'directory should exist'
);
```

**Equality Assertions:**
```javascript
assert.strictEqual(output.phase_number, 3, 'should be phase 3');
assert.strictEqual(output.found, true, 'phase should be found');
```

**Deep Equality:**
```javascript
assert.deepStrictEqual(digest.phases, {}, 'phases should be empty object');
assert.deepStrictEqual(
  output.directories,
  ['01-foundation', '02-api', '10-final'],
  'should be sorted numerically'
);
```

**Array/Object Checks:**
```javascript
assert.ok(
  digest.decisions.some(d => d.decision === 'Use Prisma over Drizzle'),
  'Should contain first decision'
);
assert.ok(output.section.includes('Database setup'), 'section includes description');
```

**Error Assertions:**
```javascript
assert.ok(!result.success, 'should fail for missing phase');
assert.ok(result.error.includes('not found'), 'error mentions not found');
```

## Test Coverage

**Current Coverage:**
- `gsd-tools.js`: Heavily tested (~2033 test lines for ~4597 source lines)
- All commands have test suites
- Main integration points covered

**Untested Areas:**
- Hook scripts (`gsd-statusline.js`, `gsd-check-update.js`) — no tests
- Install script (`install.js`) — no tests
- Build script (`build-hooks.js`) — no tests

**Test Count:**
- 50+ distinct test cases across 18 describe blocks
- Tests cover: happy path, edge cases, error conditions

## Async Testing

**Pattern:**
```javascript
test('command execution with cwd', () => {
  const result = runGsdTools('phases list', tmpDir);
  const output = JSON.parse(result.output);
  assert.strictEqual(output.count, 0, 'count should be 0');
});
```

**Note:** No async/await used; all operations synchronous via `execSync()` and `fs` methods

## Error Testing

**Pattern - Command Failure:**
```javascript
test('returns error for missing phase', () => {
  const result = runGsdTools('phase next-decimal 06', tmpDir);
  assert.ok(!result.success, 'base phase not found');
  const output = JSON.parse(result.output);
  assert.strictEqual(output.found, false, 'base phase not found');
});
```

**Pattern - Malformed Input Handling:**
```javascript
test('malformed SUMMARY.md skipped gracefully', () => {
  // Write valid SUMMARY
  fs.writeFileSync(path.join(phaseDir, '01-01-SUMMARY.md'), validContent);

  // Write malformed files
  fs.writeFileSync(path.join(phaseDir, '01-02-SUMMARY.md'), `# No frontmatter`);
  fs.writeFileSync(path.join(phaseDir, '01-03-SUMMARY.md'), `---\nbroken: [unclosed\n---`);

  const result = runGsdTools('history-digest', tmpDir);
  assert.ok(result.success, 'should handle malformed files gracefully');
});
```

**Pattern - Boundary Conditions:**
```javascript
test('handles decimal phases in sort order', () => {
  fs.mkdirSync(path.join(tmpDir, '.planning', 'phases', '02-api'));
  fs.mkdirSync(path.join(tmpDir, '.planning', 'phases', '02.1-hotfix'));
  fs.mkdirSync(path.join(tmpDir, '.planning', 'phases', '02.2-patch'));

  const result = runGsdTools('phases list', tmpDir);
  const output = JSON.parse(result.output);
  assert.deepStrictEqual(
    output.directories,
    ['02-api', '02.1-hotfix', '02.2-patch'],
    'decimal phases should sort correctly'
  );
});
```

## Test Organization Guidelines

**When Writing New Tests:**

1. **Name Descriptively** - Full clause: `'removes phase directory and renumbers subsequent'`
2. **One Assertion Focus** - Test does one thing: create files, run command, verify result
3. **Use beforeEach/afterEach** - Always clean up resources
4. **Verify Both Success and Failure** - Test command succeeds AND fails appropriately
5. **Check File System State** - For operations creating/modifying files, verify they exist and have correct content
6. **Verify JSON Output** - Parse `result.output` and assert on returned object structure

**Example Complete Test:**
```javascript
test('adds phase after highest existing', () => {
  // Setup: Create ROADMAP with 2 phases
  fs.writeFileSync(
    path.join(tmpDir, '.planning', 'ROADMAP.md'),
    `# Roadmap v1.0\n\n### Phase 1: Foundation\n**Goal:** Setup\n\n### Phase 2: API\n**Goal:** Build API\n`
  );

  // Execute: Run phase add command
  const result = runGsdTools('phase add User Dashboard', tmpDir);
  assert.ok(result.success, `Command failed: ${result.error}`);

  // Verify: Check output structure
  const output = JSON.parse(result.output);
  assert.strictEqual(output.phase_number, 3, 'should be phase 3');
  assert.strictEqual(output.slug, 'user-dashboard', 'slug correct');

  // Verify: Check file system state
  assert.ok(
    fs.existsSync(path.join(tmpDir, '.planning', 'phases', '03-user-dashboard')),
    'directory should be created'
  );

  // Verify: Check file contents
  const roadmap = fs.readFileSync(path.join(tmpDir, '.planning', 'ROADMAP.md'), 'utf-8');
  assert.ok(roadmap.includes('### Phase 3: User Dashboard'), 'roadmap should include new phase');
});
```

---

*Testing analysis: 2026-02-10*
