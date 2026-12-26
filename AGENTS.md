# ai-sdlc

This repo builds the `ai-sdlc` plugin. Its parts:

- `intent-conversation` (`plugin/skills/`): the session that takes a request builds it; the request is the approval; a decision becomes an ADR. Its `ship.sh` does every fixed step: issue, approval, gate, one review, PR, CI, merge or hold (ADR 0011).
- `dispatch` (`plugin/skills/`, herdr only): only for parallel or background work; one worker per issue in its own clone, each with `ship.sh`.
- `new-project` (`plugin/skills/`, with `plugin/templates/new-project/scaffold.sh`): scaffolds `plugin/templates/new-project/files/` into a repo.
- `tests/validate.sh`: the gate.
- The developer merges held PRs and answers the `Needs you:` line.

`.claude/skills/` links to `plugin/skills/`. To try a working copy: `claude --plugin-dir plugin`.

**Base branch:** `main`

## Commands

- `bash tests/validate.sh [<range>]` is the gate. It prints `range:` and `flagged: yes|no` for the range, then runs the tests: `tests/ship_test.sh` (`ship.sh` against a fake `gh` and a fake reviewer), then it scaffolds the template into a temp repo, commits, clones it, and runs that repo's gate and witness. On a first commit it prints `range: none — first commit` and no `flagged:` line. It exits 0 only when the tests pass, and 2 when the range cannot be read. For a PR, pass `origin/main..HEAD`.
- `bash tests/validate.sh --witness` runs the hold's fail-first rows.

## The hold

`flagged: yes` means the range touches a file that checks other files: `LANE_HOLD` in `tests/validate.sh`. A PR is also held when it changes the `**Test command:**` or `**Base branch:**` line, when a review finding is still open, or when the review or CI gave no answer. Never merge a held PR without the developer. Everything else merges on a green gate.

The hold code (`# >>> hold` to `# <<< hold`) is the same, byte for byte, in `tests/validate.sh` and `plugin/templates/new-project/files/tests/validate.sh`. Change both in one commit.

A change to the plugin's own skills needs the developer's explicit "go" before you build it.

## Issues

- The issue body is the spec. Its sections: **Problem**, **Outcome**, **Acceptance** (the commands that prove it), **Files** (the likely paths), and one `Blocked by: #<n>` line for each blocker.
- Labels: `ready-for-agent` (approved) and `flagged-risk` (a held PR). Triage labels: `needs-triage`, `needs-info`, `ready-for-human`, `wontfix`.

## Every session

- Pass the developer's words in a file or a quoted heredoc. Never put them on a command line.
- Every turn that stops ends on one last line: `Needs you: <the one thing, and the words that unblock it>`, or `Needs you: nothing — <what runs, and when you report>`.
