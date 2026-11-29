#!/usr/bin/env bash
# Every relative markdown link in docs/verify/*.md resolves to a file.
set -u
rc=0
for f in docs/verify/*.md; do
  [ -f "$f" ] || continue
  d=$(dirname "$f")
  while IFS= read -r t; do
    [ -n "$t" ] || continue
    [ -e "$d/$t" ] || { echo "$f: broken link -> $t"; rc=1; }
  done < <(grep -oE '\]\([^)#]+' "$f" | sed 's/^](//' | grep -vE '^(https?:|mailto:)')
done
exit $rc
