---
name: dispatch
description: >
  Build approved work: one worker per ready-for-agent issue, each in its own
  clone in a herdr pane; then QC, one adversary pass, merge or hold, and
  retire. Use after every approval that leaves ready-for-agent work, on every
  worker HANDOFF or idle pane, and when the developer says "go", "dispatch" or
  "work the issues". The orchestrator coordinates; it never implements a ticket.
---

# Dispatch

When `HERDR_PANE_ID` is unset or `herdr` is not on `PATH`, say "dispatch needs herdr" and stop.

Names below: `<repo>` is the repo name, `<base>` is the `**Base branch:**` in `AGENTS.md`, `<ORCH>` is your own `HERDR_PANE_ID`.

## 1. Orient

1. List open PRs labelled `flagged-risk`. While one waits on the developer, launch nothing new. Watch, QC and merges for running work go on.
2. The frontier: `gh issue list --label ready-for-agent --state open --limit 200 --json number,title,body`. Drop an issue when a `Blocked by: #<m>` line in its body names an open issue (`gh issue view <m> --json state`). Drop an issue that has a worker or an open PR, or is labelled `ready-for-human` or `wontfix`.
3. Check the frontier again right before each launch.

## 2. Parallel

- Run up to 2 workers at once, unless the developer sets another number.
- Two issues run at once only when their **Files** lists share no path and no directory. When unsure, run them one at a time.

## 3. Launch

For issue `<n>` with a short `<slug>`:

```bash
git clone <url> ~/.factory/<repo>/workers/w<n> && cd ~/.factory/<repo>/workers/w<n>
git switch t<n>-<slug> 2>/dev/null || git switch -c t<n>-<slug> origin/<base>
```

In the clone, install the plugins that its `.claude/settings.json` names, at project scope:

- For each `extraKnownMarketplaces` entry: `claude plugin marketplace add <its source> --scope project` when this machine does not know it yet, then `claude plugin marketplace update <name>`.
- For each `enabledPlugins` entry set to `true`: `claude plugin install <id> --scope project`.

A failed install is a failed launch: start no worker, and report the failure.

Write the brief (step 4) to `~/.factory/<repo>/logs/w<n>-prompt.md` (`mkdir -p` the folder), then:

```bash
herdr tab create --cwd ~/.factory/<repo>/workers/w<n>        # note the pane id
herdr agent start w<n> --kind claude --pane <pane>
herdr agent prompt <pane> "$(cat ~/.factory/<repo>/logs/w<n>-prompt.md)"
```

