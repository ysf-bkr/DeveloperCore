#!/usr/bin/env node
/**
 * DeveloperCore subagent task tracker (SQLite via node:sqlite, no dependencies).
 *
 * Node port of the original Python tracker — OpenCode always ships with Node, so the
 * tracker needs no Python at all. Same enforcement model:
 *   * PASS exists only on Tester assignments. The tracker itself executes the
 *     verification command recorded at assign time, stores the output and the
 *     exit code, and records PASS only when the exit code is 0.
 *   * Specialist assignments end in `implemented`; when a Tester record passes,
 *     every linked specialist record for the same task_ref that reached
 *     `implemented` is marked PASS (unfinished records are never passed).
 *   * FAIL requires a concrete reason and cannot be re-recorded without a
 *     retry. Retries open a new attempt for the same (task_ref, agent) pair,
 *     at most MAX_ATTEMPTS; then escalate to the user.
 *   * Every transition is appended to an event log; nothing is overwritten.
 *
 * DB: <project>/.opencode/tasks.db (override with DEVELOPERCORE_TRACK_DB).
 * Requires Node >= 22.5 with node:sqlite (stable on current releases).
 */
import { DatabaseSync } from "node:sqlite";
import { spawnSync } from "node:child_process";
import { mkdirSync } from "node:fs";
import path from "node:path";

const DEFAULT_DB = path.join(process.cwd(), ".opencode", "tasks.db");
const DB = process.env.DEVELOPERCORE_TRACK_DB || DEFAULT_DB;
const CMD_TIMEOUT = parseInt(process.env.DEVELOPERCORE_CMD_TIMEOUT || "600", 10);
const MAX_ATTEMPTS = parseInt(process.env.DEVELOPERCORE_MAX_ATTEMPTS || "3", 10);
const EVIDENCE_MAX = 4000;

const VALID_AGENTS = new Set([
  "DeveloperCore", "Backend", "Frontend", "Database", "Mobile", "Security", "Tester",
]);
const STATES = new Set(["assigned", "running", "implemented", "PASS", "FAIL"]);

// Full ISO-8601 UTC timestamp (with milliseconds and Z) — unambiguous and sortable.
const now = () => new Date().toISOString();

function db() {
  mkdirSync(path.dirname(DB), { recursive: true });
  const con = new DatabaseSync(DB);
  con.exec(`CREATE TABLE IF NOT EXISTS assignments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    task_ref TEXT NOT NULL,
    agent TEXT NOT NULL,
    description TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'assigned',
    note TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    criteria TEXT NOT NULL DEFAULT '',
    command TEXT NOT NULL DEFAULT '',
    evidence TEXT NOT NULL DEFAULT '',
    verification_ref TEXT NOT NULL DEFAULT '',
    attempt INTEGER NOT NULL DEFAULT 1
  )`);
  con.exec(`CREATE TABLE IF NOT EXISTS events (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    task_id INTEGER NOT NULL,
    from_status TEXT NOT NULL,
    to_status TEXT NOT NULL,
    note TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL
  )`);
  return con;
}

const fail = (msg) => { console.error(msg); process.exit(1); };

function checkAgent(agent) {
  if (!VALID_AGENTS.has(agent)) {
    fail(`ERROR: unknown agent '${agent}'. Valid: ${[...VALID_AGENTS].sort().join(", ")}`);
  }
  return agent;
}

function getTask(con, id) {
  const i = Number(id);
  if (!Number.isInteger(i)) fail(`ERROR: task id must be an integer, got '${id}'`);
  const row = con.prepare("SELECT * FROM assignments WHERE id = ?").get(i);
  if (!row) fail(`ERROR: no task with id ${i}`);
  return row;
}

function nextAttempt(con, taskRef, agent) {
  const row = con.prepare(
    "SELECT MAX(attempt) AS a FROM assignments WHERE task_ref = ? AND agent = ?"
  ).get(taskRef, agent);
  return (row.a || 0) + 1;
}

