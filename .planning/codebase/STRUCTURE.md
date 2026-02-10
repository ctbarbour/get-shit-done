# Codebase Structure

**Analysis Date:** 2026-02-10

## Directory Layout

```
get-shit-done/
├── bin/                                # Installation and CLI entry
│   └── install.js                      # NPM installer script - detects runtime, creates symlinks
├── commands/                           # High-level command orchestrators
│   └── gsd/                            # 31 GSD commands as .md files
│       ├── map-codebase.md             # Analyze codebase with parallel mapper agents
│       ├── plan-phase.md               # Create executable phase plans
│       ├── execute-phase.md            # Execute plans with wave-based parallelization
│       ├── new-project.md              # Initialize GSD project structure
│       ├── verify-work.md              # Check phase output against requirements
│       └── [28 more commands]          # add-phase, remove-phase, progress, etc.
├── agents/                             # 11 specialized agent role definitions
│   ├── gsd-planner.md                  # Creates PLAN.md for phases
│   ├── gsd-executor.md                 # Executes individual plans
│   ├── gsd-codebase-mapper.md          # Analyzes codebase structure/conventions
│   ├── gsd-debugger.md                 # Diagnostic and troubleshooting agent
│   ├── gsd-verifier.md                 # Verification and quality checking
│   └── [6 more agents]                 # roadmapper, researchers, checkers, etc.
├── get-shit-done/                      # Core GSD framework
│   ├── bin/
│   │   ├── gsd-tools.js                # 50+ CLI utilities for state/phase/template ops
│   │   └── gsd-tools.test.js           # Node.js tests for gsd-tools
│   ├── workflows/                      # 19 detailed workflow procedures
│   │   ├── plan-phase.md               # Step-by-step phase planning workflow
│   │   ├── execute-phase.md            # Step-by-step phase execution workflow
│   │   ├── new-project.md              # Project initialization workflow
│   │   └── [16 more workflows]         # research-phase, verify-phase, etc.
│   ├── templates/                      # Structural templates for artifacts
│   │   ├── codebase/                   # Codebase documentation templates
│   │   │   ├── architecture.md         # ARCHITECTURE.md template
│   │   │   ├── structure.md            # STRUCTURE.md template
│   │   │   ├── conventions.md          # CONVENTIONS.md template
│   │   │   ├── testing.md              # TESTING.md template
│   │   │   ├── stack.md                # STACK.md template
│   │   │   ├── integrations.md         # INTEGRATIONS.md template
│   │   │   └── concerns.md             # CONCERNS.md template
│   │   └── research-project/           # Research project templates
│   │       ├── PLAN.md                 # Plan template with wave structure
│   │       ├── SUMMARY.md              # Execution summary template
│   │       └── VERIFICATION.md         # QA/verification template
│   └── references/                     # Reusable knowledge artifacts
│       ├── checkpoints.md              # Checkpoint patterns and types
│       ├── model-profiles.md           # Model selection profiles
│       ├── verification-patterns.md    # QA verification patterns
│       ├── tdd.md                      # Test-driven development approach
│       ├── git-integration.md          # Git/jj workflow integration
│       ├── planning-config.md          # Config.json schema
│       ├── questioning.md              # Interview/discovery questions
│       └── [more references]           # ui-brand, continuation-format, etc.
├── scripts/                            # Build and maintenance scripts
│   └── build-hooks.js                  # Copies hook files to dist/
├── hooks/                              # Shell hooks for integration
│   ├── gsd-check-update.js             # Check for GSD updates
│   ├── gsd-statusline.js               # Terminal status line integration
│   └── dist/                           # Built hooks (dist/ is distributed)
├── .planning/                          # Project state (not in this repo, but created on use)
│   ├── codebase/                       # Generated codebase analysis docs
│   ├── phases/                         # Phase directories with plans/summaries
│   ├── STATE.md                        # Current project state
│   ├── ROADMAP.md                      # Phase roadmap
│   ├── config.json                     # Project-specific configuration
│   └── MILESTONES.md                   # Completed milestones archive
├── .github/                            # GitHub integration
│   ├── workflows/                      # CI/CD workflows
│   └── ISSUE_TEMPLATE/                 # Issue templates
├── assets/                             # Static assets
│   └── terminal.svg                    # Terminal demo screenshot
├── package.json                        # NPM package manifest
├── README.md                           # Main documentation
├── CHANGELOG.md                        # Version history
├── LICENSE                             # MIT license
└── SECURITY.md                         # Security policy
```

