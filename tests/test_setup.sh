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

echo; [[ $fails -eq 0 ]] && echo "all passed" || { echo "$fails failed"; exit 1; }
