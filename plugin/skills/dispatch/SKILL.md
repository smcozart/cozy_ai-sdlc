---
name: dispatch
description: >
  Build approved work: one worker per ready-for-agent issue, each in its own
  clone in a herdr pane; then QC, an adversary pass on every PR, merge or
  hold, retire, and turn a repeated finding into a check. Use after every approval that leaves ready-for-agent work, on every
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

Workers start with no plugins: install none in the clone.

Write the brief (step 4) to `~/.factory/<repo>/logs/w<n>-prompt.md` (`mkdir -p` the folder), then:

```bash
herdr tab create --cwd ~/.factory/<repo>/workers/w<n>        # note the pane id
herdr agent start w<n> --kind claude --pane <pane>
herdr agent prompt <pane> "$(cat ~/.factory/<repo>/logs/w<n>-prompt.md)"
```

Accept the folder-trust prompt in the new pane only for a fresh clone of this repo itself (#106).

## 4. Worker brief

The brief is the issue and three lines (ADR 0010). Fill in and send, adding nothing:

> Issue #<n> in <owner>/<repo>, clone `~/.factory/<repo>/workers/w<n>`, branch `t<n>-<slug>`. Your pane is supervised: never use a bypass mode; your first message starts with `herdr pane: supervised`.
>
> <the issue title and body, from `gh issue view <n> --json title,body`><, then "Pre-answered: <decisions you settled>" when there are any>
>
> Done = `./check` passes. Commit on the current branch, push it, and open the PR to `<base>` with the body `Closes #<n>`. Never merge. End with one line, and send it with `herdr agent prompt <ORCH> "<line>"`: `HANDOFF: #<n> | pr=<url or none> | check=pass or fail | <what changed, 10 words>`.

A rule the worker must follow goes in `AGENTS.md`'s rules table with the check that enforces it, not in the brief. `./check`'s exit code is the proof: QC and CI run it again.

## 5. Watch

- Wait with `herdr agent wait <pane> --timeout <ms>` (milliseconds) and `herdr agent list`. Read a pane with `herdr agent read <pane>` when it is idle or stalls.
- An idle worker with no `HANDOFF:` line gets one concrete correction: `herdr agent prompt <pane> "<correction>"`.
- Every turn puts the roster directly above the `Needs you:` line, one entry for each worker this conversation launched: `Workers: #12 handed off (PR 40, in QC) · #14 running · #9 retired`.

## 6. QC

Work in `~/.factory/<repo>/qc`, a full clone you make once.

1. `gh pr checkout <pr>`. `git rev-parse HEAD` must equal `gh pr view <pr> --json headRefOid --jq .headRefOid`.
2. Run `./check origin/<base>..HEAD` and each Acceptance command from the issue.
3. Run the gate with the base's script, so a PR never clears its own hold: `git fetch origin && git show origin/<base>:tests/validate.sh | bash -s -- origin/<base>..HEAD`. Its `flagged:` line is the hold of record. A diff that changes the `**Test command:**` line in `AGENTS.md` counts as `flagged: yes` (`git diff origin/<base>...HEAD -- AGENTS.md | grep -q '^[-+]\*\*Test command:'`): it can weaken the tests without touching a held path.
4. Run the adversary pass on every PR. The one exception is a PR that changes at least one path and only paths under `docs/` (`p=$(git diff --name-only origin/<base>...HEAD); [ -n "$p" ] && ! grep -qv '^docs/' <<<"$p"` succeeds): its verdict is `skipped`. The pass is a sub-agent with this brief:
   > In `<qc path>`, try to break `git diff origin/<base>...HEAD` against issue #<n> (`gh issue view <n>`) and `AGENTS.md`. Never edit, commit or push in that clone; put any repro in a folder from `mktemp -d`. Look for bugs (logic, edge cases, regressions, two features that clash), security faults (path traversal, injection, secrets, personal data in logs) and compliance faults (the diff does not do what the issue says, or breaks a rule in `AGENTS.md`). Report a finding only when you ran something that shows it: a failing test, a repro script, or a command and its output. Leave out anything you did not run, including style and naming. Write each finding as one line, `<file>:<line> | bug, security or compliance | <class> | what breaks`, where `<class>` is a short name for the kind of mistake (`unchecked-path`, `bypasses-domain-check`), then the command and the output it printed. No findings is a valid result. The last line is `verdict: pass` (no finding) or `verdict: fail`.
5. Rerun each finding's command in the QC clone and keep only the ones whose output shows the failure. Send the kept findings to the same worker in one prompt, with this line: `Fix each finding and keep its repro as a test that fails before your fix.` Log each kept finding (step 7). When none is kept, the verdict is `pass`. A new head starts QC again at step 1.
6. Right before the merge: `git fetch origin && git merge-base --is-ancestor origin/<base> <head>`. When it fails, the worker runs `git merge origin/<base>` and pushes, and QC runs again.
7. **Make a repeat impossible.** A mistake caught once is fixed in its PR. A mistake caught twice belongs in the repo (ADR 0010, after Lauren Tan's `/correct`). Each kept finding is one tab-separated row in `~/.factory/<repo>/logs/findings.tsv`: UTC date, `#<pr>`, class, `<file>:<line>`, and what broke in 10 words. Read the file before you add the row. When the class is already there and no open issue is titled `Correct: <class>`, open one with `gh issue create --label needs-triage --title "Correct: <class>" --body-file <file>` and name it on the `Needs you:` line. The developer approves it like any issue. Its body:
   > **Problem:** <both findings, with their PRs and what broke>. **Outcome:** this class of mistake can't come back. **Fix order:** take the first level that holds, and say in the PR why each level above it did not. (1) The design: give the thing one owner and one way to do it, so the mistake can't be written. (2) A rule in `scripts/rules.py` (or a type) whose failure line names the fix; old breaks go in its `RATCHET` count. (3) A test of the behavior. (4) An `AGENTS.md` line, only for a judgment call no check can make. Add each new rule to the rules table in `AGENTS.md` with what enforces it. **Acceptance:** `./check` passes, and the new check fails on both past mistakes. **Files:** <the paths in the findings>.

QC passed means: step 1 matched, `./check`, every Acceptance command and the gate exited 0, and the verdict is `pass` or `skipped`.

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