function runCommand(cmd) {
  let rc, out;
  try {
    const res = spawnSync(cmd, { shell: true, timeout: CMD_TIMEOUT * 1000, encoding: "utf8" });
    rc = res.status; // null on timeout or spawn error — normalized below
    out = (res.stdout || "") + (res.stderr || "") || (res.error ? String(res.error) : "");
  } catch (e) {
    rc = null; out = String(e);
  }
  if (rc === null || rc === undefined) {
    // 124 is the conventional timeout exit code; keep the evidence explicit.
    rc = 124;
    out = out && !/timed? ?out/i.test(out) ? out : `(timeout after ${CMD_TIMEOUT}s)`;
  }
  let evidence = `$ ${cmd}\nexit=${rc}\n${(out || "").trim()}`;
  if (evidence.length > EVIDENCE_MAX) evidence = evidence.slice(0, EVIDENCE_MAX) + "\n(truncated)";
  return { rc, evidence };
}

function cmdAssign([taskRef, agent, ...rest]) {
  let criteria = "", command = "";
  const args = [];
  for (let i = 0; i < rest.length; i++) {
    if (rest[i] === "--criteria") criteria = rest[++i] ?? "";
    else if (rest[i] === "--command") command = rest[++i] ?? "";
    else args.push(rest[i]);
  }
  const con = db();
  checkAgent(agent);
  const description = args.join(" ");
  if (!description) fail("ERROR: assign needs a description");
  const attempt = nextAttempt(con, taskRef, agent);
  if (attempt > MAX_ATTEMPTS) {
    fail(`ERROR: '${taskRef}' already has ${MAX_ATTEMPTS} attempts for ${agent}. ` +
      "Do not assign again — escalate to the user with the failure evidence.");
  }
  const t = now();
  const info = con.prepare(
    "INSERT INTO assignments(task_ref, agent, description, status, criteria, command, " +
    "attempt, created_at, updated_at) VALUES (?,?,?,'assigned',?,?,?,?,?)"
  ).run(taskRef, agent, description, criteria, command, attempt, t, t);
  con.prepare(
    "INSERT INTO events(task_id, from_status, to_status, note, created_at) VALUES (?,?,?,?,?)"
  ).run(Number(info.lastInsertRowid), "", "assigned", `attempt ${attempt}`, t);
  console.log(`assigned: #${info.lastInsertRowid} ${agent} | ${taskRef} | attempt ${attempt}`);
}

function cmdStart([id]) {
  const con = db();
  const row = getTask(con, id);
  if (row.status !== "assigned") {
    fail(`ERROR: cannot start #${row.id} from '${row.status}' ` +
      "(only 'assigned' can start; a FAIL must be retried with `retry`)");
  }
  con.prepare("UPDATE assignments SET status='running', updated_at=? WHERE id=?").run(now(), row.id);
  con.prepare("INSERT INTO events(task_id, from_status, to_status, note, created_at) VALUES (?,?,?,?,?)")
    .run(row.id, row.status, "running", "", now());
  console.log(`started: #${row.id}`);
}

