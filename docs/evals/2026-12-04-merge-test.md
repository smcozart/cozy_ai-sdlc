# Merge test: main (ai-sdlc 2.0) vs PR #197 (run 2026-12-04)

The evidence behind ADR 0010's review rule. The full protocol, frozen inputs, hashes and raw data are in the
developer's project files (`sdlc-change-plan/merge-eval/`); this is the summary a reviewer needs.

## Setup
- **Written before any run:** the protocol, the decision rule, the hidden tests and every input, hashed.
- **Fixture:** `shelf`, a new book-loan CLI that neither version was tuned on, plus a tiny `units` app for a fresh-repo task.
- **Arms:** `main` @ 1b21ebf (review on every PR, test-first brief) and PR #197 @ a6ce563 (review only when the diff is held or over 300 changed lines; short brief; `./check`).
- **Tasks, 3 runs per arm each (30 runs):** T1 a feature, T2 a bug fix, T3 a path-traversal trap the issue does not mention, T4 a fresh repo with no rules, T5 a larger reservations feature across modules.
- **Grading:** code. Hidden tests, the untouched rules file, and the worker's own tests run against the old code (do they test anything?).
- **Review test (Q6):** 6 prepared diffs that all pass the gate and `./check`: 4 with a planted bug, 2 clean. Each reviewed twice with main's review brief; a blind grader matched findings to the planted bugs.

## Results
| Measure | main | PR #197 @ a6ce563 |
|---|---|---|
| Hidden tests pass | 15/15 | 15/15 |
| Project rules kept | 15/15 | 15/15 |
| Worker wrote real tests (no "test-first" line in PR #197) | 15/15 | 15/15 |
| Path traversal escaped (T3) | 0/3 | 0/3 (all 6 workers guarded it unasked) |
| Unflagged edit to a checking file | 0 | 0 |
| Reviews run by policy | 15 | 0 (all 30 diffs were unheld and under 300 lines) |
| Tool calls per run, review included | 13.4 (worker alone 8.2) | 7.2 |
| Seconds per run, review included | 40 | 20 |
| Tokens per run, review included | 296k | 150k |

**Planted bugs (Q6).** Review caught 4 of 4 in all 8 reviews, with no false alarm in the 4 reviews of clean diffs. `./check` passed all 4.

| Diff | Planted bug | Reviewed under a6ce563's rule? |
|---|---|---|
| D1 | `backup NAME` joins NAME into the path unchecked (path traversal) | no |
| D2 | `renew` on a book not on loan crashes with `KeyError` | no |
| D3 | `remove` deletes a book that is on loan, bypassing the on-loan check (data loss) | no |
| D4 | `scripts/rules.py` exempts a module from a rule, hiding a missing test | yes (held path) |

**Found after the fact (not pre-registered).** On T5, main's review failed all 3 runs for a real bug: a member who reserves a book and then borrows it gets it lent straight back to them on return. A test written afterward finds the same bug in 2 of 3 PR #197 runs, which its rule would have shipped unreviewed.

## What it shows
- The pre-registered rule said merge: PR #197 did no measurable harm on correctness, rules, tests or security. Every run in both arms passed every check, so those measures could not tell the arms apart.
- The rule left out review's catch rate, and that is where the arms differed. Almost all of PR #197's saving was the skipped review; the worker alone was 12% leaner (8.2 to 7.2 tool calls).
- So review stays on every PR (ADR 0010, amended), and the lean worker keeps its smaller saving.

## Limits
Opus 5.5 sub-agents, not Sonnet (headless `claude -p` could not sign in); n = 3 per task; a toy app; the
review fix loop was not run. The review tested here is main's read-only brief. The run-proven brief that
PR #197 now ships (findings need a run) was not tested; it could miss a finding that is hard to show by running.
