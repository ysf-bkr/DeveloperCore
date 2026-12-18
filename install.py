#!/usr/bin/env python3
"""DeveloperCore installer: installs agents, skills, instructions, templates and task tracking into the current project.

Usage:
  python3 install.py                                   # install from this bundle
  python3 install.py --repo-url https://github.com/...  # clone a git URL and install from it
  python3 install.py --source /path/to/bundle           # install from a local bundle
  python3 install.py --model Backend=provider/model     # set an agent model (repeatable)
  python3 install.py --list-models                      # list available model ids
"""
import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = Path.cwd()
GLOBAL_CFG = Path.home() / ".config/opencode/opencode.json"

REQUIRED = ("agents", "skills", "instructions", "templates")

# TokenEconomizer (Microsoft, MIT) — experience-driven cost control for coding agents.
# OpenCode support is experimental; the plugin file is linked into the global plugins dir.
TE_REPO = "https://github.com/microsoft/TokenEconomizer.git"
TE_CLONE = Path.home() / "TokenEconomizer"
TE_PLUGIN_SRC = Path("plugin/opencode/tokeneconomizer.ts")
TE_PLUGIN_DST = Path.home() / ".config/opencode/plugins/tokeneconomizer.ts"

AGENT_FILES = {
    "DeveloperCore": "developercore.md",
    "Backend": "backend.md",
    "Frontend": "frontend.md",
    "Database": "database.md",
    "Mobile": "mobile.md",
    "Security": "security.md",
    "Tester": "tester.md",
}

# Canonical /install command text. The bash and PowerShell fallbacks embed the
# same wording (only the platform-specific fetch command differs) — keep the
# three in sync; scripts/check-consistency.mts + verify.sh guard the shared parts.
INSTALL_COMMAND = {
    "description": "Install/refresh DeveloperCore in this project (accepts a GitHub repository URL)",
    "template": (
        "Install or refresh DeveloperCore in the current project. "
        "If the user gave a GitHub repository URL, pass it to the installer with `--repo-url <URL>`; "
        "otherwise use the local bundle. "
        "If no local bundle is available, fetch the installer: "
        "`curl -sL https://raw.githubusercontent.com/ysf-bkr/DeveloperCore/main/install.py -o /tmp/dc-install.py` "
        "then run `python3 /tmp/dc-install.py` (no Python: fetch install.sh the same way and run it with bash). "
        "Then show the available models with `opencode models` and ask the user "
        "(with the `question` tool, all at once) which model each agent group should use: "
        "the verification chain (DeveloperCore + Tester — recommend the strongest available model) "
        "and the specialists (Backend/Frontend/Database/Mobile/Security — a balanced model is fine). "
        "Keep the defaults if the user accepts them. If models are chosen, rerun the installer with "
        "`--model <Agent>=<provider/model>` flags. "
        "Finish with `opencode service restart`, then give a short summary."
    ),
    "agent": "DeveloperCore",
}

DEVELOPERCORE_COMMAND = dict(INSTALL_COMMAND)  # /developercore alias


def validate_bundle(path: Path) -> None:
    missing = [d for d in REQUIRED if not (path / d).is_dir()]
    if missing:
        raise SystemExit(f"ERROR: not a DeveloperCore bundle ({path}); missing: {', '.join(missing)}")
    if not (path / "agents" / "developercore.md").exists():
        raise SystemExit(f"ERROR: bundle has no agents/developercore.md: {path}")


def clone_repo(url: str) -> Path:
    if not re.match(r"^(https?://|git@|git://|file://)", url):
        raise SystemExit(f"ERROR: invalid repository URL: {url}")
    tmp = Path(tempfile.mkdtemp(prefix="developercore-src-"))
    print("  cloning:", url)
    try:
        subprocess.run(["git", "clone", "--depth", "1", url, str(tmp)], check=True)
    except FileNotFoundError:
        shutil.rmtree(tmp, ignore_errors=True)
        raise SystemExit("ERROR: git is not installed; cannot clone a repository")
    except subprocess.CalledProcessError:
        shutil.rmtree(tmp, ignore_errors=True)
        raise SystemExit(f"ERROR: failed to clone repository: {url}")
    validate_bundle(tmp)
    return tmp


INSTR_REL = ".opencode/instructions/skill-auto.md"


