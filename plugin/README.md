# ai-sdlc (Claude Code plugin)

The AI SDLC for fast-moving projects, with clear records for AI and humans.

- `skills/intent-conversation`: the session that takes a request builds it; `ship.sh` files, checks, reviews and merges or holds it; a decision becomes an ADR.
- `skills/dispatch`: on request, parallel or background work with herdr workers.
- `skills/new-project` and `templates/new-project/`: scaffold `AGENTS.md`, `CLAUDE.md`, `SYSTEM-INTENT.md`, `tests/validate.sh`, the `gate` workflow, `.gitignore` and `.gitattributes` into a repo.

## Install

```bash
claude plugin marketplace add smcozart/cozysuite --scope project
claude plugin install ai-sdlc@cozysuite --scope project
```

Needs `gh`, logged in, and `claude` on `PATH` for the review. The review runs in Claude Code's OS sandbox; where that is unavailable (native Windows), every change that needs a review is held for the developer. `dispatch` needs `herdr` on `PATH`.
