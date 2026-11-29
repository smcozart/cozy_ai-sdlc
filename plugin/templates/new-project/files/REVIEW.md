# Review every diff against this policy. Tag each finding with the risk class it poses.

## Passes

Run all three on every diff — the ticket's range, stated in the review.

- **Bugs** — logic errors, broken edge cases, regressions.
- **Security** — injection, secrets, PII in logs, permissions.
- **Compliance** — the change matches its `intent.md` and this repo's records
  (`CONTEXT.md` vocabulary, ADR constraints).

## Severity

- **Important**: would break behaviour, leak data, or breach a written
  contract (the merge policy, the `ready-for-agent` contract).
- Style and naming are nits.

## Skip-list

Do not review by eye what `tests/validate.sh` enforces (the check list in
`AGENTS.md` `## Commands`). Skip `.factory/` — local state, ignored by git.

## The loop

- Every diff gets one read-only `adversary` pass. There is one review lane:
  no tiers.
- Authors resolve each finding by a fix commit or a carried-forward note in
  the tracker with an owner other than the author — never by silence.
- Who merges, and when: `docs/engineering-workflow.md` Deploy.

## Verdict

The review ends with one block, posted as a PR comment. The ai-sdlc plugin's
`sdlc gate` reads it; a block it can't validate counts as no review.

```
<!-- sdlc-review -->
head: <full sha you read>
verdict: PASS | FAIL
read: <path>          one line per changed file (net diff merge-base..head; a rename is both paths)
finding: <kind> <HIGH|MED|LOW> <file>:<line> <one line>
```

Kinds: `doc-drift`, `missing-test`, `broken-link`, `adr-numbering`,
`frontmatter`, `shell-quoting` (or `finding_kinds` in `.sdlc/config.json`).
Each `file:line` must exist at `head`. A HIGH finding fails the review.
