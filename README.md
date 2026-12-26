# ai-sdlc

The AI SDLC for fast-moving projects, with clear records for AI and humans. Agents ship changes the developer did not watch; ai-sdlc makes sure no bad change and no quietly weakened check reaches `main`, and interrupts the developer only when needed.

| Part | Does |
|---|---|
| `intent-conversation` | The session that takes a request builds it, test-first. A decision becomes an ADR. |
| `ship.sh` (in `intent-conversation`) | One command: issue, approval, gate, one fresh review, PR with proof, CI, then merge, or hold for the developer. |
| `dispatch` | On request only: parallel or background work, one herdr worker per issue in its own clone. |
| `new-project` | Scaffolds the contract (`AGENTS.md`) and the gate (`tests/validate.sh`) into a repo. |
| `tests/validate.sh` | Prints `flagged: yes` when a change touches the files that check other files, then runs the tests. |

## Install

```bash
claude plugin marketplace add smcozart/cozysuite --scope project
claude plugin install ai-sdlc@cozysuite --scope project
```

Or run `/cozysuite:setup` and pick the `core` preset. You need `gh`, logged in. `dispatch` needs `herdr` on `PATH`. Then, in your repo, say "start a new project".

## This repo

`AGENTS.md` is the contract, `SYSTEM-INTENT.md` says why the tool exists, `docs/adr/` holds the decisions, and `plugin/` is the plugin. Check it with `bash tests/validate.sh`.