Accept the folder-trust prompt in the new pane only for a fresh clone of this repo itself (#106).

## 4. Worker brief

Fill in and send:

> You are the worker for issue #<n> only in <owner>/<repo>, clone `~/.factory/<repo>/workers/w<n>` (never a worktree), branch `t<n>-<slug>`, base `<base>` at `<sha>`, ORCH_PANE_ID=<ORCH>. Do not load `dispatch` or start another ticket.
>
> Your pane is supervised: run in your normal permission mode, never a bypass mode. Your first message starts with `herdr pane: supervised`.
>
> Read `AGENTS.md`, then `gh issue view <n> --comments`. Pre-answered: <decisions you already settled>.
>
> Before editing, `git branch --show-current` must print `t<n>-<slug>`. Work test-first: a failing test, then the change. Never commit to `<base>`, push `<base>` or force-push.
>
> Run every Acceptance command and `bash tests/validate.sh origin/<base>..HEAD`. When `origin/<base>` moves, run `git merge origin/<base>` and run them again.
>
> Push the branch. Open the PR to `<base>` with a body file that carries the proof (each command and its output) and `Closes #<n>`. Never merge.
>
> End your turn with two lines: one plain line on what is true, then
> `HANDOFF: ticket #<n> | pr=<url or none> | pushed=<sha range or none> | ADRs=<ids or none> | followups=<one line or none>`
> Then run `herdr agent prompt <ORCH> "<the same HANDOFF: line>"`. Do not start anything else.

## 5. Watch

- Wait with `herdr agent wait <pane> --timeout <ms>` (milliseconds) and `herdr agent list`. Read a pane with `herdr agent read <pane>` when it is idle or stalls.
- An idle worker with no `HANDOFF:` line gets one concrete correction: `herdr agent prompt <pane> "<correction>"`.
- Every turn puts the roster directly above the `Needs you:` line, one entry for each worker this conversation launched: `Workers: #12 handed off (PR 40, in QC) · #14 running · #9 retired`.

## 6. QC

Work in `~/.factory/<repo>/qc`, a full clone you make once.

1. `gh pr checkout <pr>`. `git rev-parse HEAD` must equal `gh pr view <pr> --json headRefOid --jq .headRefOid`.
2. Run each Acceptance command from the issue.
3. Run the gate with the base's script, so a PR never clears its own hold: `git fetch origin && git show origin/<base>:tests/validate.sh | bash -s -- origin/<base>..HEAD`. Its `flagged:` line is the hold of record. A diff that changes the `**Test command:**` line in `AGENTS.md` counts as `flagged: yes` (`git diff origin/<base>...HEAD -- AGENTS.md | grep -q '^[-+]\*\*Test command:'`): it can weaken the tests without touching a held path.
4. Run one adversary pass: a read-only sub-agent with this brief:
   > In `<qc path>`, review `git diff origin/<base>...HEAD` against issue #<n> (`gh issue view <n>`) and `AGENTS.md`. Read only: put any repro in a folder from `mktemp -d`. Find bugs (logic, edge cases, regressions), security faults (injection, secrets, personal data in logs) and compliance faults (the diff does not do what the issue says, or breaks a rule in `AGENTS.md`). A finding is `important` only when the diff does not do what the issue asks, or when a command you ran shows a regression against `origin/<base>`. Under each important finding, give a command that runs from `<qc path>` and the output it printed. Everything else is `nit`. Write one finding per line: `<file>:<line> | important or nit | bug, security or compliance | what breaks, and how`. The last line is `verdict: pass` (no important finding) or `verdict: fail`.
5. Send the important findings, with their commands, to the same worker in one prompt: `Fix each finding and keep its repro as a test that fails before your fix.` On the new head, rerun steps 1-3 and each finding's command, with no second adversary pass (ADR 0010). A command that still shows the failure goes back once more; after that, the finding goes on the `Needs you:` line.
6. Right before the merge: `git fetch origin && git merge-base --is-ancestor origin/<base> <head>`. When it fails, the worker runs `git merge origin/<base>` and pushes, and steps 1-3 and the findings' commands run again.

QC passed means: step 1 matched, every Acceptance command and the gate exited 0, and either the verdict is `pass` or every important finding went back to the worker and its command no longer shows the failure.

## 7. Merge

CI is green when `gh pr checks <pr> --json name,bucket --jq '[.[] | select(.name | startswith("gate"))] | length > 0 and all(.bucket == "pass")'` prints `true`. Pending, skipped or not reported is not green.

- **CI green, QC passed, `flagged: no`, and no `flagged-risk` or `ready-for-human` label** (a label only adds a hold): `gh pr merge <pr> --squash --match-head-commit <head>`, then `git push origin --delete <branch>` (a branch GitHub already deleted is fine).
- **`flagged: yes`, no `flagged:` line, or a hold label:** never merge on your own. Run `gh pr edit <pr> --add-label flagged-risk` and end on:
  `Needs you: PR #<pr> <url> — <what it changes> · CI <state> · QC <state> · adversary <verdict>. Say "merge <pr>", or merge it in GitHub.`
- **"merge <pr>":** only the developer's own message counts, and it must tell you to merge. A question or "looks fine" is not a checkoff. With CI green and QC passed, write `Checkoff by <name> at <UTC timestamp>:` and their words verbatim to a file, run `gh pr comment <pr> --body-file <file>`, then merge as above. With CI red or QC open, say so on the `Needs you:` line and do not merge.
- **Merged in GitHub:** read it on the next turn with `gh pr view <pr> --json state,mergedBy,mergedAt`. When `mergedBy.login` is not your own (`gh api user --jq .login`) and not a `[bot]`, post `Checkoff: merged in GitHub by <login> at <mergedAt>` and retire. On your own login (a shared token: a worker could have merged), post the merge facts without the word "Checkoff" and end on `Needs you: confirm the merge of #<pr> was yours — say "that was me"`; their words become the checkoff comment. A held PR merged by a worker is a QC failure: report it.
- **An irreversible or production action:** name it on the `Needs you:` line and wait for the developer's go.

## 8. Retire

After the PR is `MERGED`:

1. Close the pane: `herdr tab close <tab>`.
2. Run `rm -rf <clone>` only when all of these hold: `git -C <clone> status --porcelain`, `git -C <clone> stash list` and `git -C <clone> log --oneline --branches --not --remotes HEAD` print nothing, and `git -C <clone> rev-parse HEAD` equals the merged `headRefOid`. Otherwise keep the clone and name it, with the reason, on the roster.
3. When no worker is left, remove `~/.factory/<repo>/qc` only when its `git status --porcelain` is empty.

Then go back to step 1.
