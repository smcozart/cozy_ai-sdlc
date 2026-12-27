# A run proves a finding; a fix is checked by rerunning it

**Issue:** #198 · **Status:** accepted (approved by the developer, 2026-12-08: "Go with option 2 and make sure the run passes") · amends ADR 0008's adversary pass and ADR 0009's `dispatch` QC steps 4-5 · amended by ADR 0011.

**Context.** In ab4 (cozyframework `evals/testbed/runs/ab4`), `main` against PR 197:

- **`main`:** it shipped 6 regressions against base in 3 of 10 tasks, and in a fourth task the issue's own repro was still not fixed. The hidden tests catch none of these. Its reviewer saw 2 of them and rated them `nit`.
- **PR 197:** its run-proven review caught all of them. A new review on every fix round kept finding new edge cases, so 2 of 10 PRs never merged, at 77% more tokens.

**Decision.** `dispatch` QC step 4 and step 5 change as follows.

- **Step 4, the brief.** A finding is `important` only in two cases:
  - The diff does not do what the issue asks.
  - A command the reviewer ran shows a regression against `origin/<base>`. That command and its output go with the finding.

  Everything else is `nit`. Repros go in a `mktemp -d` folder.
- **Step 5, the fix loop.** The important findings and their commands go to the same worker. On the new head, the orchestrator reruns steps 1-3 and each finding's command. There is no second adversary pass.
  - A command that still shows the failure goes back once more.
  - After that, the finding goes on the `Needs you:` line.

**Evidence.** ab5 (cozyframework `evals/testbed/runs/ab5`) ran this change. It caught 4 of the 7 ab4 defects, with 0 false alarms on 2 control tasks and 2 clean diffs, and both planted bugs caught. Every task merged after 1 fix round. Median full chain per task: 127 s and 150k tokens. The same figures for `main` before this change were 76 s and 93k, and for PR 197 they were 202 s and 246k. The bar set before the run was 5 of 7. The developer accepted 4 of 7.

**Rejected.** *A new review on every fix round* (PR 197): it stalled 2 of 10 PRs. *No change*: it ships regressions the reviewer had already seen.

**Consequences.** Each extra cost comes from a finding that a run has shown. A clean PR costs the same as before.

**Known gap:** a regression the reviewer reasons from the code but does not run is now a `nit`. In ab5 this lost one catch that the old brief made.

**The way back:** revert this ADR's commit.
