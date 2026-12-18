#!/usr/bin/env bash
# DeveloperCore installer — macOS/Linux
# Python varsa install.py (tam özellik), yoksa Python'suz bash+node fallback.
# Usage: bash install.sh [--repo-url URL] [--source DIR] [--list-models] [--model Agent=provider/model]
set -euo pipefail

BUNDLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(pwd)"

PYTHON_BIN="${DEVELOPERCORE_PYTHON:-}"
if [ -n "$PYTHON_BIN" ] && ! command -v "$PYTHON_BIN" >/dev/null 2>&1; then
  echo "WARNING: DEVELOPERCORE_PYTHON='$PYTHON_BIN' not found — trying auto-detect" >&2
  PYTHON_BIN=""
fi
if [ -z "$PYTHON_BIN" ]; then
  if command -v python3 >/dev/null 2>&1; then PYTHON_BIN="python3"
  elif command -v python >/dev/null 2>&1; then PYTHON_BIN="python"
  fi
fi

echo "DeveloperCore installation starting — target: $PROJECT_DIR"
echo "Source package: $BUNDLE_DIR"

if [ -n "$PYTHON_BIN" ] && [ -f "$BUNDLE_DIR/install.py" ]; then
  echo "Using Python installer ($PYTHON_BIN)"
  exec "$PYTHON_BIN" "$BUNDLE_DIR/install.py" "$@"
fi

# ---- Python'suz fallback -------------------------------------------------
echo "Python not found — using shell fallback (Node.js required for JSON merge)"

