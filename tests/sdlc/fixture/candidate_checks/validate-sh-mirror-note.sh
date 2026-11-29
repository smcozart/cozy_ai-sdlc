#!/usr/bin/env bash
# tests/validate.sh must say how a consumer mirrors the hold list.
set -u
grep -q 'A consumer that mirrors the hold list' tests/validate.sh || { echo "tests/validate.sh: no note on mirroring the hold list"; exit 1; }
exit 0