## Directory Purposes

**`bin/`:**
- Purpose: Installation and setup entry point
- Contains: install.js which handles NPM package installation, runtime detection, symlink creation
- Key files: `bin/install.js` (1.5KB, ~60 lines of setup logic)

**`commands/gsd/`:**
- Purpose: User-facing command definitions that orchestrate work
- Contains: 31 command files, each a `.md` with YAML frontmatter (name, agent, tools) + workflow context
- Patterns: Commands reference workflows from `get-shit-done/workflows/`, load project state from `.planning/`, spawn agents
- Key files:
  - `map-codebase.md` — Spawns 4 parallel mapper agents (tech, arch, quality, concerns focus)
  - `plan-phase.md` — Orchestrates research + planning + verification
  - `execute-phase.md` — Manages wave-based parallel plan execution
  - `new-project.md` — Initializes entire project structure

**`agents/`:**
- Purpose: Specialized role definitions that execute focused work
- Contains: 11 agent `.md` files, each defining role, process steps, and templates
- Key files:
  - `gsd-planner.md` — Creates PLAN.md with task breakdown
  - `gsd-executor.md` — Executes individual plans, manages checkpoints
  - `gsd-codebase-mapper.md` — Generates ARCHITECTURE.md, STRUCTURE.md, CONVENTIONS.md, etc.
  - `gsd-debugger.md` — Diagnoses issues, suggests fixes

**`get-shit-done/bin/`:**
- Purpose: CLI tooling layer
- Contains: gsd-tools.js (50+ atomic operations), test file
- Key files: `gsd-tools.js` (3000+ lines, 50+ commands for state/phase/template operations)

**`get-shit-done/workflows/`:**
- Purpose: Detailed procedural specifications for complex multi-step processes
- Contains: 19 workflow `.md` files with sequential steps, decision gates, checkpoint handling
- Key files:
  - `plan-phase.md` (376 lines) — Research → Planning → Verification loop
  - `execute-phase.md` (500+ lines) — Wave discovery, dependency analysis, checkpoint handling
  - `new-project.md` (958 lines) — Full initialization with codebase analysis

**`get-shit-done/templates/`:**
- Purpose: Structural templates agents fill when creating deliverables
- Contains: Subdirectories for codebase docs and research project templates
- Key files:
  - `codebase/*.md` — 7 templates (ARCHITECTURE.md, STRUCTURE.md, CONVENTIONS.md, etc.)
  - `research-project/PLAN.md` — Task structure with wave support
  - `research-project/SUMMARY.md` — Execution summary with metrics
  - `research-project/VERIFICATION.md` — QA checklist template

**`get-shit-done/references/`:**
- Purpose: Reusable knowledge artifacts referenced by workflows and agents
- Contains: 13 reference files covering patterns, profiles, and procedures
- Key files:
  - `checkpoints.md` (1000+ lines) — Comprehensive checkpoint patterns with examples
  - `verification-patterns.md` — QA verification approaches by context type
  - `model-profiles.md` — Model selection based on task type and budget
  - `tdd.md` — Test-driven development patterns and templates
  - `git-integration.md` — Git/jj workflow integration patterns

**`scripts/`:**
- Purpose: Build and maintenance automation
- Contains: Build script for packaging hooks
- Key files: `build-hooks.js` — Copies hook files to dist/ for distribution

**`hooks/`:**
- Purpose: Integration hooks for shell/terminal environments
- Contains: Shell scripts and JS files for update checks, status line integration
- Key files: `gsd-check-update.js`, `gsd-statusline.js` (in dist/ for distribution)

**`.planning/` (created on use, not in repo):**
- Purpose: Project-specific state and documentation
- Contains: Phase directories, analysis docs, project metadata
- Key files:
  - `STATE.md` — Current phase, plan counter, decisions, blockers, metrics
  - `ROADMAP.md` — Phase definitions and status
  - `config.json` — Model profiles, git strategy, workflow preferences
  - `codebase/*.md` — Generated architecture analysis

## Key File Locations

