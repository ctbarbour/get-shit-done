/**
 * GSD Loop Tests
 */

const { test, describe, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert');
const { execSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const os = require('os');

const SCRIPT_PATH = path.resolve(__dirname, 'gsd-loop.sh');

function createTempProject() {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'gsd-loop-test-'));
  return tmpDir;
}

function cleanup(tmpDir) {
  fs.rmSync(tmpDir, { recursive: true, force: true });
}

function run(args, cwd) {
  try {
    const output = execSync(`bash "${SCRIPT_PATH}" ${args}`, {
      cwd: cwd || process.cwd(),
      encoding: 'utf-8',
      timeout: 10000,
      stdio: ['pipe', 'pipe', 'pipe'],
    });
    return { success: true, stdout: output, stderr: '', exitCode: 0 };
  } catch (err) {
    return {
      success: false,
      stdout: err.stdout?.toString() || '',
      stderr: err.stderr?.toString() || '',
      exitCode: err.status,
    };
  }
}

describe('--help flag', () => {
  test('shows usage and exits with code 0', () => {
    const result = run('--help');
    assert.ok(result.success, 'should succeed');
    assert.strictEqual(result.exitCode, 0, 'should exit with 0');
    assert.ok(result.stdout.includes('Usage:'), 'should include Usage');
    assert.ok(result.stdout.includes('--verbose'), 'should include --verbose flag');
    assert.ok(result.stdout.includes('--max-iterations'), 'should include --max-iterations flag');
    assert.ok(result.stdout.includes('INSTALLATION'), 'should include INSTALLATION section');
  });

  test('works via symlink', () => {
    const tmpDir = createTempProject();
    const symlinkPath = path.join(tmpDir, 'gsd-loop-symlink');

    try {
      // Create symlink
      execSync(`ln -sf "${SCRIPT_PATH}" "${symlinkPath}"`, { encoding: 'utf-8' });

      // Run via symlink
      const output = execSync(`bash "${symlinkPath}" --help`, { encoding: 'utf-8' });

      assert.ok(output.includes('Usage:'), 'should work via symlink');
      assert.ok(output.includes('INSTALLATION'), 'should include INSTALLATION via symlink');
    } finally {
      cleanup(tmpDir);
    }
  });
});

describe('error handling', () => {
  let tmpDir;

  beforeEach(() => {
    tmpDir = createTempProject();
  });

  afterEach(() => {
    cleanup(tmpDir);
  });

  test('exits with error when STATE.md missing', () => {
    // Run in empty tmpDir (no .planning/)
    const result = run('--dry-run', tmpDir);

    assert.ok(!result.success, 'should fail');
    assert.strictEqual(result.exitCode, 1, 'should exit with code 1');
    assert.ok(result.stderr.includes('STATE.md not found'), 'should mention STATE.md not found');
  });

  test('unknown flag exits with error', () => {
    const result = run('--invalid-flag');

    assert.ok(!result.success, 'should fail');
    assert.strictEqual(result.exitCode, 1, 'should exit with code 1');
    assert.ok(result.stderr.includes('Unknown option'), 'should mention unknown option');
  });
});

describe('--dry-run flag', () => {
  let tmpDir;

  beforeEach(() => {
    tmpDir = createTempProject();
  });

  afterEach(() => {
    cleanup(tmpDir);
  });

  test('shows prompt without executing', () => {
    // Create .planning/STATE.md
    const planningDir = path.join(tmpDir, '.planning');
    fs.mkdirSync(planningDir, { recursive: true });
    fs.writeFileSync(
      path.join(planningDir, 'STATE.md'),
      `# Project State

## Current Position

Phase: 1 of 3 (Test Phase)
Plan: 01 of 3
Status: Ready to plan
Last activity: 2026-02-11 — Test

Progress: [░░░░░░░░░░] 0%
`
    );

    // Create ROADMAP.md (minimal)
    fs.writeFileSync(path.join(planningDir, 'ROADMAP.md'), '# Roadmap\n');

    const result = run('--dry-run', tmpDir);

    assert.ok(result.success, 'should succeed');
    assert.strictEqual(result.exitCode, 0, 'should exit with code 0');
    assert.ok(result.stdout.includes('DRY RUN'), 'should indicate dry run mode');
  });
});

describe('--max-iterations flag', () => {
  let tmpDir;

  beforeEach(() => {
    tmpDir = createTempProject();
  });

  afterEach(() => {
    cleanup(tmpDir);
  });

  test('is accepted and displayed', () => {
    // Create .planning/STATE.md
    const planningDir = path.join(tmpDir, '.planning');
    fs.mkdirSync(planningDir, { recursive: true });
    fs.writeFileSync(
      path.join(planningDir, 'STATE.md'),
      `# Project State

## Current Position

Phase: 1 of 3 (Test Phase)
Plan: 01 of 3
Status: Ready to plan
Last activity: 2026-02-11 — Test

Progress: [░░░░░░░░░░] 0%
`
    );
    fs.writeFileSync(path.join(planningDir, 'ROADMAP.md'), '# Roadmap\n');

    const result = run('--max-iterations 5 --dry-run', tmpDir);

    assert.ok(result.success, 'should succeed');
    assert.ok(result.stdout.includes('Max iterations: 5'), 'should display max iterations');
  });
});

describe('bash syntax validation', () => {
  test('main script has valid bash syntax', () => {
    try {
      execSync(`bash -n "${SCRIPT_PATH}"`, { encoding: 'utf-8' });
      assert.ok(true, 'bash syntax check passed');
    } catch (err) {
      assert.fail(`bash syntax check failed: ${err.stderr}`);
    }
  });

  test('state-parser.sh has valid bash syntax', () => {
    const libPath = path.join(__dirname, 'lib', 'state-parser.sh');
    try {
      execSync(`bash -n "${libPath}"`, { encoding: 'utf-8' });
      assert.ok(true, 'state-parser.sh syntax check passed');
    } catch (err) {
      assert.fail(`state-parser.sh syntax check failed: ${err.stderr}`);
    }
  });

  test('prompt-builder.sh has valid bash syntax', () => {
    const libPath = path.join(__dirname, 'lib', 'prompt-builder.sh');
    try {
      execSync(`bash -n "${libPath}"`, { encoding: 'utf-8' });
      assert.ok(true, 'prompt-builder.sh syntax check passed');
    } catch (err) {
      assert.fail(`prompt-builder.sh syntax check failed: ${err.stderr}`);
    }
  });
});
