# DeveloperCore Roadmap

**Current version:** 0.1.0 · **Target:** v0.2 — Automatic Orchestration

Direction: not "more features fast", but making the existing system **smarter, more
trustworthy, and more automatic** — without ever breaking what already works. Every
phase is gated by the evidence discipline the project is built on: a change is only
done when the verification suite (`scripts/verify.sh`) and the consistency gate stay green.

---

## Phase 1 — Protect & analyze the current system  *(in progress)*

Goal: develop without breaking the working system.

- [x] Compare GitHub version with the local working tree (`git fetch`; local == `origin/main`).
- [x] Review all agent instructions (`agents/*.md`).
- [x] Review skill files (`skills/*/SKILL.md`).
- [x] Analyze `scripts/track.mts` functions.
- [x] Test the current task flow end-to-end (tracker gates in `verify.sh`).
- [x] Run the existing tests and record results (`verify.sh` → 42/42 green).
- [x] Ensure critical files are recoverable (Git history + `.opencode/.backups/` on install).
- [x] Add regression tests that preserve current behavior:
  - agent **modes** — DeveloperCore is the only `primary`; the 6 specialists + Tester are `subagent`;
    orchestrator holds a `subagent` allow rule for each (locked in `check-consistency.mts`).

## Phase 2 — Automatic Task Planner  *(P0 — in progress)*

Analyze the user's request automatically; split big tasks into small ones with explicit
acceptance criteria; decide which specialists are needed; detect dependencies and missing
requirements; validate the plan before executing; record the plan in the Tracker.

Principle (matches the router note): **the AI proposes, deterministic rules validate** — no
separate AI planner agent; the validator is testable and cannot be talked out of a "no".

**Built (v1 — deterministic gate):**
- `scripts/plan-check.mts` — validates `tasks/PLAN.md` (embedded ```` ```plan ```` JSON). Hard
  rules: unique stable `TASK-N` ids, valid specialist, non-empty `criteria` + `command`,
  `dependsOn` references exist and form a **DAG**, no two independent tasks share a file.
  Soft warnings: missing `files`, duplicate criteria, empty `request`. Exit 0 = assignable.
- Orchestrator: a planning step (draft → validate → assign) + `plan-check.mts` shell permission.
- `verify.sh` §4c gates: valid plan passes; dependency cycle / file clash / missing plan block rejected.

**Next:** dependency/matrix refinement, optional `plan_ref` linkage in the Tracker, and
missing-requirement heuristics.

## Phase 3 — Automatic Agent Router  *(P0)*

Route each task to the right specialist: task-type selection, tech-stack detection,
file/folder-based matching, multi-specialist tasks, supported-technology fallback, and
logged reasoning. First version = deterministic rules that validate an AI-proposed choice,
not a separate AI agent.

## Phase 4 — Dependency Resolver & Scheduler  *(P0)*

Build the task dependency graph; run independent tasks in parallel; order dependent tasks;
detect agents writing to the same file and prevent clashes; block downstream tasks when a
dependency fails; configurable max-parallelism; recovery for half-finished tasks.

## Phase 5 — Verification Engine & Tracker integrity  *(P0)*

Per-task acceptance criteria; record which criteria the Tester verified; specialist-level
PASS/FAIL; **prevent a PASS from silently spreading to other specialists**; store real test
output; report coverage; record failure reasons; block "unverified = done". Tracker:
transactional state changes, atomic events, owner-checked heartbeat, safe lease expiry,
crash recovery, preserved retry history, per-task evidence links, SQLite migration tests.

## Phase 6 — Security & OpenCode compatibility

Safe shell execution (remove `shell: true` where possible), isolated test environment,
file-access boundaries, path-traversal checks, no secrets in logs, centralized permission
validation, a threat model. Keep the OpenCode integration intact: agent definitions, skill
system, standardized inter-agent messaging, non-breaking install, model choice in config,
multi-provider compatibility tests, version-compatibility checks, install/uninstall tests.

## Phase 7 — Open-source v0.2

ARCHITECTURE.md · ROADMAP.md · CONTRIBUTING.md · SECURITY.md · CHANGELOG.md · GitHub Actions
CI · Linux/Windows/macOS tests · sample project & usage scenarios · install documentation.

---

## Ground rules (apply to every phase)

1. `bash scripts/verify.sh` must stay green — it is the regression baseline.
2. No phase ships without its own regression tests for the new behavior.
3. The evidence chain (PASS only via Tester, command locked at assign, tracker runs the
   command) is sacred — later phases may strengthen it, never bypass it.
4. Version stays **0.1.0** until v0.2 is deliberately released.
