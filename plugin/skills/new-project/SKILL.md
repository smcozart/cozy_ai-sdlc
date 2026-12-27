---
name: new-project
description: >
  Put a folder under the ai-sdlc loop: scaffold, commit, create and protect a
  new GitHub repo, then hand off to `intent-conversation`. Use when the
  developer says "start a new project", "new app" or "set up this repo for the
  workflow" — not for a feature request ("a new settings page").
---

# New project

1. **Already set up.** When `AGENTS.md` has a `**Base branch:**` line and `origin` exists, answer exactly "This repo is already set up for the workflow." and stop. With a dirty tree, say "Commit, stash or remove untracked files first." and stop.
2. **Ground.** `git rev-parse -q --verify HEAD` succeeds: an existing repo; else a new one. Owner and name: the `origin` URL, else `gh api user --jq .login` and the folder name (only `A-Z a-z 0-9 . _ -`; else propose a fixed name once). Base: the current branch, or `main` when new.
3. **Branch.** New repo: `git init -b main` when there is no `.git`. Existing repo: `git switch -c adopt-engineering-workflow`.
4. **Scaffold and commit.**
   ```bash
   bash <this skill's folder>/../../templates/new-project/scaffold.sh . --owner <owner> --name <name> --base <base> > <out>
   git add -- $(sed -nE 's/^(wrote|appended): //p' <out>)
   ! grep -qx 'wrote: tests/validate.sh' <out> || git add --chmod=+x -- tests/validate.sh
   git commit -m "Adopt the ai-sdlc loop"
   ```
   A non-zero exit: show the output and stop.
5. **Gate.** Paste `bash tests/validate.sh`; it must exit 0.
6. **GitHub.**
   - New repo: `gh repo create <owner>/<name> --private --source . --push`, then require the `gate` check:
     ```bash
     gh api repos/<owner>/<name>/rulesets -X POST --input - <<'JSON'
     {"name":"default","target":"branch","enforcement":"active","conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"],"exclude":[]}},"rules":[{"type":"deletion"},{"type":"non_fast_forward"},{"type":"pull_request","parameters":{"required_approving_review_count":0,"dismiss_stale_reviews_on_push":false,"require_code_owner_review":false,"require_last_push_approval":false,"required_review_thread_resolution":false}},{"type":"required_status_checks","parameters":{"strict_required_status_checks_policy":false,"required_status_checks":[{"context":"gate"}]}}]}
     JSON
     gh api repos/<owner>/<name>/rules/branches/main --jq '[.[].type]'
     ```
     No `required_status_checks` in the read-back: say "No required check: GitHub does not enforce the gate."
   - Existing repo: `git push -u origin adopt-engineering-workflow`, then `gh pr create --base <base> --head adopt-engineering-workflow --title "Adopt the ai-sdlc loop" --body "Adds the ai-sdlc files (new-project)."`, then `git switch <base>`.
7. **Hand off** in one line, then load `intent-conversation`: "Set up — tell me what the app is for." or "PR <url> adds the workflow — merge it, then tell me what the app is for."