def merge_into(target: dict, source: dict) -> None:
    for key, value in source.items():
        if key == "instructions":
            # drop stale skill-auto entries (old absolute paths), keep others
            cur = [i for i in target.get("instructions", [])
                   if not str(i).replace("\\", "/").endswith("instructions/skill-auto.md")]
            for item in value:
                if item not in cur:
                    cur.append(item)
            target["instructions"] = cur
        elif key == "providers":
            # Global providers form the base; the project's own provider entries
            # win wholesale (same semantics as the install.sh / install.ps1
            # fallbacks). Never silently rewrite a project's provider config.
            providers = dict(value)
            for pid, pconf in (target.get("providers") or {}).items():
                providers[pid] = pconf
            target["providers"] = providers
        elif key == "commands":
            commands = dict(target.get("commands", {}))
            commands.update(value)
            target["commands"] = commands
        else:
            target[key] = value


def available_models() -> list[str]:
    """Return the model ids OpenCode actually offers.

    Primary source: `opencode models` (includes built-in and free providers).
    Fallback: the `providers` block of the global opencode.json when the CLI
    is unavailable. This keeps model selection in sync with what the user
    can really select in OpenCode.
    """
    try:
        res = subprocess.run(
            ["opencode", "models"],
            capture_output=True, text=True, timeout=20,
        )
        if res.returncode == 0:
            ids = [line.strip() for line in res.stdout.splitlines() if line.strip()]
            if ids:
                return sorted(set(ids))
    except (FileNotFoundError, subprocess.TimeoutExpired):
        pass

    # fallback to config
    if not GLOBAL_CFG.exists():
        return []
    cfg = json.load(open(GLOBAL_CFG))
    out = []
    for pid, pconf in cfg.get("providers", {}).items():
        for mid in pconf.get("models", {}):
            out.append(f"{pid}/{mid}")
    return sorted(out)


def validate_model(spec: str) -> str:
    models = set(available_models())
    if spec not in models:
        raise SystemExit(
            f"ERROR: model '{spec}' is not available in OpenCode.\n"
            f"Run --list-models to see the available models.\n"
            f"Available models:\n  " + "\n  ".join(models)
        )
    return spec


def parse_models(items: list[str]) -> dict[str, str]:
    chosen = {}
    for item in items:
        if "=" not in item:
            raise SystemExit(f"ERROR: --model expects Agent=provider/model, got '{item}'")
        agent, spec = item.split("=", 1)
        agent, spec = agent.strip(), spec.strip()
        if agent not in AGENT_FILES:
            raise SystemExit(
                f"ERROR: unknown agent '{agent}'. Valid agents: {', '.join(AGENT_FILES)}"
            )
        chosen[agent] = validate_model(spec)
    return chosen


def apply_models(agents_dir: Path, chosen: dict[str, str]) -> None:
    for agent, spec in chosen.items():
        path = agents_dir / AGENT_FILES[agent]
        if not path.exists():
            print(f"  WARNING: {path.name} not found, skipped")
            continue
        text = path.read_text(encoding="utf-8")
        new_text, n = re.subn(r"(?m)^model:\s*\S+", f"model: {spec}", text, count=1)
        if n == 0:
            new_text = re.sub(r"(?m)^(name:.*)$", rf"\1\nmodel: {spec}", text, count=1)
        path.write_text(new_text, encoding="utf-8")
        print(f"  model set: {agent} -> {spec}")


def read_current_models(bundle: Path) -> dict[str, str]:
    """Read the model each agent declares in the bundle."""
    out = {}
    for agent, filename in AGENT_FILES.items():
        path = bundle / "agents" / filename
        if not path.exists():
            continue
        m = re.search(r"(?m)^model:\s*(\S+)", path.read_text(encoding="utf-8"))
        if m:
            out[agent] = m.group(1)
    return out


def resolve_models(bundle: Path, explicitly_chosen: dict[str, str]) -> dict[str, str]:
    """Resolve the effective models for this user's OpenCode installation.

    Explicit --model choices win. For every other agent, keep the declared
    default only if this user's OpenCode actually offers it; otherwise fall
    back to a model that is available here (prefer built-in/free `opencode/*`
    models, then the first available one). This makes installs portable: every
    user gets working models from their own OpenCode list, not a hardcoded one.
    """
    available = available_models()
    if not available:
        print("  WARNING: could not read OpenCode model list; keeping declared defaults")
        return dict(explicitly_chosen)

    resolved = dict(explicitly_chosen)
    current = read_current_models(bundle)

    def chat_like(mid: str) -> bool:
        """Heuristic: skip obvious non-chat models (embedding, rerank, ASR, ...) so
        the fallback never silently assigns a transcription/embedding model to an agent."""
        non_chat = ("embed", "rerank", "asr", "tts", "speech", "ocr", "guard",
                    "decision", "translate", "detector", "video", "whisper", "safety")
        return not any(k in mid.lower() for k in non_chat)

    free = [m for m in available if m.startswith("opencode/")]
    free_chat = [m for m in free if chat_like(m)]
    any_chat = [m for m in available if chat_like(m)]
    # prefer a chat-capable free model, then any chat-capable model, then anything
    fallback = (free_chat or free or any_chat or available)[0]

    for agent, default in current.items():
        if agent in resolved:
            continue  # explicit choice — already validated
        if default in available:
            resolved[agent] = default
        else:
            resolved[agent] = fallback
            print(f"  WARNING: default model '{default}' for {agent} unavailable here; "
                  f"using '{fallback}' (run /install to pick another)")

    # If OpenCode offered no models at all, do nothing.
    return resolved


