# Intent: Cut the post-merge review log — 0 "I reviewed" in its dated test

**Issue:** #193 · **Type:** system-change

**Touches:** `["STATUS.md", "AGENTS.md", "CONTEXT.md", "REVIEW.md", ".pi/agents/adversary.md", "docs/adr/0003-review-effort-follows-a-computed-lane.md", "docs/adr/0005-auto-merge-on-green.md", "docs/engineering-workflow.md", "docs/training/onboarding-runbook.md", "docs/verify/**", "plugin/skills/cmu/SKILL.md", "plugin/skills/intent-conversation/SKILL.md", "plugin/templates/new-project/files/STATUS.md", "plugin/templates/new-project/files/AGENTS.md", "plugin/templates/new-project/files/README.md", "plugin/templates/new-project/files/.pi/agents/adversary.md", "plugin/templates/new-project/files/docs/adr/0001-adopt-engineering-workflow.md", "plugin/templates/new-project/files/docs/engineering-workflow.md", "intent/193-cut-review-log/**"]`

## Problem

- The post-merge review log (ADR 0005, amended on #147 and #173) owes a human a read of every merge on a review path. The developer acknowledges it by saying "I reviewed", and an agent appends a `reviewed through <sha> on <date>` line to `STATUS.md`.
- Its dated test was fixed on #121 (2026-11-16): if there is 0 "I reviewed" by 2026-11-30, cut it.
- The result: `STATUS.md` on `origin/main` has 0 `reviewed through` lines. There has been no acknowledgement since #173 (2026-11-14). The review-owed number had no reader.
- The cost: `cmu`'s longest section (the acknowledgement-range rules), `intent-conversation` Move 5 and its trigger, and the same rule restated in about 15 live files.

## Desired outcome

- **Nothing owes a post-merge review.** A diff not on the hold list lands on green, and the gate's pasted evidence is its record. This is the rule that already applies to app code since #173.
- **`cmu`:** "review owed" is gone: the `STATUS.md` source line, the review-path derivation, the acknowledgement range, and the "review owed" class and its never-cut rule in **Needs you**. **merge held** stays as it is. The repo-shape check (`STATUS.md` and `AGENTS.md`) stays.
- **`intent-conversation`:** Move 5 and its "I reviewed what landed" trigger are gone. The moves after it keep their numbers only if no other file cites them by number. Otherwise renumber, and fix every citation.
- **ADR 0005:** amended, not superseded, with a dated amendment that quotes the operator's words. It withdraws the post-hoc review list and the prohibition on dropping it. The merge hold, "fails closed", and the prohibition on an agent adding a pre-merge checkoff are unchanged. Earlier amendments stay as history.
- **`STATUS.md`** (root and template) stays, because `cmu`, `intent-conversation`, `new-project` and the template gate check that it exists. Its text says only what is true: it marks the repo as shaped for the workflow, and the live picture is the tracker (`cmu`). No review-log text remains.
- **Every live restatement goes:** `AGENTS.md`, `REVIEW.md`, `CONTEXT.md`, the workflow doc, the runbook, the adversary agent files, ADR 0003's reference if it cites the review log, `docs/verify/` behaviour files, and the template copies.

## Non-goals

- No change to the merge hold, `LANE_HOLD`, the `flagged:` line, the adversary pass, the labels, or any gate check. No hold-list file is touched.
- `STATUS.md` is not deleted. Deleting it is a gate change (the template shape check and witness rows), and it waits until after the freeze.
- No change to `intent/` history or `handoffs/` (archival).
- No consumer edits, no release, no change to the `claude-harness` branch.

## Acceptance criteria

- `bash tests/validate.sh origin/main..HEAD` exits 0 and prints `flagged: no`.
- `bash tests/validate.sh --witness` exits 0.
- `bash plugin/templates/new-project/files/tests/validate.sh --witness` exits 0.
- `git grep -niE 'review owed|review-owed|reviewed through|review log|I reviewed|post-hoc review|post-merge review|review path' -- ':!intent/' ':!handoffs/'` prints only ADR 0005 amendment and history lines.
- `git diff --name-only origin/main..HEAD` is a subset of the Touches above.

## System-intent alignment

"Everything earns its place": the review log had its own dated test, and it failed. The cut follows the rule fixed before the result (#121).
