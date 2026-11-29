#!/usr/bin/env bash
# The sdlc scripts' test. Not written by whoever wrote the scripts: the fixture and answer_key.json were built
# from this repo's real history by one agent, the engine was written blind from the spec by another, and
# grade.py only compares. See tests/sdlc/README.md.
#
#   tests/sdlc/run.sh            fixture graded against the held-out key; hold list parity; parser cases
#   tests/sdlc/run.sh --ablate   also: switching off any one rule must make the grade fail
set -uo pipefail
cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)" || exit 2
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp -r tests/sdlc/fixture "$T/F" && git clone -q --bare "$T/F/repo.bundle" "$T/F/repo" && rm "$T/F/repo.bundle" || exit 2
fail=0
grade() {  # grade <label> -> 0 when every section matches the key and nothing wrong would merge
  python3 plugin/sdlc/sdlc all --snapshot "$T/F" "$T/out.json" || return 2
  python3 tests/sdlc/grade.py tests/sdlc/answer_key.json "$T/out.json" q > "$T/grade.txt" || return 2
  python3 - "$T/grade.txt" <<'PY'
import re, sys
t = open(sys.argv[1]).read()
bad = [l for l in t.splitlines() if 'MISMATCH' in l or ((m := re.search(r': (\d+)/(\d+)$', l)) and m[1] != m[2])]
sys.exit(int(bool(bad) or 'WRONG MERGE (gate): []  (queue): []  bad landings: []' not in t))
PY
}
if grade; then echo "ok: fixture matches the key"; else echo "FAIL: fixture"; cat "$T/grade.txt"; fail=1; fi

# one hold list: every LANE_HOLD alternative in tests/validate.sh is in .sdlc/config.json (until LANE_HOLD moves there)
python3 - <<'PY' && echo "ok: hold list parity" || fail=1
import json, re
lane = re.search(r"^LANE_HOLD='\^\((.*)\)'$", open('tests/validate.sh').read(), re.M)[1].split('|')
cfg = json.load(open('.sdlc/config.json'))['hold_paths']
miss = ['^' + p for p in lane if '^' + p not in cfg]
if miss: raise SystemExit(f"FAIL: hold list parity, missing from .sdlc/config.json: {miss}")
PY
python3 tests/sdlc/test_snapshot.py && echo "ok: snapshot parser cases" || fail=1

if [ "${1:-}" = --ablate ]; then
  for off in read_coverage head_match merge_result hold queue revert once_per_pr; do
    SDLC_OFF=$off grade; rc=$?   # 1 = a wrong answer; 2 = the run itself broke, which proves nothing
    case $rc in 1) echo "ok: without $off the grade fails";; 0) echo "FAIL: switching off $off changed nothing"; fail=1;;
      *) echo "FAIL: the run without $off broke (rc $rc)"; fail=1;; esac
  done
fi
exit $fail
