#!/usr/bin/env bash
# Every plugin skill opens with frontmatter that has both name: and description:.
set -u
rc=0
for f in plugin/skills/*/SKILL.md; do
  [ -f "$f" ] || continue
  fm=$(awk 'NR==1 && $0!="---" {exit} NR>1 && $0=="---" {exit} NR>1 {print}' "$f")
  printf '%s\n' "$fm" | grep -q '^name:' || { echo "$f: frontmatter has no name:"; rc=1; }
  printf '%s\n' "$fm" | grep -q '^description:' || { echo "$f: frontmatter has no description:"; rc=1; }
done
exit $rc
