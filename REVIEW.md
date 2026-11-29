# Review every diff against this policy. Findings are tagged with the risk class they pose (see Passes).

## Passes

Run all three on every diff — the ticket's diff range, stated explicitly in the review, the same way the Test gate requires a range ("agent-produced" means authored in an agent session). Tag each finding with the risk class it poses — Bugs, Security, or Compliance — regardless of which pass surfaced it.

- **Bugs** — logic errors, broken edge cases, regressions.
- **Security** — injection, secrets, PII in logs.
- **Compliance** — the change matches its intent.md / plan.md and the repo's design principles (CONTEXT.md vocabulary, ADR constraints).

## Severity

- **Important**: would break behavior, leak data, or breach a written contract (merge hold, protection rule, `ready-for-agent` contract).
- Style and naming are nits.

## Skip-list

Do not review by eye what a check enforces mechanically:

- The exact assertion each `tests/validate.sh` check makes — the canonical set is the check list in AGENTS.md's `## Commands` block (e.g. the `intent/` layout, ADR numbering and references, skill frontmatter and skill links) — and nothing beyond it: a checked file's content is still reviewed. Future checks are auto-covered.
- `.factory/` — orchestrator-local, untracked by design.
- Generated files — none today.

## The loop

- Reviewers give reviews per this policy: one read-only `adversary` pass on every agent-produced diff (ADR 0008). That pass produces the findings; every finding is tagged with its risk class from `## Passes`.
- `sdlc gate` decides the merge (`plugin/sdlc/`). It counts only a verdict on exactly the head being merged, and only one whose `read:` lines cover every changed file. A diff on the hold list (the files that check other files, `hold_paths` in `.sdlc/config.json`) is held: a named human merges it. Every other diff with a PASS verdict and green checks on its merge with the base may land.
- Authors resolve findings by a fix commit or an explicit carried-forward note — never by silence. A carried-forward note lives in the tracker with an owner other than the author, and is re-verified at the next operator checkpoint (the between-tickets report where the operator releases work).

## Verdict

The review ends with one block, posted as a PR comment. `sdlc gate` reads it; a block it can't validate counts as no review.

```
<!-- sdlc-review -->
head: <full sha you read>
verdict: PASS | FAIL
read: <path>          one line per changed file (net diff merge-base..head; a rename is both paths)
finding: <kind> <HIGH|MED|LOW> <file>:<line> <one line>
```

Finding kinds are the `finding_kinds` in `.sdlc/config.json`. Each `file:line` must exist at `head`. A HIGH finding fails the review even when the verdict says PASS. Kinds are counted by `sdlc learn`: a kind that repeats becomes a proposed check.
