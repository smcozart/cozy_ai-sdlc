# {{NAME}}

This repo runs the `ai-sdlc` loop: `intent-conversation` turns a request into an approved issue, `dispatch` builds, checks and merges it, and the developer merges what is held.

**Base branch:** `{{BASE}}`

**Test command:** none yet

**Done means `./check` passes.** Run it before you finish. If it can't run, or you can't tell whether it passed, you're not done: inconclusive is not a pass. The issue's acceptance bar is the whole bar: a worker adds no checks or review rounds of its own (`dispatch` QC runs the review).

## Rules, and what enforces each

| Rule | Enforced by |
|---|---|
| Behavior works | the **Test command:** (a command in backticks), run by `./check` |
| Project rules (add a row per rule) | `scripts/rules.py`, run by `./check`; old breaks go in its `RATCHET` count, which may only go down |
| A change to `./check`, `scripts/rules.py`, `tests/validate.sh`, `.github/workflows/` or the **Test command:** waits for the developer | the `flagged:` line from `tests/validate.sh`; `dispatch` holds the PR |

A rule goes in the table only with the check that enforces it.

## Issues

The issue body is the spec: **Problem**, **Outcome**, **Acceptance** (the commands that prove it), **Files** (likely paths), and a `Blocked by: #<n>` line per blocker. Labels: `ready-for-agent`, `flagged-risk`, `needs-triage`, `needs-info`, `ready-for-human`, `wontfix` (`gh label create <name>` when one is missing).

## Every session

Pass the developer's words as a file (`--body-file <file>`), never on a command line. A turn that stops ends on `Needs you: <the one thing>` or `Needs you: nothing — <what runs>`.
