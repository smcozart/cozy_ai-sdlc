# System intent: ai-sdlc

**Status:** approved on #195, 2026-11-29.

ai-sdlc is the AI SDLC for fast-moving projects: simple and effective, with clear records for AI and humans of what was asked, decided and proved. Agents ship changes the developer did not watch. The tool exists so that no bad change and no quietly weakened check reaches `main`, and so that the developer is interrupted only when needed.

## The parts

- `intent-conversation`: a request becomes an approved issue; a decision becomes an ADR.
- `dispatch`: one herdr worker per issue; QC; an adversary pass on every PR; merge or hold; retire; a repeated finding becomes a check.
- `new-project`: scaffolds the template into a repo.
- `tests/validate.sh`: the hold classifier and the repo's own tests.
- The developer: merges held PRs and answers the `Needs you:` line.

## Non-goals

- A project-management framework for teams of humans only.
- A board, a config file, or a check that no real defect asked for.
- Portability across pi and Copilot: withdrawn. The loop runs on Claude Code and herdr.

## How the system changes

- A part returns only when a real consumer ticket shows the harm.
- Tool PRs stay at no more than about 1 per 10 consumer PRs.
