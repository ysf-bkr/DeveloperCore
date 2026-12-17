#!/usr/bin/env bash
# DeveloperCore local verification suite — run from the repo root:
#   bash scripts/verify.sh
# Mirrors the checks that would run in CI (syntax, installs, tracker gates,
# security scan gates, cross-file consistency). No network, no GitHub Actions
# needed.
set -u
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
ROOT="$PWD"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
ok()   { echo "  ok: $1"; PASS=$((PASS+1)); }
bad()  { echo "  FAIL: $1"; FAIL=$((FAIL+1)); }

echo "== 1. Syntax =="
python3 -m py_compile install.py 2>/dev/null && ok "install.py" || bad "install.py"
bash -n install.sh && ok "install.sh" || bad "install.sh"
node --check scripts/track.mjs && ok "track.mjs" || bad "track.mjs"
node --check scripts/security-check.mjs && ok "security-check.mjs" || bad "security-check.mjs"
node --check scripts/check-consistency.mjs && ok "check-consistency.mjs" || bad "check-consistency.mjs"

echo "== 2. Install (python path) =="
mkdir -p "$TMP/p1" && cd "$TMP/p1"
python3 "$ROOT/install.py" --no-tokeneconomizer --source "$ROOT" >/dev/null 2>&1 \
  && ok "install.py" || bad "install.py"
for f in .opencode/agents/developercore.md .opencode/scripts/track.mjs \
         .opencode/scripts/security-check.mjs .opencode/commands/tasks.md \
         .opencode/commands/security-scan.md .opencode/templates/tasks/TODO.md; do
  [ -f "$f" ] && ok "file: $f" || bad "missing: $f"
