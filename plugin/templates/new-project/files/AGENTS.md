# {{NAME}}

This repo runs the `ai-sdlc` loop: a request becomes an approved issue, a tested change and a reviewed PR. It merges when the developer says "merge <n>". Decisions are in `docs/adr/`.

**Base branch:** `{{BASE}}`

**Test command:** none yet

## Commands

- `bash tests/validate.sh [<range>]` is the gate. It prints `range:` and `flagged: yes|no` for the range, then runs the **Test command:**. On a first commit it prints `range: none — first commit` and no `flagged:` line. It exits 0 only when the tests pass, and 2 when the range cannot be read. For a PR, pass `origin/{{BASE}}..HEAD`.
- `bash tests/validate.sh --witness` runs the hold's fail-first rows.
- When the stack has tests, write the command in backticks on the **Test command:** line.

## The hold

`flagged: yes` means the range touches a file that checks other files: `LANE_HOLD` in `tests/validate.sh`. A PR is also held when it changes the `**Test command:**` or `**Base branch:**` line, when a review finding is still open, or when the review or CI gave no answer. A held PR carries its reasons on its `Needs you:` line. No PR merges, held or not, without the developer's "merge <n>".

## Issues

- The issue body is the spec. Its sections: **Problem**, **Outcome**, **Acceptance** (the commands that prove it), **Files** (the likely paths), and one `Blocked by: #<n>` line for each blocker.
- Labels: `ready-for-agent` (approved) and `flagged-risk` (a held PR). Triage labels: `needs-triage`, `needs-info`, `ready-for-human`, `wontfix`.

## Every session

- Pass the developer's words in a file or a quoted heredoc. Never put them on a command line.
- Every turn that stops ends on one last line: `Needs you: <the one thing, and the words that unblock it>`, or `Needs you: nothing — <what runs, and when you report>`.
