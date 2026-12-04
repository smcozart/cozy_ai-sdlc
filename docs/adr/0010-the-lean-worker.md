# The lean worker, cozylean version: `./check`, a rules table, review on held or large diffs

**Status:** proposed (the developer asked for it on 2026-12-04, as the cozylean variant to test against PR #197) · amends ADR 0008 and ADR 0009's "one adversary pass".

The `e1-sdlc` bench (smcozart/cozylean, `docs/lean-vs-standard-sdlc.md`; 3 issues × 2 runs per variant, Sonnet 5.5) ran the same ledger issues four ways, all 6 of 6 correct. Cost per run against no plugin: the standard worker flow +163%, the lean flow +3% and 8% faster. The gap came from the brief's extra steps, pasted proof, the review on every change (about 40%) and always-on plugins (about 6%).

**Decision.** Take the bench's lean arm as it was run:

- `./check` (repo root, in this repo and the template) is the one done-check: the gate (`tests/validate.sh`, with its `flagged:` line) and `scripts/rules.py`. It exits 0 only on a clean pass; anything it cannot run or decide is a fail.
- `scripts/rules.py` holds the project rules, one failure line per break that names the fix, and a `RATCHET` count for old breaks that may only go down. Here it enforces two rules that were prose: the hold block is the same in both gates (R1), and `./check` is the same in the repo and the template (R2).
- `AGENTS.md` says "Done means `./check` passes; inconclusive is not a pass" and carries a table of each rule and what enforces it.
- The worker brief is the issue plus three lines: done = `./check` passes; commit, push, open the PR with `Closes #<n>`, never merge; one `HANDOFF: #<n> | pr= | check= | <10 words>` line.
- Workers start with no plugins, and `ai-sdlc` drops its `mattpocock-skills` dependency.
- The adversary pass runs only when the diff is held or over 300 changed lines.
- `./check`, `scripts/rules.py` and their template copies join `LANE_HOLD`. CI runs `./check`.

**Untested.** The fix loop after a failed review, larger repos, and the 300-line cap.

**Consequences.** A fault that tests and rules miss on a small unheld diff reaches `main`; the way back is to lower the cap or revert this ADR.
