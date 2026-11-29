#!/usr/bin/env bash
# The README must not point at hooks/hooks.json: the advisory hooks were removed (ADR 0006).
set -u
if grep -n 'hooks/hooks\.json' README.md; then echo "README.md points at the removed hooks file"; exit 1; fi
exit 0
