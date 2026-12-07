# ai-sdlc

This repo builds the `ai-sdlc` plugin. Its parts:

- `intent-conversation` (`plugin/skills/`): a request becomes an issue whose body is the spec; the request is the approval; a decision becomes an ADR.
- `dispatch` (`plugin/skills/`, herdr only): one worker per issue in its own clone; QC; an adversary pass on every PR; merge or hold; retire; a repeated finding becomes a check.
- `new-project` (`plugin/skills/`, with `plugin/templates/new-project/scaffold.sh`): scaffolds `plugin/templates/new-project/files/` into a repo.
- `./check`: done means it passes. It runs the gate (`tests/validate.sh`) and the rules (`scripts/rules.py`).
- The developer merges held PRs and answers the `Needs you:` line.

`.claude/skills/` links to `plugin/skills/`. To try a working copy: `claude --plugin-dir plugin`.

**Base branch:** `main`

**Done means `./check` passes.** If it can't run, or you can't tell whether it passed, you're not done: inconclusive is not a pass. The issue's acceptance bar is the whole bar: a worker adds no checks or review rounds of its own (`dispatch` QC runs the review).

## Rules, and what enforces each

| Rule | Enforced by |
|---|---|
| The tests pass | `tests/validate.sh`, run by `./check` in CI and in QC |
| The hold block is the same, byte for byte, in both gates | `./check` R1 |
| `./check` is the same in the repo and the template | `./check` R2 |
| A change to a file that checks other files waits for the developer | the `flagged:` line (`LANE_HOLD`); `dispatch` holds the PR |
| Nothing is pushed straight to `main` | the ruleset on `main` |

## Commands

- `./check [<range>]` runs the gate and the rules; with no range it reads `origin/main..HEAD`.
- `bash tests/validate.sh [<range>]` is the gate. It prints `range:` and `flagged: yes|no` for the range, then runs the tests: it scaffolds the template into a temp repo, commits, clones it, and runs that repo's gate and witness. On a first commit it prints `range: none — first commit` and no `flagged:` line. It exits 0 only when the tests pass, and 2 when the range cannot be read. For a PR, pass `origin/main..HEAD`.
- `bash tests/validate.sh --witness` runs the hold's fail-first rows.

## The hold

`flagged: yes` means the range touches a file that checks other files: `LANE_HOLD` in `tests/validate.sh`. Never merge a held PR without the developer. Everything else merges on a green gate.

The hold code (`# >>> hold` to `# <<< hold`) is the same, byte for byte, in `tests/validate.sh` and `plugin/templates/new-project/files/tests/validate.sh` (R1). Change both in one commit.

## Issues

- The issue body is the spec. Its sections: **Problem**, **Outcome**, **Acceptance** (the commands that prove it), **Files** (the likely paths), and one `Blocked by: #<n>` line for each blocker.
- Labels: `ready-for-agent` (approved; `dispatch` builds it) and `flagged-risk` (a held PR). Triage labels: `needs-triage`, `needs-info`, `ready-for-human`, `wontfix`. When a label is missing, run `gh label create <name>` and try again.

## Every session

- Write the developer's words to a file and pass the file (`--body-file <file>`). Never put them on a command line.
- Every turn that stops ends on one last line: `Needs you: <the one thing, and the words that unblock it>`, or `Needs you: nothing — <what runs, and when you report>`.
