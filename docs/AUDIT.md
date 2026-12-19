# DeveloperCore Audit — Claims vs. Evidence

**Version:** 0.1.0 · **Date:** 2026-12-19 · **Scope:** verification of the existing system only.
No code, agent, or skill was added or changed to produce this document.

## 1. Purpose and method

The goal is to **prove the current system is correct**, not to add features. Evidence comes from
four sources, and this document deliberately labels every claim with the class of evidence that
supports it:

- **`[V] Verified`** — observed through command output or a live session in this audit.
- **`[I] Inferred`** — concluded from reading code/frontmatter; the behaviour was **not**
  runtime-tested. This is an assumption until a test proves it.
- **`[N] Not testable here`** — environment limitation (e.g. Windows).

Verification sources: `scripts/verify.sh` (55 checks, 0 fail), targeted tracker tests against a
throwaway `DEVELOPERCORE_TRACK_DB`, code inspection of agent frontmatter and `track.mts`, and
live OpenCode sessions from earlier in this project's history.

> **Why this distinction matters:** a check backed by command output is evidence. A check backed
> by "I read the code and it looks right" is a hypothesis. Mixing the two would overstate what
> has actually been proven — the exact failure mode this project exists to prevent.

## 2. Current agent structure

| Check | Class | Result |
| --- | --- | --- |
| The 7 agents' task definitions are correct | `[V]` | Frontmatter names: Backend, Database, DeveloperCore, Frontend, Mobile, Security, Tester. Each body scopes one domain; live sessions launched them as primary + 6 subagents. |
| Responsibilities overlap | `[I]` | Analysis: the orchestrator reviews diffs (main loop step 4), Security audits, Tester tests. This is **defence in depth by design**, not a contradiction — but it is a judgement, not a measured behaviour. |
| Each agent works only in its specialty | `[I]` | Prompt says "implement only this item"; frontmatter gives specialists `edit: "*"`. Scope is **prompt-level**, not permission-level. Whether a specialist actually stays in scope was **not runtime-tested** — see Finding I-1. |
| Agent instructions are mutually consistent | `[I]` | Code inspection found no contradiction: one task, evidence, report back. Not a runtime test. |
| Orchestrator selects the right agent | `[V]` | `router.mts` was tested with a matching plan (pass) and a mismatched plan (`--strict` rejects, advisory warns); live trials delegated to Backend/Tester correctly. |

## 3. Orchestrator and the two models

| Check | Class | Result |
| --- | --- | --- |
| The two models' roles are clearly separated | `[V]` | Agent files + installer output: DeveloperCore/Tester share the verification-chain model; the five specialists share the economical model. Roles are defined in agent bodies. |
| Orchestrator splits tasks correctly | `[V]` | `plan-check.mts` gates (ids, criteria, DAG, file clash) are in `verify.sh` and were exercised with valid/invalid plans. |
| Specialists receive sufficient context | `[I]` | The context package is *written into* the subagent prompt in the orchestrator instructions; whether the delivered context was sufficient in a real task was **not measured**. |
| Wrong agent selection is detectable | `[V]` | `router.mts --strict` turned a deliberate Frontend-file/Backend-specialist mismatch into a failure; advisory mode warned. |
| Specialist results are really verified | `[V]` | Tester cannot edit production code; `track.mts` runs the recorded command itself and requires exit 0; live trials produced linked PASS records. |

## 4. Task Tracker and SQLite

| Check | Class | Result |
| --- | --- | --- |
| Task ownership is checked correctly | `[I]` | `owner`/`lease` exist and `heartbeat` refreshes them, but reading `finish` shows **no owner check**. Not runtime-tested — Finding I-2. |
| One agent can finish another agent's task | `[I]` | At tracker level, technically yes (no owner check). At permission level, specialists cannot invoke `track.mts` at all and the Tester is limited to `finish/show/list/summary`. Both conclusions come from code inspection. |
| Concurrent operations keep data consistent | `[V]` | WAL + `busy_timeout` + atomic claim; `verify.sh` runs two concurrent `assign` calls and asserts exactly one wins. |
| Task states advance correctly | `[V]` | Targeted test: `assign → start → implemented`, Tester `finish PASS`, linked specialist → PASS. Invalid transitions rejected by the tracker. |
| Tasks recover after restart | `[V]` / `[I]` | `[V]`: the tracker gates for lease/`next`/stale claims are in `verify.sh`. `[I]`: an actual interrupted live session was **not** replayed in this audit. |

## 5. PASS / FAIL system

| Check | Class | Result |
| --- | --- | --- |
| PASS without a test | `[V]` | **Impossible by code**: PASS only on a Tester record, command locked at assign, tracker runs that exact command, exit 0 required. Multiple negative gates in `verify.sh`. |
| One task's PASS affects other tasks | `[V]` | Propagation is limited to `implemented` records with the **same `task_ref`**; a verify gate covers out-of-order/unimplemented cases. |
| FAIL handled correctly | `[V]` | FAIL requires a concrete reason; re-FAIL without `retry` is refused; attempt limit escalates to the user (verify gates). |
| Evidence linked to TASK-ID | `[V]` | `task_ref`, `files`, `evidence`, and append-only `events` are columns on the record; `report`/`show` display them. |
| Tester verifies independently | `[V]` | Tester `edit` deny for production code; the tracker — not the agent — executes the command and stores the output. |

