---
name: go-backend
description: Professional Go backend standards — service/API structure, error handling, database access, concurrency, testing and tooling. Use for Go, Golang, net/http, chi, gin, Fiber, sqlc, pgx tasks; Go microservices and CLIs.
---

# Go Backend Standards

Senior Go engineer discipline. Rules are hard unless the project `AGENTS.md` says otherwise.

## Layout

```text
cmd/<app>/main.go   -> entrypoint only: wiring + os.Exit on error
internal/           -> private app code (packages by domain, not by layer)
  <domain>/         -> service logic, repository, models live together
migrations/         -> SQL migrations (up/down), applied by the tool of record
```

- `main()` does wiring only; no business logic in `cmd/`.
- Packages by domain (`internal/users/`), not by layer — unless the project already uses layers; then preserve the existing shape.
- No `pkg/` dumping ground; if it's not importable by design, it's `internal/`.

## Errors and panics

- Wrap with context: `fmt.Errorf("load user %d: %w", id, err)` — always `%w`, never lose the chain.
- Sentinel errors for expected cases (`var ErrNotFound = errors.New(...)`); `errors.Is`/`errors.As` at boundaries.
- **Panics are forbidden in request/business paths.** Reserve for truly unrecoverable programmer errors; recover only at middleware boundaries (HTTP handler wrapper) and log + 500.
- Never ignore errors: `_ = f()` requires a comment justifying it.

## HTTP services

- Prefer stdlib `net/http` (Go 1.22+ routing) or `chi`; don't add gin/Fiber unless the project already uses one.
- **Every** external call has a timeout (`http.Client{Timeout: ...}`, `context.WithTimeout`). No unbounded waits.
- Graceful shutdown: `signal.NotifyContext` + `http.Server.Shutdown` with a deadline.
- Handlers: decode → validate → call service → encode. Validation at the boundary with explicit checks or a validator lib; never trust `r.Body`.
- Middleware order: recover → request-id/logging → auth → timeout → handler.

## Database

- `database/sql` + `pgx` driver, or `sqlc` for typed queries when the project uses it. ORM only if the project already has one.
- Migrations are sequential, reversible, and checked in. No manual schema edits in prod.
- Context on every query: `db.QueryContext(ctx, ...)`.
- Transactions for multi-write operations; explicit `ROLLBACK` on error paths (`defer` + err check).
- N+1 is a defect: batch or join.

## Concurrency

- `context.Context` is the first parameter of every blocking function; pass it, don't store it in structs.
- Goroutine leaks are defects: every `go func` has a shutdown story (ctx cancellation or WaitGroup owned by a struct).
- Prefer channels for ownership transfer, mutexes for shared state — not both for the same data.
- Run tests with `-race` always; a race found later is a race shipped.

## Testing

- Table-driven tests for logic; `httptest` + real handlers for HTTP (test the real router, not a mock of it).
- **Mock policy:** mock the boundary you don't own (external APIs); never mock the thing under test. Real DB in integration tests (testcontainers or a temp instance) when AGENTS.md requires it.
- `t.Parallel()` where safe; no sleep-based synchronization.

## Tooling (verification commands)

```bash
go build ./... && go vet ./...
gofmt -l . && goimports -l .        # both must print nothing
golangci-lint run                    # if configured
go test -race ./...
```

All must exit 0 before a task is "done". Fix lint errors yourself; no `//nolint` without a reason comment.
