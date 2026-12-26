# The slim loop

**Issue:** #195 · **Status:** accepted (approved by the operator on #195, 2026-11-29: "Procced wtih A") · supersedes ADRs 0001–0008 where they conflict · amended by ADR 0011.

The tool spent about 18,500 words of skills and process docs to keep bad changes and weakened checks off `main`. Most of those words had no record of real use. The evidence is the issue's Problem section: the 1.10.0 audit, the ab2 A/B, #121, and three independent reviews (Fable 5.2, Sonnet 5.5, the SME). Cost: this repo merged 43 PRs against cozystudio's 46 since 2026-10-15, and 17 of cozystudio's 46 were process PRs.

**Decision.** The tool is three skills (`intent-conversation`, `dispatch`, `new-project`), one gate script (`tests/validate.sh`, root and template) and one contract (`AGENTS.md`). The merge hold, `LANE_HOLD` and its contents are unchanged (ADR 0005).

**Cuts, each with its evidence:**

- `cmu` and its link: 2 scripted uses. Lost with it: its report of a direct push to `main` on a held path (#193). The mitigation: the ruleset on `main` blocks direct pushes (`non_fast_forward`, `pull_request`), and `new-project` sets the same ruleset on a new repo.
- `dispatch`'s three non-herdr host rows, and the denial probe they needed: 0 non-herdr runs.
- The 7 structure checks (`intent-layout`, `adr-numbering`, `adr-refs`, `skill-frontmatter`, `skill-links`, `template-gate-parity`, `agents-commands`): 0 CI fails in 157 runs.
- `docs/engineering-workflow.md`, `docs/verify/`, `docs/agents/`, `docs/training/`: consumers read the process docs 0 times.
- `REVIEW.md`: its adversary brief now lives in `dispatch`, the one place that runs it.
- `STATUS.md`: after #193 its only job was to mark a shaped repo; `AGENTS.md` does that now.
- `CONTEXT.md`, `CONTRIBUTING.md`: process docs, read 0 times by consumers.
- `intent/` files, the intent template and the alignment line: the issue body is the spec, so the file was a second copy. History stays in git.
- `handoffs/` and `intent-conversation` Move 4: the tracker and git hold the state.
- `**Touches:**` JSON and the reservations: replaced by the issue's **Files** list; when unsure, run one at a time.
- The stale-head skip (#182) and the long merge-gate text: replaced by one rule — merge `origin/<base>` into a stale head and rerun QC.
- `.pi/`, `.agents/`, `skills-lock.json`, `bootstrap.sh`, `.claude/verify-host.md`: portability across pi and Copilot is withdrawn.
- `.githooks/`: a local copy of what CI already runs; ADR 0006's "enforcement stays in `.githooks/`" ends here. The path stays in `LANE_HOLD` (no change to the list).
- `--list`, `--fast`, `--deadline`, `--lane` as its own mode, the PARTIAL machinery, the records-only skip, and their witness rows: the default run prints the `range:` and `flagged:` lines, and CI is the proof of the suite.
- In the template: everything except `AGENTS.md`, `CLAUDE.md`, `SYSTEM-INTENT.md`, `.github/workflows/gate.yml`, `tests/validate.sh`, `.gitignore` and `.gitattributes`.

**What stays.** The herdr launch, the worker brief and its `HANDOFF:` line, the `Needs you:` line and the roster, the approval and checkoff comments, `--match-head-commit` merges, the retire checks, the base script's `flagged:` line as the hold of record (ADR 0007), one adversary pass (ADR 0008), and the hold's six fail-first rows.

**Rejected.** *Cut piece by piece over more rounds*: rounds 1–3 cut and the tool still cost about one tool PR per consumer PR. *Keep pi portability*: the operator chose option A of the 2026-11-29 redesign review, which drops it.

**Consequences.** The root gate runs on ubuntu, macos and windows. The way back is the tag `golden-main-pre-slim-2026-11-29` (c7928ff). If a consumer ticket shows harm, only the part that ticket needed comes back, by a new ADR.