function propagatePass(con, testerRow, evidence) {
  // Only records that actually reached 'implemented' may be propagated to PASS.
  // A specialist still 'assigned'/'running' (never finished) must NOT be marked
  // PASS just because a Tester record for the same task_ref passed — that would
  // let zero-work tasks claim a verified PASS. Records already 'FAIL' stay FAIL.
  const linked = con.prepare(
    "SELECT * FROM assignments WHERE task_ref = ? AND agent != 'Tester' " +
    "AND status = 'implemented'"
  ).all(testerRow.task_ref);
  for (const r of linked) {
    // Preserve the specialist's own implementation note; append the Tester link.
    const keptNote = r.note ? `${r.note} | via Tester #${testerRow.id}` : `via Tester #${testerRow.id}`;
    con.prepare(
      "UPDATE assignments SET status='PASS', evidence=?, note=?, updated_at=? WHERE id=?"
    ).run(evidence, keptNote, now(), r.id);
    con.prepare("INSERT INTO events(task_id, from_status, to_status, note, created_at) VALUES (?,?,?,?,?)")
      .run(r.id, r.status, "PASS", `via Tester #${testerRow.id}`, now());
    console.log(`  linked: #${r.id} (${r.agent}) -> PASS`);
  }
  // Surface (without mutating) any linked specialist that was left unfinished,
  // so the orchestrator notices an out-of-order flow instead of silently losing it.
  const pending = con.prepare(
    "SELECT * FROM assignments WHERE task_ref = ? AND agent != 'Tester' " +
    "AND status IN ('assigned','running')"
  ).all(testerRow.task_ref);
  for (const r of pending) {
    console.log(`  note: #${r.id} (${r.agent}) is '${r.status}' — not propagated; finish it with 'implemented' first`);
  }
}

function cmdFinish([id, result, ...rest]) {
  let cmdFlag = "", note = "", verificationRef = "", criteria = "", commandArg = "";
  const positional = [];
  for (let i = 0; i < rest.length; i++) {
    const a = rest[i];
    if (a === "--cmd") cmdFlag = rest[++i] ?? "";
    else if (a === "--note") note = rest[++i] ?? "";
    else if (a === "--verification-ref") verificationRef = rest[++i] ?? "";
    else if (a === "--criteria") criteria = rest[++i] ?? "";
    else if (a === "--command") commandArg = rest[++i] ?? "";
    else positional.push(a);
  }
  const text = positional.join(" ");
  const cmd = cmdFlag || (result === "PASS" ? text : "");
  note = note || (result !== "PASS" ? text : "");

  const con = db();
  const row = getTask(con, id);

  if (result === "PASS") {
    if (row.agent !== "Tester") {
      fail(`ERROR: PASS can only be recorded on a Tester assignment (#${row.id} is ${row.agent}). ` +
        "Specialists end with 'implemented'; PASS comes from the Tester record.");
    }
    if (!["assigned", "running"].includes(row.status)) {
      fail(`ERROR: cannot finish #${row.id} from '${row.status}'`);
    }
    const recorded = (row.command || "").trim();
    if (!recorded) {
      fail(`ERROR: no verification command was recorded for #${row.id} at assign time. ` +
        'Re-assign with --command "<verification command>"; PASS cannot run an ad-hoc command.');
    }
    const supplied = (cmd || "").trim();
    if (supplied && supplied !== recorded) {
      fail(`ERROR: command mismatch. Recorded at assign time: '${recorded}'\n` +
        `Supplied at finish time: '${supplied}'\n` +
        "PASS must run the exact command recorded when the task was assigned " +
        "(call finish without a command to run the recorded one).");
    }
    const { rc, evidence } = runCommand(recorded);
    if (rc !== 0) {
      con.prepare("UPDATE assignments SET status='FAIL', evidence=?, note=?, updated_at=? WHERE id=?")
        .run(evidence, `verification command failed (exit=${rc})`, now(), row.id);
      con.prepare("INSERT INTO events(task_id, from_status, to_status, note, created_at) VALUES (?,?,?,?,?)")
        .run(row.id, row.status, "FAIL", `exit=${rc}`, now());
      console.log(`finished: #${row.id} -> FAIL (command exited ${rc})`);
      console.log(evidence);
      return;
    }
    con.prepare(
      "UPDATE assignments SET status='PASS', command=?, evidence=?, verification_ref=?, " +
      "criteria=CASE WHEN ?='' THEN criteria ELSE ? END, updated_at=? WHERE id=?"
    ).run(recorded, evidence, verificationRef, criteria, criteria, now(), row.id);
    con.prepare("INSERT INTO events(task_id, from_status, to_status, note, created_at) VALUES (?,?,?,?,?)")
      .run(row.id, row.status, "PASS", `exit=0: ${recorded.slice(0, 120)}`, now());
    console.log(`finished: #${row.id} -> PASS (exit=0)`);
    propagatePass(con, row, evidence);
    return;
  }

  if (result === "FAIL") {
    // A FAIL may only come from a live record. Re-FAILing an already-FAIL record
    // is refused: each failure must be a distinct attempt opened with `retry`,
    // otherwise the previous failure reason would be silently overwritten.
    if (!["assigned", "running", "implemented"].includes(row.status)) {
      fail(row.status === "FAIL"
        ? `ERROR: #${row.id} is already FAIL. Open a new attempt with 'retry ${row.id}' — ` +
          "each failure must be a separate record, never overwrite the previous reason."
        : `ERROR: cannot finish #${row.id} from '${row.status}'`);
    }
    if (!note.trim()) {
      fail('ERROR: FAIL requires a concrete reason: finish <id> FAIL --note "<what failed and why>"');
    }
    con.prepare("UPDATE assignments SET status='FAIL', note=?, updated_at=? WHERE id=?")
      .run(note, now(), row.id);
    con.prepare("INSERT INTO events(task_id, from_status, to_status, note, created_at) VALUES (?,?,?,?,?)")
      .run(row.id, row.status, "FAIL", note.slice(0, 200), now());
    console.log(`finished: #${row.id} -> FAIL`);
    return;
  }

  if (result === "implemented") {
    if (row.agent === "Tester") fail("ERROR: Tester assignments use PASS/FAIL, not 'implemented'");
    if (!["assigned", "running"].includes(row.status)) {
      fail(`ERROR: cannot finish #${row.id} from '${row.status}'`);
    }
    con.prepare("UPDATE assignments SET status='implemented', note=?, updated_at=? WHERE id=?")
      .run(note, now(), row.id);
    con.prepare("INSERT INTO events(task_id, from_status, to_status, note, created_at) VALUES (?,?,?,?,?)")
      .run(row.id, row.status, "implemented", note.slice(0, 200), now());
    console.log(`finished: #${row.id} -> implemented (awaiting Tester verification)`);
    return;
  }
  fail(`ERROR: invalid result '${result}' (PASS | FAIL | implemented)`);
}

