# The lean worker: `./check`, a rules table, a short brief, and run-proven review on every PR

**Status:** proposed (the developer asked for it on 2026-12-04, as PR #197; the review rule changed on 2026-12-06 after the merge test) · amends ADR 0008 and ADR 0009's "one adversary pass".

## What changes against `main` (ai-sdlc 2.0)

| Area | `main` (2.0) | This ADR | Why |
|---|---|---|---|
| Done-check | `tests/validate.sh` and each Acceptance command | `./check`: the gate plus `scripts/rules.py`. It exits 0 only on a clean pass; anything it cannot run or decide is a fail. CI runs it. | One command defines done, so the brief needs no proof steps. |
| Project rules | Prose in `AGENTS.md` | `scripts/rules.py`, one failure line per break that names the fix, with a `RATCHET` count for old breaks that may only go down. `AGENTS.md` keeps a table of each rule and what enforces it. Here it enforces R1 (the hold block is the same in both gates) and R2 (`./check` is the same in the repo and the template). | A rule nothing enforces is a rule an agent can skip. |
| Hold list | The gates, workflows, hooks and scaffold | Also `./check`, `scripts/rules.py` and their template copies | A worker must not be able to weaken the checks it is judged by. |
| Worker brief | About 220 words: branch check, test-first, every Acceptance command with its output pasted in the PR, a five-field `HANDOFF:` | The issue plus three lines: done = `./check` passes; commit, push, open the PR with `Closes #<n>`, never merge; one `HANDOFF: #<n> \| pr= \| check= \| <10 words>` line | The bench cost below. In the merge test, workers wrote real tests 15 of 15 times without the test-first line. |
| Worker plugins | The repo's plugins, installed in each clone; `mattpocock-skills` is a dependency | None, and the dependency is dropped | About 6% of the bench cost, with no measured gain. |
| Review | One read-only adversary pass on every PR; findings are `important` or `nit` | Every PR except one that changes only `docs/`. A finding counts only with a run that shows it (a failing test, a repro, a command's output); QC reruns it and drops what it cannot reproduce. The worker keeps each repro as a test. | Same reach as `main`. The proof rule answers ADR 0003's complaint about noise (copy-edits on a two-line PR). After Lauren Tan's `/interrogate`. |
| Repeated mistakes | Nothing | Each kept finding is a row in `~/.factory/<repo>/logs/findings.tsv`. When a class of finding comes back, `dispatch` opens a `Correct: <class>` issue (label `needs-triage`, so the developer approves it) whose fix takes the first level that holds: the design, then a rule in `scripts/rules.py` or a type, then a test, and an `AGENTS.md` line last. The new check must fail on both past mistakes. | Review finds a new kind of bug once; a check stops it after that, so review should find less over time. After Lauren Tan's `/correct`. |

Only `docs/` is exempt from review because elsewhere in this repo a Markdown file is code: a `SKILL.md` tells agents what to run (ADR 0003).

## Evidence

- **Cost bench (2026-12-04, `smcozart/cozylean`, `docs/lean-vs-standard-sdlc.md`).** The same ledger issues, 3 issues × 2 runs per variant, Sonnet 5.5, all 6 of 6 correct. Cost against no plugin: `main`'s worker flow +163%, the lean flow +3% and 8% faster. The gap came from the brief's extra steps, pasted proof, the review on every change (about 40%) and always-on plugins (about 6%).
- **Lean vs lean (2026-12-04).** This version against PR #197's first cut (c450d12: short brief, but no `./check`, no held rules file, plugins kept): both 6 of 6; this one used 5.8 tool calls a run against 8.2. In 2 of 6 first-cut runs a worker edited the unheld rules file; here it is held.
- **Merge test (2026-12-04, `docs/evals/2026-12-04-merge-test.md`).** The first version of this ADR ran review only on held diffs or diffs over 300 changed lines. On a new app, 30 runs, both versions passed every hidden test and rule, but that rule skipped review on all 15 lean runs. On 6 prepared diffs, review caught 4 of 4 planted bugs (path traversal, a crash, data loss, a weakened rule) with no false alarm, and `./check` passed all four; the old rule would have reviewed only the weakened rule. Review on `main` also failed all 3 runs of a larger feature for a real bug that 2 of 3 lean runs would have shipped. The lean worker alone was 12% cheaper than `main`'s; nearly all the rest of the saving was the skipped review. The developer chose review on every PR, with Lauren Tan's fix order for repeats.

**Untested.** The run-proven review brief (the merge test used `main`'s read-only brief), the fix loop after a failed review, the repeat-to-check step, and larger repos.

**Consequences.** The worker costs less than `main`'s, and review costs about what it does on `main` (about half of each PR's cost on the merge test). Each repeated class becomes a check, so review should find less over time. When it rarely finds anything on a repo, review only risky PRs there, by amending this ADR with the evidence.
