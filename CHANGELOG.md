# Changelog

## 0.1.0 — 2026-12-18

First public release: multi-agent, evidence-driven orchestration for OpenCode.

### Package

- 7 agents: DeveloperCore orchestrator (primary) + Backend / Frontend / Database / Mobile / Security specialists + Tester (subagents; single-direction chain)
- 15 skills (Node/TS/Go/Rust, React/Vue/Next/RN, security, testing, theming, MCP)
- 7 slash commands (`/tasks`, `/task-add`, `/task-filter`, `/task-show`, `/task-finish`, `/task-retry`, `/security-scan`)
- SQLite evidence tracker (`scripts/track.mjs`, zero dependencies, `node:sqlite`): PASS exists only on Tester records; the verification command is locked at assign time and executed by the tracker itself (exit 0 required); append-only event log; retry limit 3 per (task id, agent) with escalation
- Installers for macOS/Linux/Windows (Python optional — bash, PowerShell and Node fallbacks; dynamic model resolution against the real `opencode models` list)
- Optional TokenEconomizer plugin linkage (`--no-tokeneconomizer` to skip)
- Local verification suite: `scripts/verify.sh` (32 checks) + `scripts/check-consistency.mjs` cross-file consistency gate, wired into the pre-commit hook

### Defaults

- Bundled default models are OpenCode's free `opencode/*` models (no API key needed): `opencode/nemotron-3.5-super-vl-free` for the verification chain (DeveloperCore + Tester), `opencode/deepseek-v4.1-flash-free` for the specialists

### Hardening included in this release

- Tester shell permissions: catch-all deny ordered first (OpenCode "last match wins"); tracker access narrowed to `finish`/`show`/`list`/`summary` (no `assign`/`retry` — closes a self-assignment escalation path); Go/Rust test runners and monorepo `npm --prefix` patterns added
- PASS propagation applies **only** to specialist records that reached `implemented`; unfinished records are surfaced to the orchestrator instead of silently passing
- Specialist implementation notes are preserved on propagation (`original note | via Tester #id`)
- An already-FAIL record cannot be re-FAILed without `retry` — failure reasons are never overwritten
- Stable task ids (`TASK-N`) mandated as the tracker `task_ref` (attempt counting and propagation key on it)
- Installer consistency: canonical `/install` command text shared by all three installers; backup-before-replace in every installer (under `.opencode/.backups/`, outside discovery paths); provider merge semantics aligned (project config wins); PowerShell reads/writes files via .NET UTF-8 (no ANSI corruption, JSON written **without BOM**); `install.bat` prefers the `py` launcher over the Microsoft Store `python` stub
- `security-check.mjs`: prose files (`.md`, `.txt`) skipped to avoid documentation false positives; per-line opt-out via `security-check:ignore`
- Missing `LICENSE.txt` files added for `theme-factory`, `webapp-testing` (Apache-2.0) and `react-native-best-practices` (MIT)
- `templates/AGENTS.md` mobile list guidance aligned with the RN skill (FlashList)
