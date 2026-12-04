# ai-sdlc (Claude Code plugin)

The AI SDLC for fast-moving projects, with clear records for AI and humans.

- `skills/intent-conversation`: a request becomes an approved issue; a decision becomes an ADR.
- `skills/dispatch`: one herdr worker per issue; QC; an adversary pass on held or large diffs; merge or hold.
- `skills/new-project` and `templates/new-project/`: scaffold `AGENTS.md`, `CLAUDE.md`, `SYSTEM-INTENT.md`, `tests/validate.sh`, the `gate` workflow, `.gitignore` and `.gitattributes` into a repo.

## Install

```bash
claude plugin marketplace add smcozart/cozysuite --scope project
claude plugin install ai-sdlc@cozysuite --scope project
```

This also installs `mattpocock-skills` from `claude-plugins-official`, which `plugin.json` declares as a dependency without a version: a version range resolves only against `<plugin-name>--v<version>` tags, and `mattpocock/skills` tags `v<version>`. To bring a project up to date: `claude plugin update mattpocock-skills@claude-plugins-official --scope project`.

Needs `gh`, logged in. `dispatch` needs `herdr` on `PATH`.
