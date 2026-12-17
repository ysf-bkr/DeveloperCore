---
name: rust-backend
description: Professional Rust backend standards — axum/actix services, error handling without unwrap, ownership discipline, sqlx, async safety, testing and tooling. Use for Rust, Cargo, tokio, axum, actix-web, reqwest tasks.
---

# Rust Backend Standards

Senior Rust engineer discipline. The compiler is the first reviewer; these rules go beyond it.

## Layout

```text
src/
  main.rs        -> entrypoint: config load, wiring, serve
  lib.rs         -> public API of the crate (if library + binary)
  <domain>.rs    -> modules by domain
migrations/      -> sqlx migrations
```

- Workspace (`Cargo.toml [workspace]`) for multiple crates; a single crate until there is a proven reason to split.
- Public API minimal: `pub` only what crosses a crate/session boundary.

## Errors

- Library code: `thiserror` enums with typed variants. Application code: `anyhow` at the top (main/server), `Result<T, AppError>` below.
- **`unwrap()`/`expect()` are forbidden in non-test, non-example code** — except provably-infallible cases (e.g. `Arc::new`, already-validated regex) with a comment saying why.
- `?` over match-chains; convert at boundaries with `map_err` + context (`anyhow::Context`).
- Never swallow errors: `let _ = ...` requires a justifying comment.

## HTTP services (axum default)

- `axum` on `tokio`; `tower-http` for tracing/CORS/timeout middleware.
- Timeouts on every external call (`reqwest::Client` with `.timeout()`, `tokio::time::timeout` around untrusted futures). No unbounded awaits.
- Graceful shutdown via axum's `with_graceful_shutdown` + ctrl-c signal.
- Extractors at the boundary: `Json<T>` with `Deserialize` + manual validation or `validator` derive; reject malformed input with 400 before business logic.
- State: `Arc`-shared config/db pool in `State`; no `static mut`, no global singletons.

## Async discipline

- **Never block the async runtime:** no `std::thread::sleep`, no sync IO in async fns — use `tokio::task::spawn_blocking` for CPU/sync work.
- No `Mutex` across `.await` points without checking `Send`; prefer `tokio::sync` types.
- `JoinHandle`s are owned or awaited; fire-and-forget `tokio::spawn` needs a task supervisor story (shutdown drain).

## Database (sqlx)

- Compile-time checked queries (`sqlx::query!`) when an offline DB/`DATABASE_URL` is available; otherwise `query_as` with explicit types and a comment.
- Migrations via `sqlx migrate`; sequential, reversible, checked in. No ad-hoc schema edits.
- Transactions for multi-write ops: `mut tx = pool.begin().await?` + explicit commit/rollback.
- Connection pool sized deliberately; no per-request pool creation.

## Testing

- Unit tests in-module (`#[cfg(test)]`), integration tests in `tests/` against the real app (`tower::ServiceExt::oneshot` on the router — no live server needed).
- **Mock policy:** mock external HTTP with `wiremock`/`mockito` at the boundary only; never mock the unit under test. Real Postgres (testcontainers or temp instance) for DB integration when AGENTS.md requires.
- `#[tokio::test]` for async; no sleep-based synchronization.

## Tooling (verification commands)

```bash
cargo build --all-targets
cargo clippy --all-targets -- -D warnings
cargo fmt --check                     # must print nothing
cargo test --all
cargo sqlx prepare --check            # if offline query cache is used
```

All exit 0 before "done". Clippy warnings are errors (`-D warnings`); `#[allow(...)]` requires a reason comment.
