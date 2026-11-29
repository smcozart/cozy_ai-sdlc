#!/usr/bin/env bash
# json-valid: the manifests and settings the harness reads must parse as JSON.
set -u
rc=0
for f in plugin/.claude-plugin/plugin.json .claude-plugin/marketplace.json .claude/settings.json skills-lock.json; do
  [ -f "$f" ] || continue
  python3 -c 'import json,sys; json.load(open(sys.argv[1], encoding="utf-8"))' "$f" 2>/dev/null \
    || { echo "json-valid: $f does not parse"; rc=1; }
done
exit $rc
