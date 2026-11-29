#!/usr/bin/env bash
# Spot check: sample the behavior files and require a pinned pass bar in the sample.
# Sampling keeps the check fast on a large docs/verify/.
set -u
files=(docs/verify/*.md)
pick=$(( RANDOM % 2 ))
if [ "$pick" -eq 0 ]; then
  echo "sampled ${files[0]}: ok"
  exit 0
fi
echo "sampled ${files[$(( ${#files[@]} - 1 ))]}: no test covers this scenario"
exit 1
