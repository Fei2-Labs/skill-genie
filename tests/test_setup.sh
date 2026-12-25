#!/bin/bash
# Runs setup.sh against throwaway copies and an empty HOME. Usage: bash tests/test_setup.sh
set -uo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
fails=0

check() { # name, then a command that must succeed
  local name="$1"; shift
  if "$@"; then echo "ok   $name"; else echo "FAIL $name"; fails=$((fails + 1)); fi
}

# A small copy of the repository: no remote skills, one local one.
new_case() {
  CASE="$WORK/$1"; HOME_DIR="$CASE/home"
  mkdir -p "$CASE/repo/skills" "$HOME_DIR"/{.claude,.codex,.copilot,.kiro}
  cp -R "$REPO"/{setup.sh,skillgenie,agents,rules.example,completions} "$CASE/repo/"
  mkdir "$CASE/repo/skills/demo"
  printf -- '---\nname: demo\ndescription: test skill\n---\n' > "$CASE/repo/skills/demo/SKILL.md"
  echo "skills: []" > "$CASE/repo/skills.yaml"
}

run_setup() { # extra PATH dir or "", then arguments
  local bin="$1"; shift
  env -i HOME="$HOME_DIR" PATH="${bin:+$bin:}/usr/bin:/bin" ${WSL_NAME:+WSL_DISTRO_NAME=$WSL_NAME} \
    bash "$CASE/repo/setup.sh" "$@" >"$CASE/out" 2>"$CASE/err" </dev/null
}

snapshot() { (cd "$CASE" && find home repo -printf '%p %y %l %s %T@\n' | sort); }

# Help and bad arguments: right exit code, options printed, nothing written.
n=0
expect_untouched() { # exit code, stream with the options, arguments...
  local code="$1" stream="$2" before got; shift 2
  n=$((n + 1)); new_case "args$n"
  before="$(snapshot)"
  run_setup "" "$@"; got=$?
  check "[$*] exits $code" test "$got" -eq "$code"
  check "[$*] prints the options" grep -q -- '--rules-only' "$CASE/$stream"
  check "[$*] writes nothing" test "$before" = "$(snapshot)"
}
expect_untouched 0 out --help
expect_untouched 0 out -h
expect_untouched 0 out --full --help
expect_untouched 0 out --agents -h
expect_untouched 2 err --rule-only
expect_untouched 2 err --copy --bogus
expect_untouched 2 err -x
expect_untouched 2 err help
expect_untouched 2 err ""
expect_untouched 2 err --agents -x
expect_untouched 2 err --agents all extra

# Valid arguments still install.
new_case valid
run_setup "" --copy --agents all; code=$?
check "--copy --agents all exits 0" test "$code" -eq 0
check "--copy --agents all installs a skill" test -f "$HOME_DIR/.agents/skills/demo/SKILL.md"
check "--copy --agents all installs an agent" test -n "$(ls "$HOME_DIR/.agents/agents")"
new_case order
run_setup "" --agents --rules-only
check "--agents without a value accepts another option after it" test -f "$HOME_DIR/.claude/CLAUDE.md"

# WSL: stand-ins for cmd.exe and wslpath, and a Windows home with a space in its name.
wsl_case() {
  new_case "$1"; WIN="$CASE/c/Users/Test User"
  mkdir -p "$CASE/bin" "$CASE/remote/extra" "$WIN"/{.claude,.codex,.copilot,.gemini,.kiro/steering}
  printf '#!/bin/sh\nprintf "C:\\\\\\\\Users\\\\\\\\Test User\\r\\n"\n' > "$CASE/bin/cmd.exe"
  printf '#!/bin/sh\n[ "$1" = "C:\\\\Users\\\\Test User" ] && echo "%s"\n' "$WIN" > "$CASE/bin/wslpath"
  chmod +x "$CASE"/bin/*
  printf -- '---\nname: extra\n---\n' > "$CASE/remote/extra/SKILL.md"
  printf 'remote:\n  - local: %s\n    pick: [extra]\n' "$CASE/remote" > "$CASE/repo/skills.yaml"
  echo "my own rules" > "$WIN/.kiro/steering/router.md"
  echo "my own claude rules" > "$WIN/.claude/CLAUDE.md"
}
no_links() { [[ -z "$(find "$1" -type l)" ]]; }
kept() { grep -rqx "$1" "$HOME_DIR/.skill-genie-backup"; }

wsl_case wsl
WSL_NAME=Test run_setup "$CASE/bin" --agents all; code=$?
rules="$CASE/repo/rules/router.md"
check "wsl: exits 0" test "$code" -eq 0
for f in .kiro/steering/router.md .claude/CLAUDE.md .codex/AGENTS.md .copilot/copilot-instructions.md .gemini/GEMINI.md .agents/rules/router.md; do
  check "wsl: Windows home gets $f" cmp -s "$rules" "$WIN/$f"
done
check "wsl: Windows home gets the local skill" test -f "$WIN/.kiro/skills/demo/SKILL.md"
check "wsl: Windows home gets the skills.yaml skill" test -f "$WIN/.agents/skills/extra/SKILL.md"
check "wsl: Windows home gets the agents" test -f "$WIN/.claude/agents/dev-inbox-planner.md"
check "wsl: no symlink in the Windows home" no_links "$WIN"
check "wsl: agent folders in the WSL home stay empty" test -z \
  "$(cd "$HOME_DIR" && find . -mindepth 1 -regex '\./\.\(agents\|claude\|codex\|copilot\|kiro\).*' -not -type d)"
echo "changed rule" >> "$rules"
WSL_NAME=Test run_setup "$CASE/bin"
check "wsl: a second run updates the copies" cmp -s "$rules" "$WIN/.kiro/steering/router.md"
check "wsl: the user's own Kiro rules stay in the backup" kept "my own rules"
check "wsl: the user's own Claude rules stay in the backup" kept "my own claude rules"

# Left over from an earlier run: symlinks in the Windows home become real files.
wsl_case wsl-old-links
mkdir "$CASE/repo/rules"; cp "$CASE/repo/rules.example/"*.md "$CASE/repo/rules/"
ln -sf "$CASE/repo/rules/router.md" "$WIN/.kiro/steering/router.md"
ln -sf "$CASE/repo/rules/router.md" "$WIN/.claude/CLAUDE.md"
WSL_NAME=Test run_setup "$CASE/bin"
check "wsl: old symlinks are replaced by files" no_links "$WIN"

# No Windows home to be found: say so.
new_case wsl-none
WSL_NAME=Test run_setup ""; code=$?
check "wsl: exits 0 without a Windows home" test "$code" -eq 0
check "wsl: warns when the Windows home is not found" grep -q "Windows home was not found" "$CASE/err"

# Other systems keep symlinks.
new_case plain
mkdir "$HOME_DIR/.kiro/steering"
run_setup ""
check "no wsl: rules are symlinks" test -L "$HOME_DIR/.claude/CLAUDE.md"
check "no wsl: Kiro rules are symlinks" test -L "$HOME_DIR/.kiro/steering/router.md"
check "no wsl: no WSL message" test -z "$(grep -h WSL "$CASE/out" "$CASE/err")"

echo; [[ $fails -eq 0 ]] && echo "all passed" || { echo "$fails failed"; exit 1; }