function cmdRetry([id]) {
  const con = db();
  const row = getTask(con, id);
  if (row.status !== "FAIL") {
    fail(`ERROR: only a FAIL task can be retried (#${row.id} is ${row.status})`);
  }
  const attempt = nextAttempt(con, row.task_ref, row.agent);
  if (attempt > MAX_ATTEMPTS) {
    fail(`ERROR: attempt limit reached (${MAX_ATTEMPTS}) for '${row.task_ref}' / ${row.agent}. ` +
      "Stop and escalate to the user with the collected failure evidence.");
  }
  const t = now();
  const info = con.prepare(
    "INSERT INTO assignments(task_ref, agent, description, status, criteria, command, " +
    "attempt, created_at, updated_at) VALUES (?,?,?,'assigned',?,?,?,?,?)"
  ).run(row.task_ref, row.agent, row.description, row.criteria, row.command, attempt, t, t);
  con.prepare("INSERT INTO events(task_id, from_status, to_status, note, created_at) VALUES (?,?,?,?,?)")
    .run(Number(info.lastInsertRowid), "", "assigned", `attempt ${attempt} (retry of #${row.id})`, t);
  console.log(`retry: #${row.id} -> new attempt ${attempt} (#${info.lastInsertRowid})`);
}

function cmdShow([id], asJson) {
  const con = db();
  const row = getTask(con, id);
  const events = con.prepare(
    "SELECT from_status, to_status, note, created_at FROM events WHERE task_id=? ORDER BY id"
  ).all(row.id);
  if (asJson) { console.log(JSON.stringify({ ...row, events }, null, 2)); return; }
  console.log(`Task #${row.id}  [${row.status}]  attempt ${row.attempt}`);
  console.log(`  agent:      ${row.agent}`);
  console.log(`  task_ref:   ${row.task_ref}`);
  console.log(`  description: ${row.description}`);
  console.log(`  criteria:   ${row.criteria || "-"}`);
  console.log(`  command:    ${row.command || "-"}`);
  console.log(`  evidence:   ${row.evidence || "(none)"}`);
  console.log(`  note:       ${row.note || "-"}`);
  console.log(`  verify_ref: ${row.verification_ref || "-"}`);
  console.log(`  created:    ${row.created_at}   updated: ${row.updated_at}`);
  console.log("  history:");
  for (const e of events) {
    console.log(`    ${e.created_at}  ${e.from_status || "-"} -> ${e.to_status}  ${(e.note || "").slice(0, 60)}`);
  }
}

