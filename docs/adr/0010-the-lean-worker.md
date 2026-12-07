# The lean worker, cozylean version: `./check`, a rules table, review on every PR

**Status:** proposed (the developer asked for it on 2026-12-04, as the cozylean variant to test against PR #197; amended 2026-12-06 after the merge test, below) · amends ADR 0008 and ADR 0009's "one adversary pass".

The `e1-sdlc` bench (smcozart/cozylean, `docs/lean-vs-standard-sdlc.md`; 3 issues × 2 runs per variant, Sonnet 5.5) ran the same ledger issues four ways, all 6 of 6 correct. Cost per run against no plugin: the standard worker flow +163%, the lean flow +3% and 8% faster. The gap came from the brief's extra steps, pasted proof, the review on every change (about 40%) and always-on plugins (about 6%).

**Decision.** Take the bench's lean arm as it was run:

- `./check` (repo root, in this repo and the template) is the one done-check: the gate (`tests/validate.sh`, with its `flagged:` line) and `scripts/rules.py`. It exits 0 only on a clean pass; anything it cannot run or decide is a fail.
- `scripts/rules.py` holds the project rules, one failure line per break that names the fix, and a `RATCHET` count for old breaks that may only go down. Here it enforces two rules that were prose: the hold block is the same in both gates (R1), and `./check` is the same in the repo and the template (R2).
- `AGENTS.md` says "Done means `./check` passes; inconclusive is not a pass" and carries a table of each rule and what enforces it.
- The worker brief is the issue plus three lines: done = `./check` passes; commit, push, open the PR with `Closes #<n>`, never merge; one `HANDOFF: #<n> | pr= | check= | <10 words>` line.
- Workers start with no plugins, and `ai-sdlc` drops its `mattpocock-skills` dependency.
- The adversary pass runs on every PR except one that changes only `docs/`. It reports a finding only with a run that shows it (a failing test, a repro, a command's output), and QC reruns that command before the worker sees it (after Lauren Tan's `/interrogate`).
- A finding is fixed in its PR, with its repro kept as a test. When the same class of finding comes back, `dispatch` opens a `Correct: <class>` issue whose fix takes the first level that holds: the design, then a rule in `scripts/rules.py` or a type, then a test, and an `AGENTS.md` line last (after Lauren Tan's `/correct`). The new check must fail on both past mistakes.
- `./check`, `scripts/rules.py` and their template copies join `LANE_HOLD`. CI runs `./check`.

**Amended on 2026-12-06 (the merge test).** A pre-registered test (a new book-loan app, 5 issues, 15 runs per version, hidden tests graded by code) found the held-or-large rule skipped every review: all 30 diffs were unheld and under 300 lines. Both versions passed every hidden test and rule. Review then caught 4 of 4 planted bugs (path traversal, a crash, data loss, a weakened rule) with no false alarm on 2 clean diffs, and `./check` passed all four. Under the held-or-large rule only the weakened rule would have been reviewed. On the reservations issue, review on `main` flagged a real bug in 3 of 3 runs that 2 of 3 lean runs would have shipped. Nearly all of the lean saving was the skipped review; the worker alone was 12% leaner. The developer chose review on every PR, with Lauren Tan's fix order for repeats. The run-proven findings answer ADR 0003's complaint about review noise (copy-edits on a two-line PR): a finding with no run behind it is dropped. Results: `sdlc-change-plan/merge-eval/RESULTS.md` in the project files.

**Untested.** The fix loop after a failed review, larger repos, and the repeat-to-check step.

**Consequences.** Review about doubles the cost of each PR (on the merge test, 13.4 tool calls a run with review against 7.2 without). Each repeated class becomes a check, so review should find less over time; when it rarely finds anything on a repo, review only risky PRs there, by amending this ADR with the evidence.
