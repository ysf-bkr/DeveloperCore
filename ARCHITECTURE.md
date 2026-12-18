# Architecture

DeveloperCore is a multi-agent orchestration package for OpenCode. Its single job: drive a
software project to completion against documented acceptance criteria, with **every step proven
by command output** — "done" means *verified*, never *claimed*.

## The three roles

| Role | Agent | Does |
| --- | --- | --- |
| **Orchestrator** | `DeveloperCore` (primary) | Plans, writes tasks, dispatches, reviews, records. **Never writes code.** |
| **Specialists** | Backend, Frontend, Database, Mobile, Security (subagents) | Implement one task each. |
| **Verifier** | Tester (subagent) | Writes and runs real tests; the only role that can record `PASS`. |

The chain is one-directional: only the orchestrator launches subagents; subagents cannot launch
each other.

## Components

```
DeveloperCore/
├── agents/            7 agent definitions (permissions + instructions)
├── scripts/
│   ├── track.mts            SQLite evidence tracker (the enforcement core)
│   ├── plan-check.mts       Phase 2 — deterministic plan validator (hard gate)
│   ├── router.mts           Phase 3 — specialist-alignment validator
│   ├── scheduler.mts        Phase 4 — dependency resolver / batch scheduler
│   ├── security-check.mts   coarse static security scan (optional gate)
│   ├── check-consistency.mts cross-file consistency gate
│   └── verify.sh            the full local verification suite (the regression baseline)
├── commands/          7 slash commands (/tasks, /task-*, /security-scan)
├── skills/            15 domain skills
├── instructions/      skill-auto matching rules
├── templates/         AGENTS.md + tasks/ scaffolding
└── install.{py,sh,ps1,bat}   installers (Python optional)
```

All scripts are **TypeScript (`.mts`), zero-dependency**, executed directly through Node
type-stripping (Node ≥ 22.6). No build step, no `tsc`.

## Task lifecycle

```
request
  → orchestrator drafts tasks/PLAN.md (split, criteria, specialist, files, command, dependsOn)
  → plan-check.mts   (hard gate: ids, criteria, DAG, file-clash)      [Phase 2]
  → router.mts       (specialist matches the task's files/keywords)   [Phase 3]
  → scheduler.mts    (topological batches, max-parallel, no clash)    [Phase 4]
  → for each task:
       track.mts assign  (specialist + Tester records; command locked at assign)
       subagent → specialist implements → finish implemented
       subagent → Tester runs tests → track.mts finish PASS
       tracker runs the recorded command itself; exit 0 → PASS
       PASS propagates only to 'implemented' specialist records
  → FAIL → retry (max 3 per task/agent) → escalate to human
```

## The evidence chain (the invariant everything protects)

1. `PASS` exists **only** on Tester records.
2. The verification command is **locked at assign time**; the tracker runs that exact command
   and requires exit 0. An ad-hoc command is rejected as a mismatch.
3. Evidence (command + output + exit code) is stored by the tracker; transitions are
   **append-only**; every event records an `actor`.
4. `FAIL` requires a concrete reason and cannot be overwritten without `retry`.
5. Unfinished (`assigned`/`running`) specialist records are **never** auto-passed.

These are enforced in `track.mts` code and locked by `verify.sh` — not by agent promises.

## Design principles

- **AI proposes, deterministic rules validate.** The planner/router/scheduler are rule engines;
  the evidence chain is code. Nothing critical rests on a model "behaving".
- **Least privilege.** Each agent gets only what its role needs; `.opencode/**` is read-only
  for everyone; specialists cannot touch the tracker.
- **Don't break the working system.** `verify.sh` is the regression baseline; every phase adds
  gates to it. Version stays `0.1.0` until v0.2 is deliberately released.
- **Zero dependencies.** Anything that runs must work on any machine with OpenCode (which ships
  Node). Python is optional and only enriches the installer.

See `ROADMAP.md` for the phased v0.2 plan and `SECURITY.md` for the threat model.