function cmdList(agent, status, asJson) {
  const con = db();
  let q = "SELECT * FROM assignments WHERE 1=1";
  const args = [];
  if (agent) { checkAgent(agent); q += " AND agent = ?"; args.push(agent); }
  if (status) {
    if (!STATES.has(status)) fail(`ERROR: invalid status '${status}'. Valid: ${[...STATES].sort().join(", ")}`);
    q += " AND status = ?"; args.push(status);
  }
  q += " ORDER BY id";
  const rows = con.prepare(q).all(...args);
  if (asJson) { console.log(JSON.stringify(rows, null, 2)); return; }
  if (!rows.length) { console.log("(no assignments)"); return; }
  console.log(`ID   AGENT          STATUS      ATT  EVID  TASK REF               DESCRIPTION`);
  for (const r of rows) {
    const ev = (r.evidence || "").trim() ? "yes" : "no";
    console.log(
      `${String(r.id).padEnd(4)} ${r.agent.padEnd(14)} ${r.status.padEnd(11)} ${String(r.attempt).padEnd(4)} ` +
      `${ev.padEnd(5)} ${r.task_ref.slice(0, 22).padEnd(22)} ${r.description.slice(0, 50)}`
    );
  }
}

function cmdSummary() {
  const con = db();
  const rows = con.prepare(
    "SELECT agent, status, COUNT(*) AS n, " +
    "SUM(CASE WHEN status='PASS' AND evidence='' THEN 1 ELSE 0 END) AS bad_pass " +
    "FROM assignments GROUP BY agent, status ORDER BY agent"
  ).all();
  if (!rows.length) { console.log("(no assignments)"); return; }
  console.log(`AGENT          STATUS      N   NOTE`);
  for (const r of rows) {
    const warn = r.bad_pass ? `  ! ${r.bad_pass} PASS without evidence` : "";
    console.log(`${r.agent.padEnd(14)} ${r.status.padEnd(11)} ${String(r.n).padEnd(4)}${warn}`);
  }
}

function main() {
  const [cmd, ...args] = process.argv.slice(2);
  switch (cmd) {
    case "init": db(); console.log("tracker ready:", DB); break;
    case "assign": cmdAssign(args); break;
    case "start": cmdStart(args); break;
    case "finish": cmdFinish(args); break;
    case "retry": cmdRetry(args); break;
    case "show": cmdShow(args, args.includes("--json")); break;
    case "list": {
      const agent = args.includes("--agent") ? args[args.indexOf("--agent") + 1] : undefined;
      const status = args.includes("--status") ? args[args.indexOf("--status") + 1] : undefined;
      cmdList(agent, status, args.includes("--json"));
      break;
    }
    case "summary": cmdSummary(); break;
    default:
      fail(`Usage: track.mjs {init|assign|start|finish|retry|show|list|summary} ...\n` +
        "  assign <task_ref> <Agent> <description...> [--criteria c] [--command cmd]\n" +
        "  finish <id> PASS [command] | finish <id> FAIL --note reason | finish <id> implemented [note]\n" +
        "  retry <id> | show <id> [--json] | list [--agent A] [--status S] [--json] | summary");
  }
}
main();
