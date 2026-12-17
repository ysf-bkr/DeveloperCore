# {{PROJECT_NAME}} Project — Software Development Rules

> Managed by DeveloperCore. This file is the project's **single normative rule source**.
> Rules are updated in this file as the user requests; no separate standards file is opened (it can be added later if needed).

## Table of Contents
1. [General Principles](#general-principles)
2. [Project Structure](#project-structure)
3. [Coding Standards](#coding-standards)
4. [Git and Version Control](#git-and-version-control)
5. [Code Review Process](#code-review-process)
6. [Metrics and KPIs](#metrics-and-kpis)
7. [Deployment Rules](#deployment-rules)

---

## General Principles

### Code Quality
- **Clean Code**: code must be readable, understandable, and easy to maintain
- **DRY**: avoid code repetition
- **KISS**: prefer simple solutions
- **YAGNI**: don't add features not needed right now
- **SOLID**: especially Single Responsibility — every module/function does exactly one job

### Performance
- Avoid unnecessary API calls
- Optimize database queries (indexes, JOINs, select only needed columns instead of `SELECT *`)
- Use lazy loading, minimize bundle size

### Security
- Sensitive data lives **only** in `.env`; `.env` is git-ignored, `.env.example` template is committed
- Always validate input
- Passwords are hashed with bcrypt (`bcrypt.hash(pw, 10)`) and never returned in API responses
- JWT secret: random, min 32 characters; `Authorization: Bearer` header; expiration required
- Parameterized queries only — never build SQL with string concatenation
- CORS allowlist from `.env` (no `*` in production), `helmet()`, rate limits (login: 5 attempts / 15 min)
- Never log passwords or tokens

---

## Project Structure (Monorepo)

**All development happens under the `apps/` folder**, each application in its own independent directory:

```
project/
├── apps/
│   ├── backend/     # Node.js + Express + TypeScript + Prisma (API and database)
│   ├── frontend/    # React Web
│   └── mobile/      # React Native CLI
├── docs/            # Project documents (DeveloperCore numbered)
├── tasks/           # TODO, STATUS, VERIFICATION, DONE
├── AGENTS.md
└── opencode.json
```

- Each application manages its own `package.json`, dependencies, and scripts.
- Verification commands (`lint`, `test`) run inside the relevant app directory (e.g. inside `apps/backend`).
- A new application type is opened under `apps/<name>` when needed — added as needed (YAGNI).

---

## Coding Standards

> **Stack note:** the stack sections below describe the default stack (Node/TS/Prisma + React + React Native). If this project's detected stack is different (Go, Rust, Vue, Next.js, …), replace those sections with the rules of the matching stack skill (`go-backend`, `rust-backend`, `vue-frontend`, `nextjs-fullstack`, `typescript`) and record the project's real verification commands. Existing project conventions win over skill defaults; skills are the quality baseline, not a mold.

### Naming

| Kind | Convention | Example |
| --- | --- | --- |
| React component | PascalCase | `HomeScreen.jsx`, `PostCard.jsx` |
| React hook | camelCase + `use` prefix | `useAuth.js`, `useFetch.js` |
| Utility | camelCase | `formatDate.js` |
| Controller / Service / Route / Model | `controller.` / `service.` / `route.` / `model.` prefix | `controller.users.js` |
| Constants | UPPER_SNAKE_CASE | `API_ENDPOINTS.js` |

- Variables/functions camelCase: `fetchUserData`, `handleSubmit`
- Booleans start with `is`/`has`/`can`: `isActive`, `hasPermission`
- Identifiers and comments are written in English:

```javascript
// ✅ Correct
const fetchUserData = async (userId) => {
  // Fetches user data from the API
  return await api.get(`/users/${userId}`);
};
```

### Backend (Node.js + Express + TypeScript + Prisma)

- Layer flow: **Route → Controller → Service → Repository**
  - `routes/`: endpoints + middleware only; `controllers/`: HTTP request/response (no business logic); `services/`: all business logic; `repositories/`: all Prisma data access
- Database: Prisma ORM; schema in `prisma/schema.prisma`; migrations are reversible and sequential (`prisma migrate dev` / `prisma migrate deploy`)
- Models: `uuid` primary keys, `createdAt`/`updatedAt` timestamps, `@@index` where queried, relations with explicit `onDelete` rules
- Multi-model writes use `prisma.$transaction()`
- Input validation with Zod schemas at the route/controller boundary; never trust `req.body`
- Errors use the `AppError` class (`new AppError('User not found', 404, 'USER_NOT_FOUND')`) and go to the global error handler via `next(error)`
- Response helpers: `successResponse`, `paginatedResponse`, `errorResponse`
- Pagination is mandatory on list endpoints; N+1 queries are forbidden (use `include`/single query, check with Prisma query logging)
- Every route documented with Swagger (`/api-docs`)
- Logging with Winston (`error/warn/info/http/debug`), Sentry in production

### TypeScript rules (strict)

- `tsconfig.json` must have `"strict": true`; ESLint `@typescript-eslint/no-explicit-any` is an error
- **`any` is forbidden.** Use `unknown` + type narrowing/guards, or proper generics. No drive-by `as any` casts — a cast is a claim; justify it in a comment or remove it
- `@ts-ignore` is forbidden; if suppression is truly unavoidable use `@ts-expect-error` **with a reason comment**
- No non-null assertions (`!`) unless the value is provably non-null from a preceding guard
- Public function boundaries (controllers, services, repositories) must have explicit return types

### Frontend (React Web)

- Structure: `src/components` (common + layout), `pages`, `hooks`, `services`, `context`, `utils`, `constants`, `styles`
- API calls go through a single `services/apiClient.js` (axios; interceptor adds the token, 401 → login)
- Performance: `memo`, `useMemo` (expensive computation), `useCallback` (reference stability); `renderItem` defined outside
- Every screen handles loading / empty / error states with clear messages

### Mobile (React Native CLI)

- Structure: `src/screens`, `components`, `navigation`, `services`, `hooks`, `context`, `utils` (AsyncStorage wrapper), `constants`, `assets`
- Lists use `FlashList` (`estimatedItemSize`, `keyExtractor`); only if `FlatList` is unavoidable: `keyExtractor`, `getItemLayout`, `maxToRenderPerBatch={10}`, `windowSize={5}`, `removeClippedSubviews`
- Hermes enabled; `react-native-fast-image` for image caching; avoid inline arrow functions
- Never claim "live" without device test evidence

### Testing and Quality

- ESLint (`no-unused-vars: error`, `prefer-const: error`), Prettier (`singleQuote`, `printWidth: 100`)
- Unit: Jest (service/model); Integration: Supertest (routes: status + body)
- Coverage target >70%; tests written with real data/conditions
- Linter errors block review

---

## Git and Version Control

### Branch Strategy

```
main (production)
  ├── develop (development)
  │   ├── feature/{{feature-name}}
  │   ├── bugfix/{{bug-name}}
  │   └── refactor/{{topic}}
  └── release/v{{version}}
```

- `main`: merge-only, no direct commits. Critical issue: `hotfix/{{topic}}`.

### Commit Messages (Conventional Commits)

```
feat:     new feature           fix:       bug fix
refactor: improvement           docs:      documentation
test:     tests                 chore:     build/dependency
style:    formatting            perf:      performance
```

- Short description in English and imperative mood: `feat(mobile): add prayer time notification`
- One commit, one job; message ≤ 72 characters

### Pull Request Rules

1. Title in Conventional Commits format: `feat(mobile): ...`
2. Changes explained clearly, item by item
3. Before/after screenshots **required** for UI changes
4. Test scenario stated and its output attached
5. No merge without at least 1 approval

---

## Code Review Process

### Checklist
- [ ] Does the code work? Are all edge cases handled? Is error handling correct?
- [ ] Is test coverage sufficient? Is the code readable? Are names meaningful? Is DRY applied?
- [ ] Is input validation done? Is any sensitive data exposed?

### Comment Codes
- `✅ LGTM`: approval · `💡 Suggestion`: improvement · `❓ Question`: unclear point
- `🐛 Bug`: defect (fix required) · `📝 Docs`: documentation gap

---

## Metrics and KPIs

- **Code Coverage**: >70% · **Technical Debt Ratio**: <5% · **Code Duplication**: <3%
- **App Launch Time**: <2s · **Crash-free Rate**: >99.5% · **API Response Time**: <200ms

---

## Deployment Rules

- [ ] All tests pass · Code review completed and approved
- [ ] Documentation updated · Environment variables added to production
- [ ] Database migrations ready and rollback tested · Rollback plan exists

---

## DeveloperCore Rules (agent loop)

- Single task source: `tasks/TODO.md`. An item counts as "passed" only with command-output evidence in `tasks/VERIFICATION.md`.
- Verification commands are configured per project (e.g. `npm run lint`, `npm test` inside `apps/backend`).
- Relevant skills are loaded before code: `backend-dev-guidelines`, `frontend-design`, `security-and-hardening`, `react-native-best-practices`, `webapp-testing`, `theme-factory`.
- No examples/drafts only; work is completed and proven.

---

**Last Updated**: {{DATE}}
**Owner**: Development Team