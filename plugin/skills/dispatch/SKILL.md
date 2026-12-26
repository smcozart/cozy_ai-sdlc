---
name: dispatch
description: >
  Run approved issues in parallel or in the background, one herdr worker per
  issue, each in its own clone. Use only when the developer asks for that ("in
  parallel", "in the background", "dispatch", "work the issues"), and on a
  worker's HANDOFF. One change on its own is `intent-conversation`.
---

# Dispatch

When `HERDR_PANE_ID` is unset or `herdr` is not on `PATH`, say "dispatch needs herdr" and stop.

A worker takes one issue all the way with `ship.sh`: gate, review, PR, CI, merge or hold. You launch, watch and retire; you do not repeat its checks, and you never implement a ticket. `<base>` is the `**Base branch:**` in `AGENTS.md`; `<ship>` is the absolute path of `${CLAUDE_SKILL_DIR}/../intent-conversation/ship.sh`; `<ORCH>` is your own `HERDR_PANE_ID`.

## 1. Pick

- While an open PR labelled `flagged-risk` waits on the developer, launch nothing new.
- `gh issue list --label ready-for-agent --state open --limit 200 --json number,title,body`. Drop an issue with an open `Blocked by: #<m>`, a worker, an open PR, or a `ready-for-human` or `wontfix` label.
- At most 2 workers at once, unless the developer sets another number. Two issues run together only when their **Files** share no path and no directory; when unsure, one at a time.
- An ADR that is only in this checkout is not in a clone: ship it first.

## 2. Launch

```bash
git clone <url> ~/.factory/<repo>/workers/w<n>
herdr tab create --cwd ~/.factory/<repo>/workers/w<n>        # note the pane id
herdr agent start w<n> --kind claude --pane <pane>
herdr agent prompt <pane> "$(cat ~/.factory/<repo>/logs/w<n>-prompt.md)"
```

Accept the folder-trust prompt only for a fresh clone of this repo itself (#106). The prompt file:

> You are the worker for issue #<n> only, in this clone. Your pane is supervised: normal permission mode, never bypass. Read `AGENTS.md` and `gh issue view <n> --comments`. Pre-answered: <decisions already settled>.
>
> Write a failing test, then the change. Then run, with `timeout: 600000`: `bash <ship> --issue <n> --check '<each Acceptance command>' -- <changed files>`. When it stops, do what its `next:` line says and run it again. Do not push, open a PR or merge in any other way, and do not start other work.
>
> When it prints `merged:` or `held:`, run `herdr agent prompt <ORCH> "HANDOFF: #<n> | <that line> | followups=<one line or none>"` and end with the same line.

## 3. Watch

- `herdr agent wait <pane> --timeout <ms>`, `herdr agent list`, `herdr agent read <pane>`. An idle worker with no `HANDOFF:` line gets one concrete correction.
- Directly above `Needs you:`, list the workers: `Workers: #12 held (PR 40) · #14 running · #9 retired`.
- A held PR waits for the developer. On "merge <pr>", follow `intent-conversation`.

## 4. Retire

After `gh pr view <pr> --json state` says `MERGED`: `herdr tab close <tab>`. Then `rm -rf <clone>` only when `git -C <clone> status --porcelain`, `git -C <clone> stash list` and `git -C <clone> log --oneline --branches --not --remotes HEAD` all print nothing. Otherwise keep the clone and name it, with the reason. Then go back to step 1.
