#!/usr/bin/env bash
# No two ADR files share a number.
set -u
dups=$(ls docs/adr 2>/dev/null | grep -E '^[0-9]{4}-' | cut -c1-4 | sort | uniq -d)
[ -z "$dups" ] || { echo "duplicate ADR number: $dups"; exit 1; }
exit 0