def install_tokeneconomizer() -> bool:
    """Clone/update TokenEconomizer and link its OpenCode plugin (machine-wide).

    The clone stays in place (the plugin runs from it); updates are pulled
    non-interactively. Symlinks are preferred, with a copy fallback where
    symlinks are unavailable (e.g. some Windows setups).
    """
    if not TE_CLONE.exists():
        print("  cloning TokenEconomizer:", TE_REPO)
        try:
            subprocess.run(["git", "clone", TE_REPO, str(TE_CLONE)], check=True)
        except (FileNotFoundError, subprocess.CalledProcessError) as e:
            print(f"  WARNING: TokenEconomizer clone failed ({e}); skipping")
            return False
    else:
        # update an existing clone; failure is non-fatal
        subprocess.run(["git", "-C", str(TE_CLONE), "pull", "--ff-only"],
                       capture_output=True)

    src = TE_CLONE / TE_PLUGIN_SRC
    if not src.exists():
        print(f"  WARNING: TokenEconomizer plugin file missing: {src}")
        return False

    TE_PLUGIN_DST.parent.mkdir(parents=True, exist_ok=True)
    if TE_PLUGIN_DST.is_symlink() or TE_PLUGIN_DST.exists():
        TE_PLUGIN_DST.unlink()
    try:
        TE_PLUGIN_DST.symlink_to(src)
    except OSError:
        shutil.copy2(src, TE_PLUGIN_DST)

    linked = TE_PLUGIN_DST.exists()
    print("  tokeneconomizer:", "linked" if linked else "FAILED")
    return linked


def replace_dir(src: Path, dst: Path, backup_root: Path) -> None:
    """Replace dst with src, backing up any existing user content first.

    Backups go under <backup_root>/<timestamp>/<name> — i.e. .opencode/.backups/
    — so they are never picked up by agent/skill/command discovery (same
    behaviour as the install.sh and install.ps1 fallbacks).
    """
    if dst.exists():
        ts = datetime.now().strftime("%Y%m%d-%H%M%S")
        backup = backup_root / ts / dst.name
        backup.parent.mkdir(parents=True, exist_ok=True)
        shutil.copytree(dst, backup)
        print(f"  backed up: {dst.name} -> .backups/{ts}/{dst.name}")
        shutil.rmtree(dst)
    shutil.copytree(src, dst)


PROJECT_MARKERS = (
    "AGENTS.md", "docs", "apps", "package.json", "go.mod", "Cargo.toml",
    "requirements.txt", "pyproject.toml", "pom.xml", "build.gradle", "Gemfile",
)


def warn_if_not_project(project: Path) -> None:
    """Warn (never block) when installing into a home/temp/unrecognizable dir."""
    cwd = project.resolve()
    home = Path.home().resolve()
    reason = None
    if cwd == home:
        reason = "the home directory"
    elif not any((project / m).exists() for m in PROJECT_MARKERS):
        reason = "a directory with no project markers"
    if reason:
        print(f"  WARNING: target {project} is {reason}; DeveloperCore expects a project root. "
              "Continue only if this is intentional (a brand-new empty project is fine).")