# Warn (never block) when installing outside a recognizable project root.
case "$PROJECT_DIR" in
  "$HOME"|/tmp/*|/private/tmp/*|/private/var/folders/*/T/*)
    echo "  WARNING: target $PROJECT_DIR is a home/temp directory; DeveloperCore expects a project root. Continue only if intentional." ;;
esac
marker=0
for m in AGENTS.md docs apps package.json go.mod Cargo.toml requirements.txt pyproject.toml pom.xml build.gradle Gemfile; do
  [ -e "$PROJECT_DIR/$m" ] && { marker=1; break; }
done
[ "$marker" -eq 0 ] && echo "  WARNING: no project markers in $PROJECT_DIR; continue only if this is a brand-new empty project."

if ! command -v node >/dev/null 2>&1; then
  echo "ERROR: neither Python nor node is installed. Install Python 3 or Node.js." >&2
  exit 1
fi

REPO_URL=""
SOURCE_DIR=""
LIST_MODELS=0
SKIP_TE=0
MODEL_ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --repo-url) REPO_URL="${2:-}"; shift 2 ;;
    --source) SOURCE_DIR="${2:-}"; shift 2 ;;
    --list-models) LIST_MODELS=1; shift ;;
    --no-tokeneconomizer) SKIP_TE=1; shift ;;
    --model) MODEL_ARGS+=("$2"); shift 2 ;;
    *) echo "ERROR: unknown argument: $1" >&2; exit 1 ;;
  esac
done

GLOBAL_CFG="$HOME/.config/opencode/opencode.json"

if [ "$LIST_MODELS" -eq 1 ]; then
  if command -v opencode >/dev/null 2>&1; then opencode models
  elif [ -f "$GLOBAL_CFG" ]; then
    node -e 'const c=require(process.argv[1]);for(const[p,v]of Object.entries(c.providers||{}))for(const m of Object.keys(v.models||{}))console.log(p+"/"+m)' "$GLOBAL_CFG"
  fi
  exit 0
fi

TMP_CLONE=""
BUNDLE="$BUNDLE_DIR"
DEFAULT_REPO="https://github.com/ysf-bkr/DeveloperCore.git"
bundle_ok() {
  for d in agents skills instructions templates; do
    [ -d "$1/$d" ] || return 1
  done
  [ -f "$1/agents/developercore.md" ]
}
if [ -n "$REPO_URL" ]; then
  TMP_CLONE="$(mktemp -d /tmp/developercore-src-XXXXXX)"
  echo "  cloning: $REPO_URL"
  git clone --depth 1 "$REPO_URL" "$TMP_CLONE"
  BUNDLE="$TMP_CLONE"
elif [ -n "$SOURCE_DIR" ]; then
  BUNDLE="$(cd "$SOURCE_DIR" && pwd)"
elif ! bundle_ok "$BUNDLE"; then
  # script run from outside the bundle (e.g. curl to /tmp) — clone from GitHub
  echo "  bundle not found next to the script; cloning: $DEFAULT_REPO"
  REPO_URL="$DEFAULT_REPO"
  TMP_CLONE="$(mktemp -d /tmp/developercore-src-XXXXXX)"
  git clone --depth 1 "$DEFAULT_REPO" "$TMP_CLONE"
  BUNDLE="$TMP_CLONE"
fi

cleanup() { [ -n "$TMP_CLONE" ] && rm -rf "$TMP_CLONE"; return 0; }
trap cleanup EXIT

for d in agents skills instructions templates; do
  [ -d "$BUNDLE/$d" ] || { echo "ERROR: not a DeveloperCore bundle: $BUNDLE (missing $d)" >&2; exit 1; }
done
[ -f "$BUNDLE/agents/developercore.md" ] || { echo "ERROR: no agents/developercore.md" >&2; exit 1; }

OC="$PROJECT_DIR/.opencode"
mkdir -p "$OC/skills" "$OC/instructions" "$OC/templates" "$OC/commands" "$OC/scripts"
TS="$(date +%Y%m%d-%H%M%S)"
# Same safety net as install.py's replace_dir: never destroy existing content
# without a timestamped backup. Backups live under .opencode/.backups/ so they
# are never picked up by agent/skill discovery.
backup_dir() {
  [ -d "$1" ] || return 0
  if [ -z "$(ls -A "$1")" ]; then rmdir "$1" 2>/dev/null || true; return 0; fi
  mkdir -p "$OC/.backups/$TS"
  mv "$1" "$OC/.backups/$TS/$(basename "$1")" && echo "  backed up: $(basename "$1") -> .backups/$TS/$(basename "$1")"
}

backup_dir "$OC/agents"
mkdir -p "$OC/agents"
cp "$BUNDLE"/agents/*.md "$OC/agents/"
for s in "$BUNDLE"/skills/*/; do
  [ -d "$s" ] || continue
  name="$(basename "$s")"
  backup_dir "$OC/skills/$name"
  cp -R "$s" "$OC/skills/$name"
done
cp "$BUNDLE/instructions/skill-auto.md" "$OC/instructions/skill-auto.md"
backup_dir "$OC/templates"
backup_dir "$OC/commands"
backup_dir "$OC/scripts"
cp -R "$BUNDLE/templates" "$OC/templates"
[ -d "$BUNDLE/commands" ] && cp -R "$BUNDLE/commands" "$OC/commands"
[ -d "$BUNDLE/scripts" ] && cp -R "$BUNDLE/scripts" "$OC/scripts"
for legacy in dedecore.md dededeveloper.md dedetester.md; do
  [ -f "$OC/agents/$legacy" ] && rm -f "$OC/agents/$legacy" && echo "  removed legacy: $legacy"
done

# apply explicit --model Agent=provider/model choices (simple sed, no Python)
for item in ${MODEL_ARGS[@]+"${MODEL_ARGS[@]}"}; do
  agent="${item%%=*}"; spec="${item#*=}"
  case "$agent" in
    DeveloperCore) f=developercore.md ;; Backend) f=backend.md ;; Frontend) f=frontend.md ;;
    Database) f=database.md ;; Mobile) f=mobile.md ;; Security) f=security.md ;; Tester) f=tester.md ;;
    *) echo "WARNING: unknown agent $agent" >&2; continue ;;
  esac
  [ -f "$OC/agents/$f" ] && sed -i.bak "s|^model:.*|model: $spec|" "$OC/agents/$f" && rm -f "$OC/agents/$f.bak"
  echo "  model set: $agent -> $spec"