**Entry Points:**
- `bin/install.js`: Installer entry point (user runs `npx get-shit-done-cc`)
- `commands/gsd/*.md`: Command entry points (user runs `/gsd:command-name`)
- `get-shit-done/bin/gsd-tools.js`: Tooling entry point (called by workflows/agents)

**Configuration:**
- `package.json`: NPM package manifest, version, bin entry
- `get-shit-done/references/planning-config.md`: Schema for .planning/config.json
- `get-shit-done/references/model-profiles.md`: Model profile definitions

**Core Logic:**
- `get-shit-done/bin/gsd-tools.js`: 50+ state/phase/template operations
- `get-shit-done/workflows/`: 19 procedural workflows
- `agents/`: 11 agent role definitions

**Testing:**
- `get-shit-done/bin/gsd-tools.test.js`: Node.js tests for gsd-tools

**Documentation:**
- `README.md`: Main user documentation
- `CHANGELOG.md`: Version history
- `SECURITY.md`: Security policy
- `LICENSE`: MIT license

## Naming Conventions

**Files:**
- Commands: kebab-case-command.md (e.g., `map-codebase.md`, `execute-phase.md`)
- Agents: gsd-role-name.md (e.g., `gsd-planner.md`, `gsd-executor.md`)
- Workflows: kebab-case-workflow.md (e.g., `plan-phase.md`, `new-project.md`)
- Tools: Single entry point `gsd-tools.js` with subcommands
- Helpers/scripts: kebab-case.js (e.g., `build-hooks.js`)

**Directories:**
- Commands grouped in `commands/gsd/`
- Agents in `agents/`
- Workflows in `get-shit-done/workflows/`
- Templates in `get-shit-done/templates/` with subdirectories by type
- References in `get-shit-done/references/`
- Project state in `.planning/` (root or project-specific)

## Where to Add New Code

**New Command:**
- Primary code: `commands/gsd/command-name.md`
- Format: YAML frontmatter (name, description, agent, allowed-tools) + execution context references + orchestrator logic
- Pattern: Load project state → validate args → reference workflow → spawn agents/tasks → collect results → present next steps

**New Agent:**
- Primary code: `agents/gsd-role-name.md`
- Format: Role definition + process steps + templates specific to agent responsibility
- Pattern: Parse context → explore/analyze → write documents/artifacts → return confirmation

**New Workflow:**
- Primary code: `get-shit-done/workflows/workflow-name.md`
- Format: Sequential process steps with decision gates, verification loops, state mutations
- Pattern: Step 1 → Step 2 → verification gate → decision point → next step

**New Tool/Utility:**
- Primary code: `get-shit-done/bin/gsd-tools.js` (add subcommand)
- Pattern: Add command handler in the main switch/if block, update docstring at top
- Test: Add test case to `gsd-tools.test.js`

**New Template:**
- Primary code: `get-shit-done/templates/{type}/*.md`
- Format: Markdown with [PLACEHOLDER] sections agents fill in
- For codebase docs: `get-shit-done/templates/codebase/{doc-type}.md`

**New Reference:**
- Primary code: `get-shit-done/references/reference-name.md`
- Format: Descriptive markdown for reuse across workflows/agents
- Pattern: Documented patterns, examples, decision trees

## Special Directories

**`agents/` (Specialization):**
- Purpose: Narrow agent focus to reduce context load
- Pattern: Each agent handles one responsibility (planner, executor, debugger, etc.)
- Not committed: Agent instance data (agents are spawned fresh each time)

**`get-shit-done/templates/` (Structural):**
- Purpose: Define shape of artifacts agents create
- Generated: No (static templates)
- Committed: Yes (part of core framework)

**`get-shit-done/references/` (Knowledge):**
- Purpose: Reusable patterns and procedures
- Generated: No (handcrafted knowledge)
- Committed: Yes (part of core framework)

**`.planning/` (Project State):**
- Purpose: Project-specific state and generated documentation
- Generated: Yes (created by workflows and agents)
- Committed: Yes (project state is shared across sessions)

**`hooks/dist/` (Distribution):**
- Purpose: Built/packaged hooks for distribution
- Generated: Yes (by `npm run build:hooks`)
- Committed: Yes (dist/ is included in package distribution)

---

*Structure analysis: 2026-02-10*
