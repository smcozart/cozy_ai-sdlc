---
name: intent-conversation
description: >
  Turn what the developer says into the records the loop needs: an issue whose
  body is the spec, its approval, and an ADR for each decision. Use when the
  developer asks for a change in plain words ("add", "fix", "change", "I
  want", "we need"); says "go", "build it" or "yes" to a filed issue; settles
  a decision ("let's go with", "lock that in", "we decided"); or when
  `SYSTEM-INTENT.md` is missing or still the template.
---

# Intent conversation

Only in a repo with `AGENTS.md`. Without it, say "This repo is not set up — say \"start a new project\"" and stop.

Read `SYSTEM-INTENT.md`, `AGENTS.md` and the open issues before you ask anything.

## 1. A request becomes an issue

1. Write the title (their words, one line) and the body to files. The body has the sections that `AGENTS.md` names: Problem and Outcome in their words, Acceptance as commands, Files from what the repo shows, and `Blocked by: #<m>` lines when they apply.
2. Ask at most one question, and only when the request cannot be built as stated. Otherwise file it: `gh issue create --title "$(cat <title-file>)" --body-file <body-file>`.
3. A new idea while work runs is filed in the same turn.

## 2. The request is the approval

1. A request for a change approves it. A question, thinking aloud or "don't build yet" does not: file the issue and stop.
2. A change to a held path (the gate or CI files) or to the plugin's own skills needs an explicit "go" first. File it and end on `Needs you: say "go" to build #<n>`.
3. Write `Approved by <name> at <UTC timestamp>:` (`<name>` from `git config user.name`) and then the developer's words verbatim to a file. Post it first: `gh issue comment <n> --body-file <file>`.
4. Then run `gh issue edit <n> --add-label ready-for-agent`. When the comment failed, stop and do not label.
5. Say in one line that #<n> is approved, then load `dispatch`.

## 3. A decision becomes an ADR, in the same turn

1. Write `docs/adr/NNNN-<slug>.md`, where NNNN is the next free number. It holds a title, a `**Issue:** #<n>` (or `none`) · `**Status:** accepted (<name>, <date>)` line, the decision, and why.
2. Commit it on its own branch, never in the developer's checkout:
   ```bash
   git fetch origin && git worktree add .factory/worktrees/adr-<slug> -b adr-<slug> origin/<base>
   # write and commit the ADR in that worktree, then:
   git -C .factory/worktrees/adr-<slug> push -u origin adr-<slug>
   gh pr create --base <base> --head adr-<slug> --title "$(cat <title-file>)" --body-file <body-file>
   ```
3. `dispatch` runs QC and the merge on it (its steps 6 and 7; there are no Acceptance commands). After the merge: `git worktree remove .factory/worktrees/adr-<slug> && git branch -D adr-<slug>`.
4. Reply in one line with the ADR path and the PR link.

## 4. SYSTEM-INTENT.md

- It is one short paragraph that a human writes: the problem the repo solves, and for whom.
- When it is missing or holds only the template comment, draft the paragraph from the README and ask once for approval. On approval, commit it the step 3 way.
- Nothing enforces a tie-back to it.
