#!/bin/bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: ./setup.sh [options]

Without options: install rules and skills for every detected agent (symlinks).

Options:
  --copy                 Copy files instead of symlinking
  --rules-only           Only update rules
  --skills-only          Only update skills
  --agents [all|LIST]    Also install agents: all, comma-separated names or numbers,
                         or no value to pick from a list
  --agents-only          Only update agents
  --full                 Clear ~/.agents/skills/ and rebuild it (asks first)
  -h, --help             Show this help and exit
USAGE
}

# Check every argument before anything runs, so that help or a typo changes nothing.
agents_value=false
for arg in "$@"; do
  case "$arg" in
    -h|--help) usage; exit 0 ;;
  esac
done
for arg in "$@"; do
  case "$arg" in
    --agents) agents_value=true; continue ;;
    --full|--copy|--rules-only|--skills-only|--agents-only) ;;
    *)
      # The one free value: what follows --agents.
      if ! $agents_value || [[ -z "$arg" || "$arg" == -* ]]; then
        { echo "setup.sh: unknown argument: '$arg'"; echo; usage; } >&2
        exit 2
      fi
      ;;
  esac
  agents_value=false
done

DOTFILES_DIR="$(cd "$(dirname "$0")" && pwd)"
RULES_DIR="$DOTFILES_DIR/rules"

# ── WSL detection ─────────────────────────────────────────────────────────────
# When running under WSL, the native Windows IDE (Kiro, VS Code) reads config
# from the Windows home, not the WSL Linux home.  Resolve the Windows user
# profile so target paths land where the IDE can find them.
TARGET_HOME="$HOME"
COPY_MODE=false
WSL_COPY=false  # installing from WSL into the Windows home
if [[ -n "${WSL_DISTRO_NAME:-}" ]] || grep -qi microsoft /proc/version 2>/dev/null; then
  WIN_PROFILE="$(cmd.exe /C "echo %USERPROFILE%" 2>/dev/null | tr -d '\r' || true)"
  if [[ -n "$WIN_PROFILE" ]] && command -v wslpath &>/dev/null; then
    WSL_HOME="$(wslpath "$WIN_PROFILE" || true)"
    if [[ -d "$WSL_HOME" ]]; then
      TARGET_HOME="$WSL_HOME"
      COPY_MODE=true  # Windows programs cannot follow symlinks made in WSL
      WSL_COPY=true
      export SKILLGENIE_HOME="$TARGET_HOME"  # same target for skillgenie sync and doctor
      echo "ℹ WSL detected — targeting Windows home: $TARGET_HOME (copy mode)"
    fi
  fi
  if ! $WSL_COPY; then
    echo "⚠ WSL detected, but the Windows home was not found. Installing into $HOME," >&2
    echo "  which Windows programs do not read. For those, run setup.sh in Git Bash." >&2
  fi
fi

SKILLS_DEST="$TARGET_HOME/.agents/skills"
AGENTS_SRC="$DOTFILES_DIR/agents"
AGENTS_DEST="$TARGET_HOME/.agents/agents"
KIRO_DIR="$TARGET_HOME/.kiro/steering"
CLAUDE_FILE="$TARGET_HOME/.claude/CLAUDE.md"
CODEX_FILE="$TARGET_HOME/.codex/AGENTS.md"
COPILOT_FILE="$TARGET_HOME/.copilot/copilot-instructions.md"
SKILLGENIE_BIN_PATH=""

