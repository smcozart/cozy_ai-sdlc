# ai-sdlc (Claude Code plugin)

The AI SDLC for fast-moving projects, with clear records for AI and humans.

- `skills/intent-conversation`: a request becomes an approved issue; a decision becomes an ADR.
- `skills/dispatch`: one herdr worker per issue; QC; an adversary pass on every PR; merge or hold; a repeated finding becomes a check.
- `skills/new-project` and `templates/new-project/`: scaffold `AGENTS.md`, `CLAUDE.md`, `SYSTEM-INTENT.md`, `./check`, `scripts/rules.py`, `tests/validate.sh`, the `gate` workflow, `.gitignore` and `.gitattributes` into a repo.

## Install

```bash
claude plugin marketplace add smcozart/cozysuite --scope project
claude plugin install ai-sdlc@cozysuite --scope project
```


Needs `gh`, logged in. `dispatch` needs `herdr` on `PATH`.