done
# every skill dir must have SKILL.md with name+description frontmatter
skill_count=0
for d in .opencode/skills/*/; do
  s="$d/SKILL.md"
  if [ -f "$s" ] && grep -q "^name:" "$s" && grep -q "^description:" "$s"; then
    skill_count=$((skill_count+1))
  else
    bad "invalid skill: $d"
  fi
done
[ "$skill_count" -ge 15 ] && ok "skills: $skill_count valid" || bad "skills: only $skill_count valid (expected >= 15)"
# opencode.json: instructions must be a RELATIVE path that resolves inside the project
node -e '
const d = JSON.parse(require("fs").readFileSync("opencode.json","utf8"));
const instr = (d.instructions||[]).find(i => String(i).includes("skill-auto.md"));
if (!instr) { console.error("no skill-auto instruction"); process.exit(1); }
if (String(instr).startsWith("/")) { console.error("absolute path: "+instr); process.exit(1); }
if (!require("fs").existsSync(instr)) { console.error("missing file: "+instr); process.exit(1); }
' && ok "instructions: relative + resolves" || bad "instructions path"
cd "$ROOT"

echo "== 3. Install (no-python fallback) =="
FAKEBIN="$TMP/fakebin"; mkdir -p "$FAKEBIN"
for c in node git cp rm mv mkdir ls basename dirname sed tr date mktemp cat pwd echo bash; do
  ln -sf "$(command -v $c)" "$FAKEBIN/$c" 2>/dev/null
done
mkdir -p "$TMP/p2" && cd "$TMP/p2"
if ! PATH="$FAKEBIN" bash "$ROOT/install.sh" --no-tokeneconomizer --source "$ROOT" >"$TMP/p2.log" 2>&1; then
  bad "install.sh (no python)"
  echo "---- install.sh log ----"; cat "$TMP/p2.log"; echo "------------------------"
else
  ok "install.sh (no python)"
fi
cd "$ROOT"

echo "== 4. Tracker gates =="
cd "$TMP/p1"
TRACK() { node .opencode/scripts/track.mjs "$@"; }
TRACK init >/dev/null
TRACK assign "V-1" Backend "impl" --command "npm test" >/dev/null
TRACK assign "V-1" Tester "verify" --command "npm test" >/dev/null
TRACK list | grep -q "1    Backend        assigned    1" && ok "attempt per (task,agent)" || bad "attempt numbering"
TRACK finish 1 PASS 2>/dev/null; [ $? -ne 0 ] && ok "specialist PASS rejected" || bad "specialist PASS accepted"
TRACK finish 2 PASS "true" 2>/dev/null; [ $? -ne 0 ] && ok "ad-hoc command rejected" || bad "ad-hoc command accepted"
TRACK finish 2 FAIL 2>/dev/null; [ $? -ne 0 ] && ok "reasonless FAIL rejected" || bad "reasonless FAIL accepted"
TRACK finish 2 PASS 2>/dev/null | grep -q "FAIL (command exited" && ok "recorded command runs -> auto FAIL" || bad "auto FAIL"
TRACK finish 2 FAIL --note "re-fail without retry" 2>/dev/null; [ $? -ne 0 ] && ok "FAIL-on-FAIL rejected (retry required)" || bad "FAIL-on-FAIL accepted"
TRACK finish 1 implemented "done" >/dev/null
TRACK retry 2 >/dev/null
TRACK show 3 | grep -q "command:    npm test" && ok "command survives retry" || bad "command lost on retry"
TRACK assign "V-2" Backend "impl2" >/dev/null
TRACK assign "V-2" Tester "v2" --command "echo verify-green" >/dev/null
TRACK finish 4 implemented "done" >/dev/null
TRACK finish 5 PASS 2>/dev/null | grep -q "exit=0" && ok "PASS with exit 0" || bad "PASS gate"
TRACK list | grep -q "Backend        PASS" && ok "propagation to specialist" || bad "propagation"
TRACK show 4 | grep -q "done | via Tester #5" && ok "specialist note preserved on propagation" || bad "note lost on propagation"

# propagation must NOT reach a specialist that never reached 'implemented'
TRACK assign "V-3" Backend "never-implemented" >/dev/null
TRACK assign "V-3" Tester "v3" --command "echo green" >/dev/null
out="$(TRACK finish 7 PASS 2>/dev/null)"
echo "$out" | grep -q "not propagated" && ok "out-of-order flow surfaced to orchestrator" || bad "out-of-order flow silent"
TRACK show 6 | grep -q "\[assigned\]" && ok "unimplemented specialist NOT propagated" || bad "unimplemented specialist got PASS"

# attempt limit: 3 per (task_ref, agent), then refusal with escalation message
TRACK assign "V-4" Backend "limit" >/dev/null
TRACK assign "V-4" Backend "limit" >/dev/null
TRACK assign "V-4" Backend "limit" >/dev/null
TRACK assign "V-4" Backend "limit" 2>/dev/null; [ $? -ne 0 ] && ok "4th assign refused (attempt limit)" || bad "attempt limit bypassed"
TRACK retry 8 2>/dev/null; [ $? -ne 0 ] && ok "retry of non-FAIL refused" || bad "retry of non-FAIL accepted"

echo "== 5. Security scan gates =="
mkdir -p src
echo 'export const ok = () => 42;' > src/clean.js
printf 'ev''al(x);\n' > src/bad.js
node .opencode/scripts/security-check.mjs src/clean.js >/dev/null 2>&1 \
  && ok "clean file -> exit 0" || bad "clean file scan"
node .opencode/scripts/security-check.mjs src/bad.js >/dev/null 2>&1 \
  && bad "bad file should exit 1" || ok "bad file -> exit 1"
TRACK assign "SEC-1" Tester "sec gate" --command "node .opencode/scripts/security-check.mjs src/bad.js" >/dev/null
TRACK finish 11 PASS 2>/dev/null | grep -q "FAIL (command exited 1)" && ok "scan gate -> auto FAIL" || bad "scan gate"
cd "$ROOT"

echo "== 6. Cross-file consistency =="
if node scripts/check-consistency.mjs; then ok "cross-file consistency gate"; else bad "cross-file consistency gate"; fi

echo ""
echo "RESULT: $PASS ok, $FAIL fail"
[ "$FAIL" -eq 0 ] || exit 1
