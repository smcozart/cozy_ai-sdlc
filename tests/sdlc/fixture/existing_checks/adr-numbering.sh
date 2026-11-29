#!/usr/bin/env bash
# adr-numbering: docs/adr/NNNN-*.md numbers are unique and run 0001..N with no gap.
set -u
[ -d docs/adr ] || { echo "adr-numbering: docs/adr missing"; exit 1; }
n=0
for f in $(ls docs/adr | grep -E '^[0-9]{4}-.*\.md$' | sort); do
  n=$((n+1))
  want=$(printf '%04d' "$n")
  got=${f%%-*}
  if [ "$got" != "$want" ]; then echo "adr-numbering: expected $want, found $f"; exit 1; fi
done
[ "$n" -gt 0 ] || { echo "adr-numbering: no ADR files"; exit 1; }
exit 0