done

# JSON merge with Node (OpenCode requires Node, so it is always available)
CFG="$PROJECT_DIR/opencode.json"
INSTR=".opencode/instructions/skill-auto.md"
node - "$CFG" "$GLOBAL_CFG" "$INSTR" <<'NODE'
const fs = require('fs');
const [cfgPath, globalPath, instr] = process.argv.slice(2);
let target = {};
try { target = JSON.parse(fs.readFileSync(cfgPath, 'utf8')); }
catch (e) { target = { $schema: 'https://opencode.ai/config.json' }; }
let source = {};
try { source = JSON.parse(fs.readFileSync(globalPath, 'utf8')); }
catch (e) {}
if (source.providers) target.providers = Object.assign({}, source.providers, target.providers || {});
// drop stale skill-auto entries (old absolute paths), keep others
const kept = (target.instructions || []).filter(i => !String(i).replace(/\\/g, '/').endsWith('instructions/skill-auto.md'));
target.instructions = Array.from(new Set([...kept, instr]));
const cmd = {
  description: 'Install/refresh DeveloperCore in this project (accepts a GitHub repository URL)',
  template: 'Install or refresh DeveloperCore in the current project. If the user gave a GitHub repository URL, pass it to the installer with `--repo-url <URL>`; otherwise use the local bundle. If no local bundle is available, fetch the installer: `curl -sL https://raw.githubusercontent.com/ysf-bkr/DeveloperCore/main/install.sh -o /tmp/dc-install.sh` then run `bash /tmp/dc-install.sh`. Then show the available models with `opencode models` and ask the user (with the `question` tool, all at once) which model each agent group should use: the verification chain (DeveloperCore + Tester — recommend the strongest available model) and the specialists (Backend/Frontend/Database/Mobile/Security — a balanced model is fine). Keep the defaults if the user accepts them. If models are chosen, rerun the installer with `--model <Agent>=<provider/model>` flags. Finish with `opencode service restart`, then give a short summary.',
  agent: 'DeveloperCore'
};
target.commands = Object.assign({}, target.commands || {}, { install: cmd, developercore: cmd });
fs.writeFileSync(cfgPath, JSON.stringify(target, null, 2) + '\n');
NODE

echo "DeveloperCore installation complete (shell fallback): $PROJECT_DIR"
echo "  agents: $(ls "$OC/agents" | tr '\n' ' ')"
echo "  skills: $(ls "$OC/skills" | tr '\n' ' ')"
echo "  commands: /install, /developercore"
echo "  task files: created by DeveloperCore in-project"

# TokenEconomizer plugin (machine-wide, unless --no-tokeneconomizer)
if [ "$SKIP_TE" -eq 0 ] && command -v git >/dev/null 2>&1; then
  TE_CLONE="$HOME/TokenEconomizer"
  if [ ! -d "$TE_CLONE" ]; then
    echo "  cloning TokenEconomizer: https://github.com/microsoft/TokenEconomizer.git"
    git clone https://github.com/microsoft/TokenEconomizer.git "$TE_CLONE" >/dev/null 2>&1 \
      || echo "  WARNING: TokenEconomizer clone failed; skipping"
  else
    git -C "$TE_CLONE" pull --ff-only >/dev/null 2>&1 || true
  fi
  if [ -f "$TE_CLONE/plugin/opencode/tokeneconomizer.ts" ]; then
    mkdir -p "$HOME/.config/opencode/plugins"
    ln -sf "$TE_CLONE/plugin/opencode/tokeneconomizer.ts" "$HOME/.config/opencode/plugins/tokeneconomizer.ts"
    echo "  tokeneconomizer: linked"
  fi
fi
