# Architecture

**Analysis Date:** 2026-02-10

## Pattern Overview

**Overall:** Orchestrator-Agent Command Pattern with Contextual Knowledge Distribution

GSD implements a metaprompting and spec-driven development system where high-level orchestrators (commands) delegate specialized work to stateless subagents. Each agent loads just the context needed for its focus area, keeping context budgets tight and enabling parallel execution. The system manages state through centralized `.planning/` directories and uses workflow definitions to coordinate multi-step processes.

**Key Characteristics:**
- **Stateless agents spawned by orchestrators** - Commands live in `commands/gsd/` and define what agents do via frontmatter and execution context
- **Modular agent specialization** - 11 agent types in `agents/` each handle specific roles (planner, executor, debugger, etc.)
- **Workflow-as-specification** - Detailed `.md` workflow files in `get-shit-done/workflows/` encode complex multi-step processes
- **Context-layered documentation** - Templates + references + config create a knowledge base agents load on demand
- **Centralized tooling layer** - `gsd-tools.js` encapsulates repetitive operations (state management, commits, verification)
- **Project state in `.planning/`** - ROADMAP.md, STATE.md, phase directories contain all project knowledge

## Layers

**Command Layer:**
- Purpose: Entry points that users invoke via CLI; define what work to do and which agent executes it
- Location: `commands/gsd/`
- Contains: Frontmatter metadata (name, description, agent, allowed-tools) + execution context references
- Depends on: Workflow definitions, agent specs, project state
- Used by: User-facing CLI calls

**Workflow Layer:**
- Purpose: Detailed procedural specifications for complex multi-step processes that orchestrators follow
- Location: `get-shit-done/workflows/`
- Contains: Step-by-step process descriptions with decision gates, verification loops, and checkpoint handling
- Depends on: References, templates, gsd-tools
- Used by: Command orchestrators to drive execution logic

**Agent Layer:**
- Purpose: Specialized executors spawned for specific focus areas; each agent self-contained and context-efficient
- Location: `agents/`
- Contains: Role definition, process steps, templates for documentation
- Depends on: Workflow context, codebase templates, references
- Used by: Orchestrators to delegate work

**Reference Layer:**
- Purpose: Reusable knowledge artifacts referenced by multiple workflows and agents
- Location: `get-shit-done/references/`
- Contains: Model profiles, verification patterns, TDD patterns, checkpoints, questioning frameworks
- Depends on: None
- Used by: Workflows, agents, tools

**Template Layer:**
- Purpose: Structural templates agents fill in when creating project deliverables
- Location: `get-shit-done/templates/`
- Contains: PLAN.md, SUMMARY.md, VERIFICATION.md templates; codebase documentation templates
- Depends on: None
- Used by: Agents when scaffolding project files

**Tooling Layer:**
- Purpose: Centralized CLI utility that encapsulates state management, file operations, verification
- Location: `get-shit-done/bin/gsd-tools.js`
- Contains: 50+ atomic operations (state load/update, phase operations, template filling, verification)
- Depends on: None (pure file/exec operations)
- Used by: Commands, workflows, agents for repetitive tasks

**Installer/Runtime Layer:**
- Purpose: Installation orchestration and runtime configuration
- Location: `bin/install.js`
- Contains: Installation logic for Claude Code, OpenCode, Gemini runtimes; symlink management
- Depends on: package.json
- Used by: Users during setup

## Data Flow

**Initialization (new-project command):**

1. User runs `/gsd:new-project`
2. Orchestrator (new-project.md workflow) validates arguments and loads references
3. Orchestrator creates `.planning/` directory structure
4. If codebase exists: spawn gsd-codebase-mapper agents to generate ARCHITECTURE.md, STRUCTURE.md, etc.
5. Orchestrator executes setup steps from new-project.md workflow
6. Creates initial STATE.md, ROADMAP.md, MILESTONES.md
7. Commits planning docs

**Phase Planning (plan-phase command):**

1. User runs `/gsd:plan-phase 1`
2. Orchestrator validates phase exists in ROADMAP.md
3. Optional: spawn gsd-phase-researcher for domain research → creates RESEARCH.md
4. Load codebase docs (CONVENTIONS.md, ARCHITECTURE.md based on phase type)
5. Spawn gsd-planner agent with phase context + research
6. gsd-planner creates PLAN.md with wave structure and task definitions
7. Spawn gsd-plan-checker agent to verify plan completeness
8. If verification fails: iterate with gsd-planner until pass or max attempts
9. Commit PLAN.md

**Phase Execution (execute-phase command):**

1. User runs `/gsd:execute-phase 1`
2. Orchestrator discovers all plans in phase directory
3. Analyze dependencies between plans → group into waves
4. For each wave: spawn parallel gsd-executor agents (one per plan)
5. Each executor loads PLAN.md + codebase docs + project context
6. Executor runs plan tasks sequentially, managing checkpoints and verification
7. Executor creates SUMMARY.md upon completion
8. Wait for wave to complete, check for blockers
9. Move to next wave
10. After all waves: spawn gsd-verifier for phase-level verification
11. Update STATE.md with phase completion

