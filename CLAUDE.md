# ai-sdlc

Read `AGENTS.md`: it is the contract for this repo.

## Claude Code only: Code Mode for the orchestrator (#184)

- Only the herdr orchestrator pane may run Code Mode (experimental). In that pane's shell, run `export CLAUDE_CODE_EXPERIMENTAL_CODE_MODE=1` before `claude`, then confirm the first-run prompt. herdr workers take their environment from the herdr server, so they stay off only while herdr was started without the variable. Sub-agents may run in Code Mode. Never set the variable in `~/.claude/settings.json`.
- Keep the user-level rule `permissions.ask: ["Bash(rm -rf:*)"]`. In auto mode the classifier does not see paths that code computes, but ask rules still run on each tool call, so the retire's `rm -rf <clone>` asks the developer. The rule matches that command text only.
- To turn it off, start the pane without the variable. A session started in Code Mode resumes only with the variable set.