FULL=false
RULES_ONLY=false
SKILLS_ONLY=false
AGENTS_ONLY=false
AGENTS_REQUESTED=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --full) FULL=true ;;
    --copy) COPY_MODE=true ;;
    --rules-only) RULES_ONLY=true ;;
    --skills-only) SKILLS_ONLY=true ;;
    --agents-only) AGENTS_ONLY=true ;;
    --agents)
      shift
      if [[ $# -gt 0 && "$1" != --* ]]; then
        AGENTS_REQUESTED="$1"
      else
        AGENTS_REQUESTED="__PROMPT__"
        continue
      fi
      ;;
  esac
  shift
done

if $FULL; then
  echo "⚠ Full mode: ~/.agents/skills/ will be cleared and rebuilt."
  read -p "Continue? [y/N] " confirm
  [[ "$confirm" =~ ^[Yy]$ ]] || exit 0
fi

if $COPY_MODE; then
  echo "ℹ Copy mode: skills will be copied (not symlinked)"
fi

if $AGENTS_ONLY && [[ -z "$AGENTS_REQUESTED" ]]; then
  AGENTS_REQUESTED="all"
fi

# ── 0. Backup existing configs (first run only) ──────────────────────────────
BACKUP_DIR="$HOME/.skill-genie-backup"
if [[ ! -d "$BACKUP_DIR" ]]; then
  echo "→ Backing up existing configs to $BACKUP_DIR..."
  mkdir -p "$BACKUP_DIR"
  [[ -d "$TARGET_HOME/.kiro/steering" ]] && cp -R "$TARGET_HOME/.kiro/steering" "$BACKUP_DIR/kiro-steering" 2>/dev/null
  [[ -f "$TARGET_HOME/.claude/CLAUDE.md" ]] && cp "$TARGET_HOME/.claude/CLAUDE.md" "$BACKUP_DIR/CLAUDE.md" 2>/dev/null
  [[ -d "$TARGET_HOME/.claude/skills" ]] && cp -R "$TARGET_HOME/.claude/skills" "$BACKUP_DIR/claude-skills" 2>/dev/null
  [[ -f "$TARGET_HOME/.config/codex/instructions.md" ]] && cp "$TARGET_HOME/.config/codex/instructions.md" "$BACKUP_DIR/codex-instructions.md" 2>/dev/null
  [[ -d "$TARGET_HOME/.codex/skills" ]] && cp -R "$TARGET_HOME/.codex/skills" "$BACKUP_DIR/codex-skills" 2>/dev/null
  [[ -d "$TARGET_HOME/.agents/skills" ]] && cp -R "$TARGET_HOME/.agents/skills" "$BACKUP_DIR/agents-skills" 2>/dev/null
  echo "  ✓ Backup saved (restore with: cp -R $BACKUP_DIR/* ~/)"
fi

# Helper: link or copy a skill directory to a destination
install_skill() {
  local src="$1" dest="$2"
  if $COPY_MODE; then
    rm -rf "$dest"
    cp -R "$src" "$dest"
  else
    ln -sfn "$src" "$dest"
  fi
}

# Under WSL: a real file in the Windows home. An unchanged copy is left alone.
copy_file() {
  local src="$1" dest="$2"
  [[ ! -L "$dest" ]] && cmp -s "$src" "$dest" && return 0
  rm -f "$dest"
  cp "$src" "$dest"
}

# Link one rules file; copy it under WSL.
place_rule() {
  if $WSL_COPY; then copy_file "$1" "$2"; else ln -sf "$1" "$2"; fi
}

install_file() {
  local src="$1" dest="$2"
  if $WSL_COPY; then
    copy_file "$src" "$dest"
    return 0
  fi
  # Skip when the link is already correct. Some agents keep their config dir
  # on a read-only mount (a separate ZFS dataset, for one), where the rm below
  # fails with EROFS even though nothing needed changing. Mirrors the
  # already-linked check in link_to_native.
  local real_src real_dest
  real_src="$(readlink -f "$src" 2>/dev/null || true)"
  real_dest="$(readlink -f "$dest" 2>/dev/null || true)"
  [[ -n "$real_src" && "$real_src" == "$real_dest" ]] && return 0
  rm -f "$dest"
  ln -sfn "$src" "$dest"
}

# Point one agent's global rules file at router.md. A real file already there is the
# user's own, so it is kept in BACKUP_DIR first.
link_rules() {
  local dest="$1" label="$2"
  mkdir -p "$(dirname "$dest")"
  if [[ -f "$dest" && ! -L "$dest" ]] && ! cmp -s "$RULES_DIR/router.md" "$dest"; then
    local backup="$BACKUP_DIR/${label// /-}-$(basename "$dest").$(date +%Y%m%d%H%M%S)"
    mkdir -p "$BACKUP_DIR"
    cp "$dest" "$backup"
    echo "  ⚠ $label: existing rules backed up to $backup"
  fi
  if $COPY_MODE; then
    rm -f "$dest"
    cp "$RULES_DIR/router.md" "$dest"
  else
    install_file "$RULES_DIR/router.md" "$dest"
  fi
  echo "  ✓ $label: $dest"
}

# Claude Code, Codex, Copilot. The copy under WSL replaces a real file on every run,
# so there the user's own file is backed up first (link_rules).
install_router() {
  local dest="$1" label="$2"
  if $WSL_COPY; then
    link_rules "$dest" "$label"
    return 0
  fi
  mkdir -p "$(dirname "$dest")"
  ln -sf "$RULES_DIR/router.md" "$dest"
  echo "  ✓ $label: $dest"
}

list_available_agents() {
  local agent_file agent_name
  for agent_file in "$AGENTS_SRC"/*.md; do
    [[ -f "$agent_file" ]] || continue
    agent_name="$(basename "$agent_file" .md)"
    printf '%s\n' "$agent_name"
  done
}

resolve_agents_selection() {
  local selection="$1"
  local available=()
  local chosen=()
  local part idx agent_file agent_name

  while IFS= read -r agent_name; do
    [[ -n "$agent_name" ]] && available+=("$agent_name")
  done < <(list_available_agents)

  if [[ ${#available[@]} -eq 0 ]]; then
    return 0
  fi

  if [[ "$selection" == "__PROMPT__" || -z "$selection" ]]; then
    echo "Available agents:"
    for idx in "${!available[@]}"; do
      printf '  %d) %s\n' "$((idx + 1))" "${available[$idx]}"
    done
    echo "  a) all"
    read -p "Select agents to install [numbers/comma-separated/a]: " selection
  fi

  if [[ "$selection" == "all" || "$selection" == "a" ]]; then
    printf '%s\n' "${available[@]}"
    return 0
  fi

  IFS=',' read -r -a parts <<< "$selection"
  for part in "${parts[@]}"; do
    part="${part// /}"
    [[ -z "$part" ]] && continue
    if [[ "$part" =~ ^[0-9]+$ ]]; then
      idx=$((part - 1))
      if [[ $idx -ge 0 && $idx -lt ${#available[@]} ]]; then
        chosen+=("${available[$idx]}")
      fi
    else
      chosen+=("$part")
    fi
  done

  printf '%s\n' "${chosen[@]}"
}

# Ensure skills.yaml exists
if [[ ! -f "$DOTFILES_DIR/skills.yaml" ]]; then
  if [[ -f "$DOTFILES_DIR/skills.yaml.example" ]]; then
    cp "$DOTFILES_DIR/skills.yaml.example" "$DOTFILES_DIR/skills.yaml"
    echo "ℹ Created skills.yaml from example. Edit it to customize your remote skills."
  fi
fi

# Ensure rules/ exists
if [[ ! -d "$RULES_DIR" ]] || [[ -z "$(ls "$RULES_DIR"/*.md 2>/dev/null)" ]]; then
  if [[ -d "$DOTFILES_DIR/rules.example" ]]; then
    mkdir -p "$RULES_DIR"
    cp "$DOTFILES_DIR/rules.example"/*.md "$RULES_DIR/"
    echo "ℹ Created rules/ from examples (placeholder only)."
    echo "  → To generate personalized rules, tell your agent: skillgenie read init-rules"
  fi
fi

if [[ ! -d "$AGENTS_SRC" ]] || [[ -z "$(ls "$AGENTS_SRC"/*.md 2>/dev/null)" ]]; then
  echo "⚠ No agents found in $AGENTS_SRC"
fi

# ── 1. Kiro: symlink individual rule files ────────────────────────────────────
if ! $SKILLS_ONLY && ! $AGENTS_ONLY; then

# Install topic files to fixed location for all agents to read on demand
RULES_GLOBAL="$TARGET_HOME/.agents/rules"
mkdir -p "$RULES_GLOBAL"
for f in "$RULES_DIR"/*.md; do
  [[ "$(basename "$f")" == "README.md" ]] && continue
  place_rule "$f" "$RULES_GLOBAL/$(basename "$f")"
done

if command -v kiro &>/dev/null || [[ -d "$KIRO_DIR" ]]; then
  echo "→ Setting up Kiro rules..."
  mkdir -p "$KIRO_DIR"
  # Backup and remove real files a rule below replaces. The user's other steering
  # files stay where they are.
  for rule in "$RULES_DIR"/*.md; do
    f="$KIRO_DIR/$(basename "$rule")"
    [[ -e "$f" ]] || continue
    [[ -L "$f" ]] && continue
    $WSL_COPY && cmp -s "$rule" "$f" && continue  # our own copy from an earlier run
    echo "  ⚠ Found existing file: $(basename "$f") — backing up to $BACKUP_DIR/"
    mkdir -p "$BACKUP_DIR"
    backup="$BACKUP_DIR/$(basename "$f")"
    # A later copy must not overwrite the user's own file from the first run
    $WSL_COPY && [[ -e "$backup" ]] && backup="$backup.$(date +%Y%m%d%H%M%S)"
    mv "$f" "$backup"
  done
  for f in "$RULES_DIR"/*.md; do
    place_rule "$f" "$KIRO_DIR/$(basename "$f")"
  done
  echo "  ✓ Kiro: $($WSL_COPY && echo copied || echo symlinked) $(ls "$RULES_DIR"/*.md | wc -l | tr -d ' ') rule files"
fi

# ── 2. Claude Code: symlink router rules ──────────────────────────────────────
if command -v claude &>/dev/null || [[ -d "$TARGET_HOME/.claude" ]]; then
  echo "→ Setting up Claude Code rules..."
  install_router "$CLAUDE_FILE" "Claude Code"
fi

# ── 3. Codex: symlink router rules ───────────────────────────────────────────
if command -v codex &>/dev/null || [[ -d "$TARGET_HOME/.codex" ]]; then
  echo "→ Setting up Codex rules..."
  install_router "$CODEX_FILE" "Codex"
fi

# ── 4. GitHub Copilot: symlink router rules ──────────────────────────────────
if command -v copilot &>/dev/null || [[ -d "$TARGET_HOME/.copilot" ]]; then
  echo "→ Setting up GitHub Copilot rules..."
  install_router "$COPILOT_FILE" "GitHub Copilot"
fi

# ── 5. Devin, OpenCode, Gemini: symlink router rules ─────────────────────────
echo "→ Setting up rules for other detected agents..."
# Devin (formerly Windsurf), CLI + Desktop
if command -v devin &>/dev/null || [[ -d "$TARGET_HOME/.config/devin" ]] || [[ -d "$TARGET_HOME/.devin" ]] || [[ -d "$TARGET_HOME/.devin-next" ]]; then
  link_rules "$TARGET_HOME/.config/devin/AGENTS.md" "devin"
  if [[ -e "$TARGET_HOME/.windsurf/global_rules.md" ]]; then
    echo "  ⚠ devin: it still imports ~/.windsurf/global_rules.md beside these rules; remove that file if it is outdated"
  fi
fi
if command -v opencode &>/dev/null || [[ -d "$TARGET_HOME/.config/opencode" ]]; then
  link_rules "$TARGET_HOME/.config/opencode/AGENTS.md" "opencode"
fi
if command -v gemini &>/dev/null || command -v antigravity &>/dev/null || [[ -d "$TARGET_HOME/.gemini" ]]; then
  link_rules "$TARGET_HOME/.gemini/GEMINI.md" "gemini"
fi
# Orca starts Codex with a CODEX_HOME of its own per account, which does not read ~/.codex
for codex_home in "$TARGET_HOME"/.orca/codex-accounts/*/home "$TARGET_HOME/.orca/codex-runtime-home/home"; do
  [[ -d "$codex_home" ]] && link_rules "$codex_home/AGENTS.md" "orca-codex"
done

fi # end !SKILLS_ONLY

# ── 3. Agents: sync custom agent definitions ─────────────────────────────────
if [[ -n "$AGENTS_REQUESTED" ]] || $AGENTS_ONLY; then
  if [[ -d "$AGENTS_SRC" ]]; then
    echo "→ Syncing agents..."
    mkdir -p "$AGENTS_DEST"

    AGENT_SELECTION="$(resolve_agents_selection "${AGENTS_REQUESTED:-}")"
    if [[ -z "$AGENT_SELECTION" ]]; then
      echo "  – No agents selected, skipping"
    else
      while IFS= read -r agent_name; do
        [[ -z "$agent_name" ]] && continue
        agent_src="$AGENTS_SRC/$agent_name.md"
        [[ -f "$agent_src" ]] || continue
        install_file "$agent_src" "$AGENTS_DEST/$agent_name.md"
      done <<< "$AGENT_SELECTION"
      echo "  ✓ Agents linked to shared registry"
    fi
  fi
fi

# ── 4. Skills: sync from manifest ────────────────────────────────────────────
if ! $RULES_ONLY && ! $AGENTS_ONLY; then

echo "→ Syncing skills..."
mkdir -p "$SKILLS_DEST"

if $FULL; then
  echo "  Clearing $SKILLS_DEST..."
  rm -rf "$SKILLS_DEST"/*
fi

# 4a. Local skills (in this repo)
SKILLGENIE_PATH="$DOTFILES_DIR/skills"

for skill_dir in "$SKILLGENIE_PATH"/*/; do
  skill_name="$(basename "$skill_dir")"
  [[ -f "$skill_dir/SKILL.md" ]] || continue
  install_skill "$skill_dir" "$SKILLS_DEST/$skill_name"
done
echo "  ✓ Local skills linked from skill-genie"

# 4b. Remote skills (read from skills.yaml) — delegates to skillgenie sync
if [[ -f "$DOTFILES_DIR/skills.yaml" ]]; then
  if $COPY_MODE; then
    "$DOTFILES_DIR/skillgenie" sync --copy
  else
    "$DOTFILES_DIR/skillgenie" sync
  fi
fi

# ── 4c. Optional skills (only if tool is installed) ───────────────────────────
echo "→ Checking optional tool skills..."

# Trellis
if command -v trellis &>/dev/null; then
  # Derive the package root from the trellis binary so this works regardless of
  # install method (nvm, Homebrew, pnpm). Fall back to the npm global root.
  TRELLIS_SKILLS=""
  TRELLIS_BIN="$(readlink -f "$(command -v trellis)" 2>/dev/null || true)"
  if [[ -n "$TRELLIS_BIN" ]]; then
    TRELLIS_CANDIDATE="$(dirname "$TRELLIS_BIN")/../dist/templates/codex/skills"
    [[ -d "$TRELLIS_CANDIDATE" ]] && TRELLIS_SKILLS="$TRELLIS_CANDIDATE"
  fi
  [[ -z "$TRELLIS_SKILLS" ]] && TRELLIS_SKILLS="$(npm root -g)/@mindfoldhq/trellis/dist/templates/codex/skills"
  if [[ -d "$TRELLIS_SKILLS" ]]; then
    for skill in start brainstorm check check-cross-layer update-spec before-dev break-loop finish-work; do
      [[ -d "$TRELLIS_SKILLS/$skill" ]] && install_skill "$TRELLIS_SKILLS/$skill" "$SKILLS_DEST/$skill"
    done
    echo "  ✓ trellis skills linked"
  else
    echo "  ⚠ trellis installed but skills path not found"
  fi
else
  echo "  – trellis not found, skipping"
fi

# ── 5. Native agent skill paths (only if agent is installed) ──────────────────
echo "→ Linking skills to detected agent paths..."

linked_agents=""

link_to_native() {
  local native_dir="$1" agent_name="$2"
  mkdir -p "$native_dir"
  local real_native real_dest
  real_native="$(readlink -f "$native_dir" 2>/dev/null || echo "$native_dir")"
  real_dest="$(readlink -f "$SKILLS_DEST" 2>/dev/null || echo "$SKILLS_DEST")"
  # Already points to primary skills dir
  [[ "$real_native" == "$real_dest" ]] && linked_agents="$linked_agents $agent_name(✓)" && return
  for skill in "$SKILLS_DEST"/*/; do
    local skill_name real_skill
    skill_name="$(basename "$skill")"
    real_skill="$(readlink -f "$skill" 2>/dev/null || echo "$skill")"
    [[ -d "$real_skill" ]] || continue
    [[ -f "$real_skill/SKILL.md" ]] || continue
    install_skill "$real_skill" "$native_dir/$skill_name" 2>/dev/null || true
  done
  linked_agents="$linked_agents $agent_name"
}

command -v codex &>/dev/null && link_to_native "$TARGET_HOME/.codex/skills" "codex" || true
command -v claude &>/dev/null && link_to_native "$TARGET_HOME/.claude/skills" "claude" || true
if command -v kiro &>/dev/null || [[ -d "$TARGET_HOME/.kiro" ]]; then
  link_to_native "$TARGET_HOME/.kiro/skills" "kiro"
fi
if [[ -d "$TARGET_HOME/.kiro/crew" ]]; then
  link_to_native "$TARGET_HOME/.kiro/crew/skills" "kirocrew"
fi
if command -v openclaw &>/dev/null || [[ -d "$TARGET_HOME/.openclaw" ]]; then
  link_to_native "$TARGET_HOME/.openclaw/skills" "openclaw"
fi
if command -v hermes &>/dev/null || [[ -d "$TARGET_HOME/.hermes" ]]; then
  link_to_native "$TARGET_HOME/.hermes/skills" "hermes"
fi
if command -v opencode &>/dev/null || [[ -d "$TARGET_HOME/.config/opencode" ]]; then
  link_to_native "$TARGET_HOME/.config/opencode/skills" "opencode"
fi
# Devin (CLI + Desktop); both read ~/.config/devin/skills
if command -v devin &>/dev/null || [[ -d "$TARGET_HOME/.config/devin" ]] || [[ -d "$TARGET_HOME/.devin" ]] || [[ -d "$TARGET_HOME/.devin-next" ]]; then
  link_to_native "$TARGET_HOME/.config/devin/skills" "devin"
fi
command -v antigravity &>/dev/null && link_to_native "$TARGET_HOME/.gemini/antigravity/skills" "antigravity" || true
command -v cursor &>/dev/null && link_to_native "$TARGET_HOME/.cursor/skills" "cursor" || true
command -v gh &>/dev/null && [[ -d "$TARGET_HOME/.github" ]] && link_to_native "$TARGET_HOME/.github/skills" "copilot" || true
# GitHub Copilot CLI + Copilot app (both load personal Agent Skills from ~/.copilot/skills)
if command -v copilot &>/dev/null || [[ -d "$TARGET_HOME/.copilot" ]]; then
  link_to_native "$TARGET_HOME/.copilot/skills" "copilot-cli"
fi

if [[ -z "$linked_agents" ]]; then
  echo "  – No additional agents detected, skipping"
else
  echo "  ✓ Skills linked to:$linked_agents"
fi

fi # end !RULES_ONLY

# ── 5b. Native agent paths ───────────────────────────────────────────────────
if ! $RULES_ONLY; then
echo "→ Linking agents to detected agent paths..."

linked_agent_targets=""

link_agent_to_native() {
  local native_dir="$1" agent_name="$2"
  mkdir -p "$native_dir"
  install_file "$AGENTS_DEST/$agent_name.md" "$native_dir/$agent_name.md"
  linked_agent_targets="$linked_agent_targets $agent_name"
}

# Convert MD agent to Kiro Crew JSON format
convert_agent_to_json() {
  local md_file="$1" json_file="$2"
  python3 -c "
import json, re, sys

text = open(sys.argv[1]).read()
m = re.match(r'^---\n(.*?)\n---\n?(.*)', text, re.DOTALL)
if not m:
    sys.exit(0)

front, body = m.group(1), m.group(2).strip()
fields = {}
for line in front.splitlines():
    km = re.match(r'^(\w+):\s*(.+)', line)
    if km:
        k, v = km.group(1), km.group(2).strip().strip('\"').strip(\"'\")
        fields[k] = v

# Map model names to Kiro Crew format
model_map = {
    'opus': 'claude-opus-4.6',
    'sonnet': 'claude-sonnet-4-20250514',
    'haiku': 'claude-haiku-4.5',
}
model = fields.get('model', 'claude-sonnet-4-20250514')
model = model_map.get(model, model)

agent_json = {
    'name': fields.get('name', ''),
    'description': fields.get('description', ''),
    'model': model,
    'prompt': body,
}

out = json.dumps(agent_json, indent=2, ensure_ascii=False) + '\n'

# Already current — do not rewrite. The destination is sometimes a read-only
# mount, and an unconditional write fails there even with nothing to change.
try:
    if open(sys.argv[2]).read() == out:
        sys.exit(0)
except OSError:
    pass

try:
    with open(sys.argv[2], 'w') as f:
        f.write(out)
except OSError as exc:
    print('  - skip %s: %s' % (sys.argv[2], exc.strerror), file=sys.stderr)
" "$md_file" "$json_file"
}

link_agent_to_kirocrew() {
  local native_dir="$1" agent_name="$2"
  mkdir -p "$native_dir"
  # Kiro Crew reads JSON only — convert MD agent to JSON
  convert_agent_to_json "$AGENTS_DEST/$agent_name.md" "$native_dir/$agent_name.json"
  linked_agent_targets="$linked_agent_targets $agent_name(json)"
}

for agent_file in "$AGENTS_DEST"/*.md; do
  [[ -f "$agent_file" ]] || continue
  agent_name="$(basename "$agent_file" .md)"
  command -v claude &>/dev/null || [[ -d "$TARGET_HOME/.claude" ]] && [[ "$agent_name" == "dev-inbox-planner" ]] && link_agent_to_native "$TARGET_HOME/.claude/agents" "$agent_name"
  command -v codex &>/dev/null || [[ -d "$TARGET_HOME/.codex" ]] && [[ "$agent_name" == "dev-inbox-planner" ]] && link_agent_to_native "$TARGET_HOME/.codex/agents" "$agent_name"
  command -v kiro &>/dev/null || [[ -d "$TARGET_HOME/.kiro" ]] && [[ "$agent_name" == "dev-inbox-planner" ]] && link_agent_to_native "$TARGET_HOME/.kiro/agents" "$agent_name"
  [[ -d "$TARGET_HOME/.kiro/crew" ]] && head -1 "$agent_file" | grep -q '^---$' && link_agent_to_kirocrew "$TARGET_HOME/.kiro/agents" "$agent_name"
  command -v copilot &>/dev/null || [[ -d "$TARGET_HOME/.copilot" ]] && [[ "$agent_name" == "dev-inbox-planner" ]] && link_agent_to_native "$TARGET_HOME/.copilot/agents" "$agent_name"
done

if [[ -z "$linked_agent_targets" ]]; then
  echo "  – No additional agent targets detected, skipping"
else
  echo "  ✓ Agents linked to:$linked_agent_targets"
fi
fi

# ── 6. skillgenie CLI ─────────────────────────────────────────────────────────
echo "→ Linking skillgenie to PATH..."
SKILLGENIE_BIN="$DOTFILES_DIR/skillgenie"
if [[ -f "$SKILLGENIE_BIN" ]]; then
  chmod +x "$SKILLGENIE_BIN"
  if [[ -d /opt/homebrew/bin ]]; then
    ln -sf "$SKILLGENIE_BIN" /opt/homebrew/bin/skillgenie
  elif [[ -d "$HOME/.local/bin" ]]; then
    mkdir -p "$HOME/.local/bin"
    ln -sf "$SKILLGENIE_BIN" "$HOME/.local/bin/skillgenie"
  fi
  echo "  ✓ skillgenie linked"
fi

echo ""
echo "✅ Done. All rules and skills are in place."

# ── 6b. Health check ──────────────────────────────────────────────────────────
# A dangling skill link is invisible to the agent — the skill silently never
# triggers. Surface it here rather than letting it rot.
echo ""
echo "→ Checking skill link health..."
"$DOTFILES_DIR/skillgenie" doctor || \
  echo "  ⚠ Run 'skillgenie doctor --fix' to repair the entries listed above."

# ── 7. Zsh completions ────────────────────────────────────────────────────────
if [[ -f "$DOTFILES_DIR/completions/_skillgenie" ]]; then
  mkdir -p "$HOME/.zsh/completions"
  ln -sf "$DOTFILES_DIR/completions/_skillgenie" "$HOME/.zsh/completions/_skillgenie"
fi