**State Management:**

- `.planning/STATE.md` — Current phase, plan counter, session info, decisions, blockers, metrics
- `.planning/ROADMAP.md` — Phase definitions, descriptions, status
- `.planning/config.json` — Model profiles, git strategy, workflow preferences
- `.planning/phases/[N]/` — PLAN.md, SUMMARY.md, VERIFICATION.md for each phase
- `.planning/codebase/` — ARCHITECTURE.md, STRUCTURE.md, CONVENTIONS.md, TESTING.md, CONCERNS.md

**Checkpoint Interaction Pattern:**

1. Automated task completes (e.g., code generation, deployment)
2. Checkpoint created in task with gate type (human-verify, decision, informational)
3. If gate="blocking": task pauses, control returns to user
4. User verifies work and provides resume signal
5. Executor continues from checkpoint with user feedback
6. Upon completion: executor records decision in STATE.md

## Key Abstractions

**Command Definition:**
- Purpose: Declarative specification of what an orchestrator does
- Examples: `commands/gsd/plan-phase.md`, `commands/gsd/execute-phase.md`
- Pattern: YAML frontmatter (name, agent, tools) + execution context references + orchestrator decision logic
- Used to: Dispatch work to agents and manage workflow state

**Agent Specialization:**
- Purpose: Narrow focus area that reduces context load per executor
- Examples: gsd-planner (phase planning), gsd-executor (plan execution), gsd-codebase-mapper (architecture analysis)
- Pattern: Role definition + process steps + templates specific to agent's responsibility
- Used to: Keep context budgets tight while handling complex tasks

**Workflow Procedure:**
- Purpose: Detailed step-by-step specification of complex multi-stage processes
- Examples: `get-shit-done/workflows/plan-phase.md`, `get-shit-done/workflows/execute-phase.md`
- Pattern: Sequential process steps with decision gates, verification loops, state management
- Used to: Ensure consistency and correctness across runs

**Frontmatter Schema:**
- Purpose: Machine-readable metadata about artifacts (plans, summaries, verifications)
- Examples: PLAN.md with `wave: 1, plan: 1`, SUMMARY.md with `status: completed`
- Pattern: YAML frontmatter + content below
- Used to: Query and filter artifacts programmatically

**Checkpoint Task:**
- Purpose: Formalize interaction points where automation pauses for human verification/decision
- Examples: "Verify dashboard layout on mobile", "Approve database schema changes"
- Pattern: XML task structure with gate type, instructions, resume signal
- Used to: Prevent assumptions, ensure human judgment where needed

## Entry Points

**Installation Entry:**
- Location: `bin/install.js`
- Triggers: User runs `npx get-shit-done-cc@latest`
- Responsibilities: Detect OS, choose runtime (Claude/OpenCode/Gemini), determine install location (global/local), create symlinks, verify installation

**Command Entry:**
- Location: `commands/gsd/*.md` (31 command files)
- Triggers: User runs `/gsd:command-name` in Claude Code/OpenCode/Gemini
- Responsibilities: Parse arguments, load project state, spawn agents/workflows, collect results, present next steps
- Key commands:
  - `new-project` — Initialize GSD project structure
  - `plan-phase` — Create executable phase plans
  - `execute-phase` — Run plans with wave-based parallelization
  - `map-codebase` — Analyze codebase architecture and conventions
  - `verify-work` — Check phase output against requirements

**Tooling Entry:**
- Location: `get-shit-done/bin/gsd-tools.js`
- Triggers: Called by workflows/agents via `node gsd-tools.js <command>`
- Responsibilities: State CRUD, phase operations, template filling, verification utilities

## Error Handling

**Strategy:** Fail-safe with checkpoints and verification loops

**Patterns:**
- **Plan Verification** — gsd-plan-checker validates PLAN.md completeness before execution; if missing tasks/artifacts, gsd-planner iterates
- **Execution Checkpoints** — Blocking gates prevent automated assumptions; user must approve outputs
- **Wave Barriers** — If a wave fails, executor pauses and reports blocker to STATE.md; orchestrator decides continuation
- **State Snapshots** — Workflow checkpoints save state; if execution halts, STATE.md provides resume context

## Cross-Cutting Concerns

**Logging:** CLI output via console.log in commands/agents; no persistent log file. Checkpoints capture decision points in STATE.md.

**Validation:**
- Phase numbering: gsd-tools validates decimal phase format
- Plan structure: gsd-plan-checker validates PLAN.md has required sections (frontmatter, summary, tasks, must_haves)
- References: verify-references checks @-refs resolve to files

**Authentication:**
- No authentication in GSD itself
- Delegates to Claude Code/OpenCode/Gemini runtime auth
- Project-specific secrets loaded from env vars or .env files (never committed)

**Context Management:**
- Agents load only needed context via `@` references in execution_context
- Orchestrators distribute context-heavy workflows to subagents to keep orchestrator lean (~15% budget)
- gsd-tools handles state mutations to avoid context duplication

---

*Architecture analysis: 2026-02-10*
