# One session builds, one script ships

**Issue:** #200 · **Status:** proposed; accepted when the developer merges its PR · amends ADR 0009 (`dispatch` by default, its QC and merge steps) and ADR 0010 (who runs the review and the recheck).

**Context.** A 2.0 change cost 2.7x to 4.0x its worker alone. Half of that was an orchestrator that spent 37-50 model requests on fixed `gh`, `git` and `herdr` steps.

**Decision.**

- The session that takes a request builds it, in the developer's checkout, on a branch. `dispatch` runs only when the developer asks for parallel or background work, and its workers ship the same way.
- `ship.sh` does every fixed step, from the issue to the merge or the hold. It can be run again after any stop, a merge it could not confirm included. A branch carries one request: other spec text on it is a stop. It commits only the named files and pending ADRs. What it cannot establish (no `flagged:` line, no verdict, no CI) is a hold. A held PR merges only when the developer's whole message is the instruction ("merge 5"): an allow-list, because no list of refusals is complete.
- One review per change, by a fresh Haiku 5.5 with the diff, the issue and `AGENTS.md` in its prompt. It works on throwaway clones of head and base in an OS sandbox: it writes only there and in temp folders, with no network. After a fix, one call rechecks the open findings and reviews the code that changed since the reviewed head, twice at most; then the PR is held. The diff ignores `.gitattributes`, so a change cannot hide a file. Only a diff of plain `.md` files under `docs/` and `README.md` skips the review.
- A decision is one ADR file in the checkout. It ships with the next change.
- The plugin no longer installs `mattpocock-skills`: no skill here used it.

**Evidence.** The rule, the runs and their limits are on #200 and its PR. The reviewer caught 8 of 8 planted bugs in each of three runs, with no false alarm on 2 clean diffs. Sonnet 5.6 also caught 8, at about 20 times the cost.

**Rejected.** *Sonnet or the builder's model as reviewer:* one review would cost about as much as building a small change. *A sub-agent as reviewer:* it loads a full session's context, and the script could not prove that it ran.

**Consequences.** The developer's checkout is in use while a change is built. Where the sandbox is unavailable (native Windows), every change that needs a review is held. A pending ADR is an uncommitted file until the next change ships. `ship.sh` needs git 2.41 or newer.

**The way back:** revert this ADR's commit.
