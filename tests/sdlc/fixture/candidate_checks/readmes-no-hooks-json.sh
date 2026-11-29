#!/usr/bin/env bash
# Neither README may point at hooks/hooks.json: the advisory hooks were removed (ADR 0006).
set -u
rc=0
for f in README.md plugin/README.md; do
  if grep -n 'hooks/hooks\.json' "$f"; then echo "$f points at the removed hooks file"; rc=1; fi
done
exit $rc
