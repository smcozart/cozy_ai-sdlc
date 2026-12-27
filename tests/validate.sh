#!/usr/bin/env bash
# The gate: one command, one exit code.
#   tests/validate.sh [<range>]   print the range: and flagged: lines for <range> (default: the dirty tree, else the last commit), then run the tests
#   tests/validate.sh --witness   the hold's fail-first rows
# This repo's tests: tests/ship_test.sh, then scaffold the template into a temp repo, commit, clone it, and run its gate and its witness there.
# Exit 0 only when the tests pass; exit 2 when the range cannot be read.
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE  # #45: a hook-exported GIT_DIR makes rev-parse return cwd (tests/), not the root
cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)" || exit 2
LANE_HOLD='^(tests/validate\.sh$|\.github/workflows/|\.githooks/|plugin/templates/new-project/files/tests/validate\.sh$|plugin/templates/new-project/files/\.github/workflows/|plugin/templates/new-project/scaffold\.sh$|plugin/skills/intent-conversation/ship\.sh$|tests/ship_test\.sh$)'
# >>> hold: byte-for-byte the same in tests/validate.sh and plugin/templates/new-project/files/tests/validate.sh
# LANE_HOLD (above the block) lists the files that check other files. `flagged: yes` = a human merges.
# Renames read as delete+add (--no-renames), so a move out of a held path is the delete it is. Paths are read
# NUL-separated (-z), so git never quotes them (#78: core.quotePath=off still quotes `"`, `\`, control chars).
lane_of() {  # lane_of <root> <range> -> sets held; rc 2 (lane_why says why) when there is no range to read
  local r=$1 range=$2 st untracked=""
  local -x LC_ALL=C   # paths are bytes: a UTF-8 locale makes tr/grep abort on an invalid byte and drop the hold (#78)
  held=""; lane_why=""
  [[ $range != -* ]] || { lane_why="usage: tests/validate.sh [<range>] — a range never starts with - (git diff would read it as an option)"; return 2; }
  # -z output, one path per line: NUL ends the path, a newline inside a path becomes a tab
  st=$(git -C "$r" diff -z --no-renames --ignore-submodules=none --name-only "$range" 2>/dev/null | tr '\n\0' '\t\n') || { lane_why="git diff $range failed — fix the range (bad ref, or a shallow clone: git fetch --unshallow)"; return 2; }
  # the dirty tree includes untracked files; `git diff HEAD` does not list them, so a new file would otherwise vanish from the hold
  [ "$range" != HEAD ] || untracked=$(git -C "$r" ls-files -z --others --exclude-standard | tr '\n\0' '\t\n')
  [ -n "$st$untracked" ] || { lane_why="empty range — fix the range"; return 2; }
  held=$(printf '%s\n%s\n' "$st" "$untracked" | grep -E "$LANE_HOLD" | tr '\n' ' ') || true   # no held path is not an error
}
lane() {  # lane [<range>] -> prints the range: and flagged: lines; rc 2 when there is no range to read
  local range=${1:-} rc
  if [ -z "$range" ]; then   # default: the dirty tree (untracked files too), else the last commit
    range=HEAD~1..HEAD
    { git diff --quiet --ignore-submodules=none HEAD 2>/dev/null && [ -z "$(git ls-files --others --exclude-standard)" ]; } || range=HEAD
    [ "$range" = HEAD ] || git rev-parse -q --verify HEAD~1 >/dev/null || { echo "range: none — first commit"; return 0; }
  fi
  lane_of . "$range"; rc=$?; lane_why=${lane_why//[[:cntrl:]]/?}; held=${held//[[:cntrl:]]/?}   # no control char reaches the terminal
  [ "$rc" = 0 ] || { echo "range: none — $lane_why"; return 2; }
  if [ "$range" = HEAD ]; then echo "range: dirty tree vs $(git rev-parse --short HEAD)"
  elif [[ $range == *..* ]]; then echo "range: $(git rev-parse --short "${range%%..*}")..$(git rev-parse --short "${range##*..}")"
  else echo "range: $range"; fi
  if [ -n "$held" ]; then echo "flagged: yes — a human merges: ${held% }"; else echo "flagged: no"; fi
}
witness() {  # the hold's fail-first rows, in a scratch repo; rc 0 only when every row gives its expected result
  local g n=0 bad=0 h
  g=$(mktemp -d "${TMPDIR:-/tmp}/witness.XXXXXX") || return 2; trap "rm -rf '$g'" EXIT   # expanded now: g is local
  gw() { git -C "$g" "$@"; }
  row() {  # row <yes|no> <label> <range>: lane_of on the scratch repo, then reset it
    local got=no; n=$((n+1)); lane_of "$g" "$3"; [ -z "$held" ] || got=yes
    if [ "$got" = "$1" ]; then echo "witness ok: $2 — flagged: $1"; else echo "witness FAIL: $2 — expected flagged: $1, got $got"; bad=$((bad+1)); fi
    gw reset -q --hard >/dev/null 2>&1; gw clean -fdq >/dev/null 2>&1
  }
  git init -q "$g" && gw config user.name witness && gw config user.email witness@localhost && gw config commit.gpgsign false \
    && gw config core.hooksPath /dev/null && gw config core.autocrlf false && gw config core.protectNTFS false || return 2
  mkdir -p "$g/tests" "$g/.github/workflows"; printf 'x\n' | tee "$g/tests/validate.sh" "$g/.github/workflows/gate.yml" >"$g/README.md"
  gw add -A && gw commit -qm base || return 2
  printf 'x\n' >>"$g/tests/validate.sh";          row yes 'a held path' HEAD
  printf 'x\n' >>"$g/README.md";                  row no  'an unheld path' HEAD
  gw mv .github/workflows/gate.yml gate.yml;      row yes 'a rename out of a held path' HEAD
  printf 'x\n' >"$g/.github/workflows/new.yml";   row yes 'an untracked new held file' HEAD
  n=$((n+1)); lane_of "$g" --output="$g/pwned"
  if [ $? = 2 ] && [ ! -e "$g/pwned" ]; then echo "witness ok: a range that starts with - — usage error, no file written"
  else echo "witness FAIL: a range that starts with - — expected a usage error"; bad=$((bad+1)); fi
  # index-only paths (stdin, never argv: Windows would rewrite the bytes): a quoted held name and an invalid UTF-8 name (#78)
  h=$(printf 'x\n' | gw hash-object -w --stdin)
  printf '100644 %s\t%s\n' "$h" '.github/workflows/a"b.yml' "$h" "$(printf 'a\377b.md')" | gw update-index --add --index-info && gw commit -qm odd || return 2
  row yes 'an odd path (#78)' HEAD~1..HEAD
  # a submodule at a held path, which the change's own .gitmodules tells git to leave out of every diff
  printf '[submodule "s"]\n\tpath = .github/workflows/s\n\turl = ./s\n\tignore = all\n' >"$g/.gitmodules"; gw add .gitmodules
  gw update-index --add --cacheinfo "160000,$(gw rev-parse HEAD~1),.github/workflows/s" && gw commit -qm sub || return 2
  gw update-index --cacheinfo "160000,$(gw rev-parse HEAD~1),.github/workflows/s" && gw commit -qm bump || return 2
  row yes 'a submodule bump that .gitmodules hides' HEAD~1..HEAD
  echo "$n witnesses, $bad unexpected"
  [ "$bad" = 0 ]
}
# <<< hold
run_tests() {  # the new-project route on a temp repo: scaffold, add (gate executable), commit, clone, check
  local root=$PWD d p out rc=1
  d=$(mktemp -d "${TMPDIR:-/tmp}/scaffold.XXXXXX") || return 1; p=$d/p
  gq() { git -c user.name=ci -c user.email=ci@localhost -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
  if git init -q "$p" && git -C "$p" symbolic-ref HEAD refs/heads/main \
     && out=$(cd "$p" && bash "$root/plugin/templates/new-project/scaffold.sh" . --owner demo --name demo) \
     && (cd "$p" && git add -- $(sed -nE 's/^(wrote|appended): //p' <<<"$out") && git add --chmod=+x -- tests/validate.sh && gq commit -qm scaffold) \
     && git clone -q "$p" "$d/c"; then
    cd "$d/c"
    if git ls-files --eol | grep 'w/crlf'; then echo "tests: FAIL — a CRLF file in the scaffolded checkout"
    elif [ "$(git ls-files -s tests/validate.sh | cut -c1-6)" != 100755 ]; then echo "tests: FAIL — the scaffolded gate is not executable"
    elif bash tests/validate.sh && bash tests/validate.sh --witness; then echo "tests: ok — the scaffolded template's gate and witness pass"; rc=0
    else echo "tests: FAIL — the scaffolded template's gate"; fi
    cd "$root" || return 1
  else echo "tests: FAIL — cannot scaffold, commit and clone the template in $d"; fi
  rm -rf "$d"; return $rc
}

case ${1:-} in
  --witness) witness; exit $? ;;
  -*) echo "usage: tests/validate.sh [<range>] | --witness" >&2; exit 2 ;;
esac
lane "${1:-}" || exit 2
bash tests/ship_test.sh && run_tests
