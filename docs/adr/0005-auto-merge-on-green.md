# Auto-merge on green; only the files that check other files hold

**Status 2026-11-29:** superseded by ADR 0009 (#195) where it conflicts, and its auto-merge by ADR 0011; the body below is history.

**Issue:** #39 · **Status:** accepted (approved by the operator on #39,
2026-10-02; hold list amended by the operator on #128, 2026-10-18,
to add the consumer gate; amended on #132, 2026-10-18, to keep the
list in one place; amended on #147, 2026-10-18, so the acknowledgement is
the sha in the line; review list narrowed by the operator on #173, 2026-11-14; the hold flag's
command moved to ADR 0008 on #181, 2026-11-17; the `ADR:` line rule
withdrawn by the operator on #187, 2026-11-26; the post-hoc review list
withdrawn by the operator on #193, 2026-11-29) · **Intent:** the N-package, pi session 2026-09-28 (items 2, 3,
5, 8, 10).

Deploy §4 required a human checkoff, recorded in the thread, before any diff
on a flagged-risk surface merged. In practice it did not hold: six merges
into `claude-harness` (#28, #29, #30, #36, #37, #38) and three direct pushes
(`bf6cad5`, `03f53d2`, `7ae706b`) landed with no recorded checkoff, and the
`dispatch` hold keyed on a `flagged-risk` label that did not exist, so the
rule failed open. The operator prefers auto-merge on green and treats a
pre-merge checkoff on every surface as a rubber stamp.

**Decision.** Auto-merge on green is written policy.

- **Hold list (a human merges):** the files that check other files. The
  one list is `LANE_HOLD` in `tests/validate.sh`.
  A PR may not weaken its own gate and merge itself. The
  `flagged:` line of `tests/validate.sh --lane <range>` (ADR 0008) reads
  that list: `flagged: yes` means held. A held diff merges only after a
  named human checkoff recorded in the thread, or a recorded operator
  delegation. The tracker marks it with
  the `flagged-risk` label.
- **Everything else:** lands on a green `gate` with the pasted merge-gate
  proof as its record.
- **Post-hoc review list (withdrawn on #193):** everything else,
  including `AGENTS.md`, the synced trio, ADRs, `CONTEXT.md` and the skills.
  It landed when the `gate` check was green and the merge-gate proof was
  pasted. A human reviewed it after merge: `cmu` listed it as "review owed",
  and a human acknowledged post-hoc review by appending
  `reviewed through <40-hex sha> on <date>` to `STATUS.md` in a commit that
  changed only that file. (Withdrawn on #193; see the amendment below.
  Everything else still lands on green.)
- **ADR line (withdrawn on #187):** every PR body carried an `ADR:` line — the ADR
  ids the PR records or cites, or `ADR: none`. The gate check
  `pr-adr-line` fails a body without it. Presence only; review judges the
  content. (Withdrawn on #187; see the amendment below.)
- **Fails closed:** auto-merge on green holds only while `gate` is a
  required status check on `main`. While it is not required, or when it is
  removed or bypassed, every merge reverts to the pre-merge human checkoff
  until the check is restored.
- **Prohibition:** no agent adds a pre-merge checkoff. Only an operator
  decision, recorded as an amendment to this ADR, changes it. (The second
  prohibition, that no agent drops the post-hoc review list, was withdrawn
  on #193. The ADR line rule and the post-hoc review list were withdrawn by
  that route; see the #187 and #193 amendments.)

**Amended on #132 (2026-10-18).** Before, the paths of the hold list were
written out here and in about ten other documents, and the script was the
judge when they differed; one change to the list touched 12 files (#131).
Now `LANE_HOLD` in `tests/validate.sh` is the only list. This ADR and the
other documents state the policy — the files that check other files hold —
and point to `LANE_HOLD`; they do not copy the paths. A change to the list is
a change to the script, so it is itself held. The decision is unchanged.

**Amended on #147 (2026-10-18).** Before, the newest commit that changed
only `STATUS.md` acknowledged review of everything merged before it. When
merges overlapped, that marked an unreviewed merge as reviewed: an
acknowledgement opened at X, a worker merged Y, then the acknowledgement
merged as Z, and Y counted as reviewed. Now the acknowledgement is the sha
written in the line, never the position of the commit that adds it; a line
added by a commit that changes anything else acknowledges nothing; and
`STATUS.md` is the review log only. The decision is unchanged.

**Amended 2026-11-14 (PR #173; the developer's decision on that PR).**
Post-hoc review stays owed, narrowed to the files that steer later agents:
skills (`skills/`), `docs/adr/`, `docs/engineering-workflow.md`, `AGENTS.md`, `REVIEW.md` and `SYSTEM-INTENT.md`, each at any depth. `cmu` lists only those as "review owed"; every other
unheld diff lands on green with its pasted gate evidence as the record. The
acknowledgement gets easier: the developer says in chat that they reviewed,
and the agent appends `reviewed through <40-hex sha> on <date>` (the sha they
name, else the newest commit of the review-owed list they were shown, never a
fresh `origin/<base>`) to `STATUS.md` in a commit that
changes only that file, with their words in the commit message. The sha rule
and the `STATUS.md`-only rule are unchanged. What is given up: no human is owed a
read of app code that lands on green. Rejected: optional sampling of
everything (nothing would then guarantee a human reads a change to the rules
agents follow).

**Amended on #187 (2026-11-26; the operator's approval on #187).** Before,
every PR body carried an `ADR:` line and the gate check `pr-adr-line` failed a
body without one. In 168 CI runs it had one real FAIL: PR 102, which stayed open
and red for 39 days, so the FAIL changed nothing. 40 of 61 lines said
`ADR: none`. The check cost the `edited` trigger, the PR-body fetch and the
duplicate runs they caused. Now the rule and the check are withdrawn from both
gates. Whether a decision needs an ADR is the adversary's Compliance judgement
(ADR 0008). A PR body may still name the ADRs it records or cites. The rest of
the decision is unchanged, and so is the prohibition on dropping the post-hoc
review list. The test (#121): in the next 20 PRs, count those that record a
decision without its ADR.

**Amended on #193 (2026-11-29; the operator's words on #193).** The operator
approved: "clean up the testbed and cut the review log - no chnages were made
to my actual tool correct?" Before, every diff on a review path that landed on
green owed a human a read after merge, `cmu` listed it as "review owed", and
the developer acknowledged it by saying "I reviewed". Its dated test was fixed
on #121 (2026-11-16): with 0 "I reviewed" by 2026-11-30, cut it. `STATUS.md`
on `main` had 0 `reviewed through` lines, and there was no acknowledgement
after #173 (2026-11-14). Now the post-hoc review list and the prohibition on
dropping it are withdrawn. No diff owes a review after merge; a diff not on
the hold list lands on green, and the gate's pasted evidence is its record.
`STATUS.md` stays only as the mark that the repo is shaped for the workflow.
The merge hold, "fails closed" and the prohibition on an agent adding a
pre-merge checkoff are unchanged.

**Rejected.** *Keep the checkoff on every flagged-risk surface*: it did not
hold in practice and it fails open. *Hold the broad flagged-risk set*
(suite-checked surfaces, `docs/adr/**`, `plugin/**`): the gate already
checks those files; only the files that are the gate can disable it.

**Consequences.** The broader flagged-risk set in Deploy §4 is now review
guidance, not a merge rule. One GitHub identity merges, so GitHub cannot
enforce the hold; the orchestrator skills state it (`factory-orchestrator`
here, and `dispatch` once its hold fix (#42) is adopted into `main`
(#35)). Tighter control for production systems is a later operator decision
under the prohibition above. Deploy §2(d)/§4 in the synced trio, `REVIEW.md`,
`CONTEXT.md` and `STATUS.md` changed in the same commit.
