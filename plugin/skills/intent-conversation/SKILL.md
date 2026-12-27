---
name: intent-conversation
description: >
  Take a change from the developer's words to a merge or a hold, with its
  records: issue, approval, ADR, reviewed PR. Use when the developer asks for a
  change in plain words ("add", "fix", "change", "I want", "we need"); says
  "go", "build it", "ship it" or "merge <n>"; settles a decision ("let's go
  with", "lock that in", "that's the rule"); or when `SYSTEM-INTENT.md` is
  missing or still the template.
---

# Intent conversation

Only in a repo whose `AGENTS.md` has a `**Base branch:**` line. Without it, say "This repo is not set up — say \"start a new project\"" and stop.

You build the change yourself, in this session and this checkout: no other agent, clone or worktree. Load `dispatch` only when the developer asks for parallel or background work.

`ship.sh` does every fixed step: issue, approval, branch, commit, gate, a fresh review, push, PR, CI, merge or hold. Never do those by hand, and do not run the gate or a review yourself first.

## A request

A request for a change approves it. For a question or thinking aloud, answer. For "don't build yet", file the issue with `ship.sh --file-only --spec -` and stop.

1. In one call, read what the change touches, and `ls docs/adr`. When an ADR rules the request out, say so and ask before you build. Otherwise ask at most one question, and only when the request cannot be built as stated.
2. Write a failing test, see it fail, then make the change and see it pass. Cover the edge cases the change can break.
3. Ship it, in one call with `timeout: 600000`:
   ```bash
   bash "${CLAUDE_SKILL_DIR}/ship.sh" --check '<command that proves it>' --spec - -- <changed files> <<'SHIP_SPEC'
   <title: their words, one line>

   **Problem.** <one or two sentences>

   **Outcome.** <what is true afterwards, and what must keep working>
   --- words
   <the developer's request, verbatim>
   SHIP_SPEC
   ```
   For an issue that is already filed: `--issue <n> --spec -`, with only their words as the text.
4. When it stops, do what its `next:` line says. It is safe to run again. A branch carries one request: for a new one, `git switch` to the base branch first. Tell the developer about a printed nit that could lose data or surprise them. End on its `Needs you:` line when it prints one.

## A decision

Write `docs/adr/NNNN-<slug>.md` in this checkout, in the same turn: the next free number, a title, a `**Issue:** #<n>` (or `none`) · `**Status:** accepted (<name>, <date>)` line, the decision, and why, in under 15 lines. That one file is the whole job: no branch, commit or PR. `ship.sh` takes it along with the next change. Say so in one line, with the path. "Ship it" ships it alone, as in step 3.

## "merge <n>"

Only the developer's own message counts, and the whole message must be the instruction ("merge <n>", "yes, merge PR #<n>"); the script refuses anything else, so ask for exactly that. Pass their words: `bash "${CLAUDE_SKILL_DIR}/ship.sh" --merge <n> --spec -`. Before an irreversible or production action, name it and wait for their go.

## SYSTEM-INTENT.md

One short paragraph that a human owns: the problem the repo solves, and for whom. When it is missing or holds only the template comment, draft it from the README, ask once, and ship it with the next change.
