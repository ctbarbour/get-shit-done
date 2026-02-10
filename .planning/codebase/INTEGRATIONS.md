# External Integrations

**Analysis Date:** 2026-02-10

## APIs & External Services

**Web Search:**
- Brave Search API - Optional integration for research phase domain exploration
  - SDK/Client: Native `fetch()` API calls to `https://api.search.brave.com/res/v1/web/search`
  - Auth: `BRAVE_API_KEY` environment variable or `~/.gsd/brave_api_key` file
  - Implementation: `get-shit-done/bin/gsd-tools.js` `cmdWebsearch()` function (lines 2002-2062)
  - Fallback: Gracefully degrades to built-in agent web search if key not configured
  - Usage: `/gsd:research-phase` and `/gsd:plan-phase` can leverage web search for domain research
  - Parameters: Query string, result count (default 10), optional freshness filter
  - Response: Structured JSON with title, URL, description, age metadata

**AI Runtime APIs:**
- Claude Code API - Primary runtime, invoked via `/claude` command in settings
- OpenCode API - Open source alternative runtime
- Gemini CLI API - Google's model integration
- Implementation: Agents are prompted to Claude Code, installer configures based on selected runtime

## AI Model Integration

**Model Profiles (via gsd-tools state):**
- `quality` profile: Opus for planning, Opus for execution, Sonnet for verification
- `balanced` profile (default): Opus for planning, Sonnet for execution, Sonnet for verification
- `budget` profile: Sonnet for planning, Sonnet for execution, Haiku for verification

**Agent Spawn Pattern:**
- Orchestrators (`.md` files in `commands/gsd/`) spawn named agents in `agents/`
- Each agent has explicit model assignment via `<claude_model>` or profile selection
- State management: `.planning/config.json` tracks which profile active

## Data Storage

**File System:**
- Project planning artifacts stored in `.planning/` directory structure
- State tracking: `.planning/STATE.md` with frontmatter metadata
- Requirements: `.planning/REQUIREMENTS.md`
- Roadmap: `.planning/ROADMAP.md`
- Phase tracking: `.planning/{phase}-PLAN.md`, `.planning/{phase}-SUMMARY.md`
- Research: `.planning/research/` directory
- Archive: `.planning/archive/` for completed milestones
- Todos: `.planning/todos/` for captured ideas

**Version Control:**
- Git/Jujutsu required - GSD creates atomic commits per task
- Commit format: `{type}({date}): {description}` with timestamp tracking
- Optional: `gsd/phase-{N}` or `gsd/{milestone}` branch templates (configurable)

**Configuration Storage:**
- `.planning/config.json` - Persistent workflow settings, model profiles, feature flags
- Installed hooks: `~/.claude/hooks/`, `~/.config/opencode/`, `~/.gemini/` (OS-specific)

## Authentication & Identity

**Auth Provider:**
- Custom/None - GSD is an automation layer that orchestrates Claude Code/OpenCode/Gemini
- Model authentication handled by respective runtime (Claude Code settings, OpenCode token, Gemini auth)
- Brave API: Token-based via `X-Subscription-Token` header
- GitHub integration (optional): For issue triage workflows via GitHub API

## Monitoring & Observability

**Error Tracking:**
- None detected - Errors handled locally, logged to stdout/stderr

**Logs:**
- CLI stdout/stderr for all gsd-tools commands
- Hook execution: Logged to terminal during session start/end
- Debugging: `/gsd:debug` command with persistent state tracking in `.planning/debug/`

**Progress Tracking:**
- `STATE.md` tracks decisions, blockers, session metadata
- `ROADMAP.md` maintains phase completion status
- `progress` gsd-tools command provides formatted progress output (json, table, or bar chart)

## CI/CD & Deployment

**Hosting:**
- npm registry - Distributed as `get-shit-done-cc` package
- GitHub repository - https://github.com/glittercowboy/get-shit-done

**Automation:**
- GitHub Actions workflow: `auto-label-issues.yml` - Automatically tags new issues with `needs-triage`
- Manual deployment: `npm publish` triggers `prepublishOnly` hook which runs `build:hooks`
- No continuous integration testing detected

**Build Process:**
- esbuild compiles `.js` hooks to bundled format in `hooks/dist/`
- Installer includes pre-built hooks for distribution
- Entry point: `bin/install.js` - Interactive installer (59KB executable)

## Environment Configuration

**Required environment variables:**
- `BRAVE_API_KEY` (optional) - For web search integration
- Runtime-specific: Set by Claude Code, OpenCode, or Gemini CLI settings

**Configuration directories:**
- Claude Code: `~/.claude/` or `./.claude/` (override: `CLAUDE_CONFIG_DIR`)
- OpenCode: `~/.config/opencode/` (override: `OPENCODE_CONFIG_DIR`, `OPENCODE_CONFIG`, `XDG_CONFIG_HOME`)
- Gemini CLI: `~/.gemini/` (override: `GEMINI_CONFIG_DIR`)
- GSD: `~/.gsd/` for API key caching

**Secrets location:**
- Brave API key: `~/.gsd/brave_api_key` (user-writable, not committed)
- Environment variables: Not stored; caller provides via shell environment
- GitHub secrets: Used by CI workflows (not in repo)

**File exclusions (`.gitignore`):**
- Standard: `.git/`, `node_modules/`, `*.env*`
- GSD-specific: Locally backed-up patches in `gsd-local-patches/` (from `/gsd:update` workflow)

## Webhooks & Callbacks

**Incoming Webhooks:**
- GitHub issue webhooks - Processed by `auto-label-issues.yml` workflow
- Endpoint: GitHub Actions (not exposed externally)

**Outgoing Webhooks:**
- None detected

## Git Integration

**Version Control System:**
- Primary: Jujutsu (jj) recommended by project guidelines (see `/Users/tucker/.claude/CLAUDE.md`)
- Fallback: Git commands available via `execSync()` in gsd-tools
- Commit automation: Each task execution creates atomic commit via `execSync('git commit ...')`
- Branch templates: Configurable `git.phase_branch_template` and `git.milestone_branch_template`

**Commit Metadata:**
- Structured format: `{type}({date}): {description}`
- Types: `feat`, `fix`, `docs`, `refactor`, `test`, `chore`
- Date format: `MM-DD` from task execution timestamp
- Message length validation: Enforced by gsd-tools `commit` subcommand

## Local Tool Integration

**Brave Search Optional Feature:**
- Detection: Checks `BRAVE_API_KEY` environment variable or key file existence
- Fallback chain: Brave Search → Agent's built-in WebSearch tool → None
- Silent failure: If key missing, logs "BRAVE_API_KEY not set" and continues
- Integration point: Research phase agents can invoke web search when available

---

*Integration audit: 2026-02-10*
