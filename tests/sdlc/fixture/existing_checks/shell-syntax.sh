#!/usr/bin/env bash
# shell-syntax: every *.sh file in the tree passes `bash -n`.
set -u
rc=0
while IFS= read -r f; do
  bash -n "$f" 2>/dev/null || { echo "shell-syntax: $f has a syntax error"; rc=1; }
done < <(find . -path ./.git -prune -o -type f -name '*.sh' -print | sort)
exit $rc
