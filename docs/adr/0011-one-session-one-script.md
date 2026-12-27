# One session builds, one script ships

**Issue:** #200 · **Status:** proposed; accepted when the developer merges its PR · amends ADR 0005 and ADR 0009 (auto-merge on green), ADR 0009 (`dispatch`, its QC and merge steps) and ADR 0010 (who runs the review and the recheck).

**Context.** A 2.0 change cost 2.7x to 4.0x its worker alone. Half of that was an orchestrator that spent 37-50 model requests on fixed `gh`, `git` and `herdr` steps.

**Decision.**

- The session that takes a request builds it, in the developer's checkout, on a branch.
- `ship.sh` does every fixed step, from the issue to a reviewed PR with its CI state. It ends on one line: the PR is ready, or held with the reasons. It can be run again after any stop.
- Nothing merges by itself. The one merge path is `--merge <n>`, when the developer's whole message is the instruction ("merge 5"): an allow-list, because no list of refusals is complete. It checks again for itself: the PR is open, from this repo and into the base, its head is the one the script proved, the base has not moved, and CI is green. For a held PR it first prints the reasons and the open findings. This replaces ADR 0005's auto-merge on green.
- `dispatch` is not in this release. It returns by its own ADR, when parallel work is needed and it has run live.
- A branch carries one request. Other spec text on it, or commits of another request under it, is a stop. The script commits only the named files and pending ADRs.
- One review per change, by a fresh Haiku 5.5 with the diff, the issue and `AGENTS.md` in its prompt. It works on throwaway clones of head and base in an OS sandbox: it writes only there and in temp folders, with no network. After a fix, one call rechecks the open findings and reviews the code that changed since the reviewed head, twice at most; then the PR is held. A pass is exactly one verdict line that says pass, with no important finding. The diff ignores `.gitattributes` and `.gitmodules`, so a change cannot hide a file.
- A decision is one ADR file in the checkout. It ships with the next change.
- The plugin no longer installs `mattpocock-skills`: no skill here used it.

**Evidence.** The rule, the runs and their limits are on #200 and its PR. The reviewer caught 8 of 8 planted bugs in each of three runs, with no false alarm on 2 clean diffs. Sonnet 5.6 also caught 8, at about 20 times the cost.

**Rejected.** *Sonnet or the builder's model as reviewer:* one review would cost about as much as building a small change. *A sub-agent as reviewer:* it loads a full session's context, and the script could not prove that it ran. *Merging on green without the developer:* two reviews found 17 faults in the script, and most were dangerous only because it could merge.

**Consequences.** The developer's checkout is in use while a change is built. Where the sandbox is unavailable (native Windows), every PR is held. A pending ADR is an uncommitted file until the next change ships. `ship.sh` needs git 2.41 or newer.

**The way back:** revert this ADR's commit.
