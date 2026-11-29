#!/usr/bin/env bash
# Neither README may point at hooks/hooks.json (ADR 0006). On a hit, wait and read again,
# so an editor that writes the file in two steps is not caught half-written.
set -u
rc=0
for f in README.md plugin/README.md; do
  if grep -q 'hooks/hooks\.json' "$f"; then
    sleep 3
    if grep -n 'hooks/hooks\.json' "$f"; then echo "$f points at the removed hooks file"; rc=1; fi
  fi
done
exit $rc
