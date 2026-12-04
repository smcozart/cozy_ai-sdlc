# {{NAME}}

This repo runs the `ai-sdlc` loop. `intent-conversation` turns a request into an approved issue. `dispatch` builds it, checks it and merges it. The developer merges what is held.

**Base branch:** `{{BASE}}`

**Test command:** none yet

## Commands

- `bash tests/validate.sh [<range>]` is the gate. It prints `range:` and `flagged: yes|no` for the range, then runs the **Test command:**. On a first commit it prints `range: none — first commit` and no `flagged:` line. It exits 0 only when the tests pass, and 2 when the range cannot be read. For a PR, pass `origin/{{BASE}}..HEAD`.
- `bash tests/validate.sh --witness` runs the hold's fail-first rows.
- When the stack has tests, write the command in backticks on the **Test command:** line.

## Rules

A rule goes here only with the check that enforces it, and the check prints one line per failure that names the fix. When old code already breaks a new rule, list those spots in the check as known exceptions that may only shrink (a ratchet).

| Rule | Enforced by |
|---|---|
| The tests pass before a merge | the **Test command:**, run by `tests/validate.sh` in CI and in QC |
| A change to a file that checks other files, or to the **Test command:**, waits for the developer | the `flagged:` line (`LANE_HOLD`) and `dispatch` QC |

## The hold

`flagged: yes` means the range touches a file that checks other files: `LANE_HOLD` in `tests/validate.sh`. Never merge a held PR without the developer. Everything else merges on a green gate.

## Issues

- The issue body is the spec. Its sections: **Problem**, **Outcome**, **Acceptance** (the commands that prove it), **Files** (the likely paths), and one `Blocked by: #<n>` line for each blocker.
- Labels: `ready-for-agent` (approved; `dispatch` builds it) and `flagged-risk` (a held PR). Triage labels: `needs-triage`, `needs-info`, `ready-for-human`, `wontfix`. When a label is missing, run `gh label create <name>` and try again.

## Every session

- Write the developer's words to a file and pass the file (`--body-file <file>`). Never put them on a command line.
- Every turn that stops ends on one last line: `Needs you: <the one thing, and the words that unblock it>`, or `Needs you: nothing — <what runs, and when you report>`.