**Verified critical distinction:** `PASS` means *acceptance criteria were verified by command
output*, not *the agent said it finished*. This is enforced in `track.mts` code.

## 6. Security

| Check | Class | Result |
| --- | --- | --- |
| File access limited | `[V]` | Orchestrator edit limited to `tasks/`, `docs/`, `AGENTS.md`; `.opencode/**` closed to all; verified by permission gates and a clean repo self-scan. |
| Terminal commands safe | `[V]` | Orchestrator shell is a narrow allow-list; `sqlite3*`, `python3 -c *`, `python -c *` hard-denied. |
| Shell-injection risk | `[I]` | The command is locked at assign time and cannot be swapped later, but the command text itself is **not sanitized**. Code inference, not a runtime exploit test. |
| Secrets in logs | `[I]` | Evidence stores command output; a command that prints a secret would persist it. Code inference — Finding I-3. |
| Agent instructions changed without authorization | `[V]` | `.opencode/**` is read-only for every agent; consistency gate locks agent definitions. |
| Secrets leak into test evidence | `[I]` | Same as "Secrets in logs" — possible by design of evidence capture; not observed in a real run. |

## 7. OpenCode compatibility

| Check | Class | Result |
| --- | --- | --- |
| All agents load correctly | `[V]` | Live sessions: 1 primary + 6 subagents; clean-install test produced all 7 files. |
| Model settings applied | `[V]` | Installer output + `/api/agent` showed the two-tier model assignment. |
| Agent permissions work | `[V]` | Live runs produced real permission denials exactly where configured (e.g. orchestrator shell). |
| Clean install succeeds | `[V]` | `verify.sh` both installer paths; fresh-project install + `track.mts init`. |
| Installer files consistent | `[V]` | Internal consistency gate 42/42 across install.py/sh/ps1/bat, rosters and README. |
| `verify.sh` succeeds | `[V]` | 55 ok, 0 fail at the time of this audit. |

## 8. Documentation

| Check | Class | Result |
| --- | --- | --- |
| README describes the current system accurately | `[I]` | Read and cross-checked against code; not a machine-verified equivalence. |
| Agent definitions match documentation | `[V]` | Consistency gate checks roster names across agents, tracker, installers and README. |
| Installation instructions current | `[V]` | Fresh-project install followed the documented flags and succeeded. |
| Known limitations stated openly | `[V]` | README "Honest limitations" + `SECURITY.md` list coarse-scan, Windows, single-machine, pattern-permission limits. |
| **Assumptions separated from real findings in AUDIT/ROADMAP** | **`[V]` after this revision** | This document labels every check `[V]`/`[I]`/`[N]`; section 9 separates verified findings from inferred assumptions. `AGENT-ROADMAP.md` does the same. |

## 9. Findings — separated by evidence class

### 9.1 Empirically verified findings `[V]`

- PASS is impossible without a recorded command exiting 0; negative gates reject ad-hoc commands.
- Propagation is confined to the same `task_ref`; unfinished records are never auto-passed.
- Concurrent `assign` yields exactly one claim; dependency cycles and clashes are refused.
- State transitions, retries and the attempt limit behave as documented.
- The repo's own scripts scan clean with `security-check.mts` after the Phase 6 hardening.
- Clean install produces 7 agents, all scripts/commands, and a working tracker.
- GitHub language bar reports TypeScript (after `.gitattributes` took effect).

### 9.2 Inferred assumptions — NOT runtime-tested `[I]`

- **I-1 Specialist scope:** `edit: "*"` in specialist frontmatter suggests a specialist *could*
  edit outside its task; the prompt says it should not. No test exercised an actual out-of-scope edit.
- **I-2 `finish` ownership:** reading `finish` suggests no owner check; access control lives in
  agent permissions. A clean cross-agent finish test was not completed (an earlier attempt hit an
  ID collision and instead validated that Tester records reject `implemented`).
- **I-3 Evidence/secret:** evidence stores command output, so a secret printed by a command would
  be persisted. No real secret was observed in evidence.
- **I-4 Shell-injection:** commands are locked at assign time but not sanitized; no exploit test.
- Candidate-agent overlap/cost scores in `AGENT-ROADMAP.md` are analysis, not measured facts.

### 9.3 Not testable in this environment `[N]`

- Windows installer behaviour (`install.bat`, `install.ps1`) — syntax-checked only.
- Real multi-user concurrent sessions beyond the scripted concurrent-assign test.
- Model-judgement items ("analyses correctly", "stays in scope by judgement").

## 10. Verdict

The core invariant — **claims are not accepted; only command output counts** — is implemented in
code and empirically verified. Everything in section 9.1 is evidence-backed. Everything in
9.2 is a clearly labelled assumption that still needs a runtime test before any code change.
Section 9.3 items are honest environment limits.

## 11. Scope note

Verification only. No feature, agent, or skill was added. Improvement priorities are in
`AGENT-ROADMAP.md`, where inferred findings are explicitly marked as requiring a test first.
