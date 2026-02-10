# Technology Stack

**Analysis Date:** 2026-02-10

## Languages

**Primary:**
- JavaScript - Core runtime language for all executables and CLI tools
- Node.js built-in modules - No external framework dependencies

**Secondary:**
- YAML - Configuration files (workflow definitions, agent specifications)
- Markdown - Documentation and agent prompt definitions

## Runtime

**Environment:**
- Node.js >=16.7.0

**Package Manager:**
- npm
- Lockfile: `package-lock.json` (lockfileVersion 3)

## Frameworks

**Build/Bundling:**
- esbuild ^0.24.0 - Bundles hooks for distribution

**Testing:**
- Node.js built-in test runner (`node --test`) - No external test framework dependencies

**CLI:**
- Node.js child_process module - Process spawning for commands
- Node.js fs, path, readline modules - File operations and CLI interaction

## Key Dependencies

**Runtime Dependencies:**
- None - Zero external dependencies in production

**Development Dependencies:**
- esbuild ^0.24.0 - Compiles hooks from source to distributable format during `npm run build:hooks`

## Configuration

**Environment:**
- Brave Search API integration requires `BRAVE_API_KEY` environment variable
- Optional: `.gsd/brave_api_key` file for storing API key
- Claude Code configuration: `~/.claude/` or `./.claude/` (global or project-local)
- OpenCode configuration: `~/.config/opencode/` or custom via `OPENCODE_CONFIG_DIR`
- Gemini CLI configuration: `~/.gemini/` or custom via `GEMINI_CONFIG_DIR`

**Build:**
- Build script: `scripts/build-hooks.js` - Esbuild configuration for hook compilation
- Hooks distributed to: `hooks/dist/` directory after build
- Entry point for hooks: Compiled from `hooks/gsd-*.js` sources

## Platform Requirements

**Development:**
- Node.js >=16.7.0
- npm with lockfile support
- File system access for configuration directories
- Optional: Brave Search API key for web search functionality

**Distribution:**
- Installable via npm: `npx get-shit-done-cc@latest`
- Targets three AI runtimes: Claude Code, OpenCode, Gemini CLI
- Cross-platform: Mac, Windows, Linux

**Installation Targets:**
- Global: User home directory (OS-specific config locations)
- Local: Project `.claude/`, `.opencode/`, or `.gemini/` directories
- Handles environment variable expansion for config paths

## Script Commands

```bash
npm run build:hooks      # Compile hooks with esbuild before publish
npm run prepublishOnly   # Runs build:hooks automatically before npm publish
npm test                 # Run test suite via Node.js test runner
```

## Architecture Patterns

**Modular Agent System:**
- 11 specialized agents defined as markdown templates in `agents/`
- Each agent is a Claude-specific prompt with structured instructions
- Agents spawned and orchestrated by CLI commands in `commands/gsd/`

**Zero-Dependency Philosophy:**
- All core functionality uses Node.js built-in modules only
- External integrations (Brave Search, Claude API, file storage) handled via process spawning and environment variables
- Keeps package footprint minimal for global installation

**CLI-First Architecture:**
- Main tool: `get-shit-done/bin/gsd-tools.js` - 3,900+ lines providing 60+ subcommands
- Supports YAML frontmatter operations, state management, verification, and orchestration
- Installable as global `get-shit-done-cc` command

---

*Stack analysis: 2026-02-10*