def main() -> int:
    parser = argparse.ArgumentParser(description="DeveloperCore installer")
    parser.add_argument("--repo-url", help="GitHub (or git) repository URL to clone and install from")
    parser.add_argument("--source", help="local bundle directory to install from")
    parser.add_argument("--model", action="append", default=[], metavar="Agent=provider/model",
                        help="Set the model for an agent (repeatable)")
    parser.add_argument("--list-models", action="store_true",
                        help="Print available provider/model ids and exit")
    parser.add_argument("--no-tokeneconomizer", action="store_true",
                        help="Skip the TokenEconomizer plugin installation")
    args = parser.parse_args()

    if args.list_models:
        for m in available_models():
            print(m)
        return 0

    if args.repo_url and args.source:
        raise SystemExit("ERROR: use either --repo-url or --source, not both")

    cloned = None
    if args.repo_url:
        cloned = clone_repo(args.repo_url)
        bundle = cloned
        print("  source: cloned repository")
    elif args.source:
        bundle = Path(args.source).expanduser().resolve()
        validate_bundle(bundle)
        print("  source:", bundle)
    else:
        bundle = HERE
        try:
            validate_bundle(bundle)
            print("  source:", bundle)
        except SystemExit:
            # script run from outside the bundle (e.g. curl to /tmp) — clone from GitHub
            default_repo = "https://github.com/ysf-bkr/DeveloperCore.git"
            print("  bundle not found next to the script; cloning:", default_repo)
            cloned = clone_repo(default_repo)
            bundle = cloned

    try:
        chosen_models = parse_models(args.model)
        # Dynamically resolve models against THIS user's OpenCode list.
        chosen_models = resolve_models(bundle, chosen_models)

        warn_if_not_project(PROJECT)

        oc = PROJECT / ".opencode"
        (oc / "skills").mkdir(parents=True, exist_ok=True)
        (oc / "instructions").mkdir(parents=True, exist_ok=True)

        backup_root = oc / ".backups"
        # Replace the whole agents dir through replace_dir so existing agent
        # files (including hand-edited model lines) are backed up first.
        replace_dir(bundle / "agents", oc / "agents", backup_root)
        for src in sorted((bundle / "skills").iterdir()):
            if src.is_dir():
                replace_dir(src, oc / "skills" / src.name, backup_root)

        instr_src = bundle / "instructions" / "skill-auto.md"
        instr_dst = oc / "instructions" / "skill-auto.md"
        shutil.copy2(instr_src, instr_dst)

        tpl_src = bundle / "templates"
        if tpl_src.is_dir():
            replace_dir(tpl_src, oc / "templates", backup_root)

        # slash commands for the task tracker (/tasks, /task-add, /task-filter)
        cmds_src = bundle / "commands"
        if cmds_src.is_dir():
            replace_dir(cmds_src, oc / "commands", backup_root)

        # task tracking tools (SQLite) — installed alongside agents
        scripts_src = bundle / "scripts"
        if scripts_src.is_dir():
            replace_dir(scripts_src, oc / "scripts", backup_root)

        # tasks/ is created by DeveloperCore in-project, never copied by the installer
        for legacy in ("dedecore.md", "dededeveloper.md", "dedetester.md"):
            stale = oc / "agents" / legacy
            if stale.exists():
                stale.unlink()
                print("  removed (legacy agent):", stale.name)

        if chosen_models:
            apply_models(oc / "agents", chosen_models)

        cfg_path = PROJECT / "opencode.json"
        target = json.load(open(cfg_path)) if cfg_path.exists() else {"$schema": "https://opencode.ai/config.json"}
        source = json.load(open(GLOBAL_CFG)) if GLOBAL_CFG.exists() else {}
        src_cfg = {k: source[k] for k in ("providers",) if k in source}
        src_cfg["instructions"] = [INSTR_REL]
        src_cfg["commands"] = {"install": INSTALL_COMMAND, "developercore": DEVELOPERCORE_COMMAND}
        merge_into(target, src_cfg)
        with open(cfg_path, "w") as f:
            json.dump(target, f, indent=2, ensure_ascii=False)
            f.write("\n")

        print("DeveloperCore installation complete:", PROJECT)
        print("  agents:", [p.name for p in sorted((oc / 'agents').glob('*.md'))])
        print("  skills:", [p.name for p in sorted((oc / 'skills').iterdir()) if p.is_dir()])
        print("  instructions:", instr_dst)
        print("  templates:", [p.name for p in sorted((oc / 'templates').glob('*.md'))] if (oc / 'templates').is_dir() else "none")
        print("  scripts:", sorted(p.name for p in (oc / 'scripts').rglob('*') if p.is_file()) if (oc / 'scripts').is_dir() else "none")
        print("  task commands:", [p.stem for p in sorted((oc / 'commands').glob('*.md'))] if (oc / 'commands').is_dir() else "none")
        print("  opencode commands:", "/install, /developercore")
        if not args.no_tokeneconomizer:
            install_tokeneconomizer()
        if chosen_models:
            print("  models:", chosen_models)
        print("  task files: not copied; DeveloperCore creates them in-project when needed")
        return 0
    finally:
        if cloned is not None:
            shutil.rmtree(cloned, ignore_errors=True)
            print("  removed temporary clone:", cloned)


if __name__ == "__main__":
    sys.exit(main())