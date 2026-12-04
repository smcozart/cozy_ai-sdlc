# The lean worker: a short brief, a rules table, review on held or large diffs

**Status:** proposed (the developer asked for it on 2026-12-04, after the `e1-sdlc` bench in smcozart/cozylean) · amends ADR 0008 and ADR 0009's "one adversary pass".

The `e1-sdlc` bench (3 issues × 2 runs per variant, Sonnet 5.5, `docs/lean-vs-standard-sdlc.md` in cozylean) ran the same ledger issues four ways. All four got 6 of 6 right. Mean cost per run against no plugin: the standard worker flow +163%, the standard flow without plugins +147%, the lean flow +3%, and lean was 8% faster. The gap came from the brief's extra steps, pasted proof (tool output about 5× baseline, re-read every turn) and the adversary review on every change (about 40% of the standard cost). Plugins were about 6%.

**Decision.**

- The worker brief is the issue plus three lines: what done means (the Acceptance commands and the gate pass), commit, push and open the PR with `Closes #<n>`, and one `HANDOFF: #<n> | pr= | check= | <10 words>` line. Test-first, the branch check, the pasted proof and the five-field handoff are cut. The orchestrator already makes the branch.
- The gate's exit code is the proof. QC and CI run it again, so nothing is pasted into the PR.
- `AGENTS.md` carries a rules table: each rule with the check that enforces it. A rule with no check is named as such.
- The adversary pass runs only when the diff is held (`flagged: yes`, no `flagged:` line, or a changed **Test command:**) or over 300 changed lines. Otherwise its verdict is `skipped`. This is the bench's fix for lean's one real gap: no review saw security or compliance faults that the tests cannot.

**Not taken from the bench.** The bench's single `./check` script: here `tests/validate.sh` is already one command with one exit code, and it carries the `flagged:` line the bench note asked to fold in. The bench ran without plugins; `dispatch` still installs the plugins a consumer repo names, and the plugin still depends on `mattpocock-skills` (about 6% of the gap).

**Untested.** The fix loop after a failed review, larger repos (n = 6 is small), and the 300-line cap, which is a starting guess.

**Consequences.** Most PRs now merge on a green gate and QC with no review. A fault that the tests and rules miss on a small unheld diff reaches `main`; the way back is to lower the cap or revert this ADR.
