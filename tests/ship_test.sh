#!/usr/bin/env bash
# ship.sh against a fake gh, a fake reviewer and a local bare origin. No network. Exit 0 only when every case holds.
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE
root=$(cd "$(dirname "$0")/.." && pwd); ship=$root/plugin/skills/intent-conversation/ship.sh
t=$(mktemp -d "${TMPDIR:-/tmp}/shiptest.XXXXXX") || exit 1; trap 'rm -rf "$t"' EXIT
mkdir -p "$t/bin"
export GIT_CONFIG_GLOBAL=$t/gitconfig GIT_CONFIG_NOSYSTEM=1
git config --file "$t/gitconfig" user.name Dev; git config --file "$t/gitconfig" user.email dev@localhost
git config --file "$t/gitconfig" color.ui always; git config --file "$t/gitconfig" init.defaultBranch main

# The fake keeps one file per fact in $GHS and answers what each --jq expression would print.
cat >"$t/bin/gh" <<'FAKE'
#!/usr/bin/env bash
s=$GHS; echo "$*" >>"$s/log"; k="$1 $2"; num=${3:-}
[ "$(cat "$s/fail" 2>/dev/null)" != "$k" ] || { rm "$s/fail"; echo "fake gh: $k failed" >&2; exit 1; }
arg() { local w=$1 p=""; shift; for a in "$@"; do [ "$p" != "$w" ] || { echo "$a"; return; }; p=$a; done; }
prbase() { cat "$s/prbase" 2>/dev/null || echo main; }
prhead() { cat "$s/merged" 2>/dev/null || cat "$s/fork" 2>/dev/null || git -C "$s/origin.git" rev-parse "refs/heads/$(cat "$s/pr")" 2>/dev/null; }
case $k in
  "issue list") [ ! -f "$s/issue" ] || echo "4 $(cat "$s/issue")" ;;
  "issue create") arg --title "$@" >"$s/issue"; cat "$(arg --body-file "$@")" >"$s/ibody"; echo x >>"$s/issues"; echo "https://github.com/o/r/issues/$((3 + $(wc -l <"$s/issues")))" ;;
  "issue view") case $(arg --json "$@") in title) cat "$s/issue" ;; state) echo OPEN ;; comments) cat "$s/icomments" 2>/dev/null ;; labels) tr '\n' ' ' <"$s/ilabels" 2>/dev/null ;; *) cat "$s/issue" "$s/ibody" ;; esac; exit 0 ;;
  "issue comment") cat "$(arg --body-file "$@")" >>"$s/icomments" ;;
  "issue edit") arg --add-label "$@" >>"$s/ilabels" ;;
  "pr list") b=$(arg --base "$@"); [ -f "$s/pr" ] && [ "$(arg --head "$@")" = "$(cat "$s/pr")" ] && [ "${b:-$(prbase)}" = "$(prbase)" ] || exit 0
    [ -f "$s/merged" ] || echo 5 ;;
  "pr create") rm -f "$s/plabels"; arg --head "$@" >"$s/pr"; arg --base "$@" >"$s/prbase"; cat "$(arg --body-file "$@")" >"$s/prbody"; echo https://github.com/o/r/pull/5 ;;
  "pr edit") [ -z "$(arg --remove-label "$@")" ] || rm -f "$s/plabels"; l=$(arg --add-label "$@"); [ -z "$l" ] || echo "$l" >>"$s/plabels"; f=$(arg --body-file "$@"); [ -z "$f" ] || cat "$f" >"$s/prbody" ;;
  "pr comment") cat "$(arg --body-file "$@")" >>"$s/pcomments" ;;
  "pr checks") cat "$s/ci" ;;
  "pr view") st=OPEN; [ ! -f "$s/merged" ] || { st=MERGED; [ ! -f "$s/failmerged" ] || { rm "$s/failmerged"; exit 1; }; }
    case $(arg --json "$@") in state) echo $st ;; headRefOid) prhead ;; labels) tr '\n' ' ' <"$s/plabels" 2>/dev/null ;; url) echo https://github.com/o/r/pull/5 ;;
      *isCross*) echo "$st $(cat "$s/pr") $(prhead) $(prbase) $([ -f "$s/fork" ] && echo true || echo false)" ;; *) echo "$st $(cat "$s/pr") $(prhead) $(prbase)" ;; esac; exit 0 ;;
  "pr merge") h=$(prhead); [ "$(arg --match-head-commit "$@")" = "$h" ] || exit 1
    git -C "$s/origin.git" update-ref "refs/heads/$(prbase)" "$h"; echo "$h" >"$s/merged"
    [ ! -f "$s/late" ] || git -C "$s/origin.git" update-ref "refs/heads/$(cat "$s/pr")" "$(cat "$s/late")" ;;
esac
FAKE
# The fake reviewer answers with $GHS/review, one file per call when there are several (review1, review2, ...).
cat >"$t/bin/claude" <<'FAKE'
#!/usr/bin/env bash
cat >"$GHS/prompt"; find . -type f -path '*/objects/*' -links +1 >>"$GHS/shared"; echo x >>"$GHS/reviews"; c=$(wc -l <"$GHS/reviews" | tr -d ' ')
if [ -f "$GHS/review$c" ]; then cat "$GHS/review$c"; else cat "$GHS/review"; fi
FAKE
chmod +x "$t/bin/gh" "$t/bin/claude"
export PATH=$t/bin:$PATH SHIP_POLL=0 SHIP_NO_CI=0 SHIP_LIMIT=60

# one prepared repo, copied for each case: a gate on origin, green CI and a passing reviewer
mkdir "$t/seed"; echo green >"$t/seed/ci"; echo 'verdict: pass' >"$t/seed/review"
git init -q --bare -b main "$t/seed/origin.git"; git init -q -b main "$t/seed/w"; cd "$t/seed/w" || exit 1
git config core.autocrlf false; git remote add origin ../origin.git; mkdir tests docs docs/adr
printf '**Base branch:** `main`\n\n**Test command:** `sh t.sh`\n' >AGENTS.md; echo 'grep -q good app' >t.sh; echo good >app
sed "s/^LANE_HOLD=.*/LANE_HOLD='^tests\/validate\\\\.sh\$'/" "$root/plugin/templates/new-project/files/tests/validate.sh" >tests/validate.sh
echo a >docs/a.md; git add -A; git commit -qm base; git push -q -u origin main || exit 1
new() { GHS=$t/$1; export GHS; cp -R "$t/seed" "$GHS"; cd "$GHS/w" || exit 1; }
go() { out=$(bash "$ship" "$@" 2>&1); rc=$?; }
spec() { printf 'Add x; $(touch pwned) `y`\n\n**Problem.** none\n\n--- words\nplease add "x" $HOME\n' >"$GHS/spec"; }
finding() { printf 'app:1 | important | bug | x is wrong\nverdict: fail\n'; }
ok() {  # ok <label> <command...>
  local l=$1; shift
  if "$@"; then echo "ship ok: $l"; else echo "ship FAIL: $l"; printf '%s\n' "$out" | sed 's/^/    /' | tail -12; fi
}
has() { grep -qF -- "$2" "$GHS/$1" 2>/dev/null; }
says() { [[ $out == *"$1"* ]]; }
merged() { [ -f "$GHS/merged" ]; }
land() { echo 'merge 5' >"$GHS/yes"; go --merge 5 --spec "$GHS/yes"; }
ready() { unmerged && says 'Needs you: PR #5 https://github.com/o/r/pull/5 is ready' && says 'say "merge 5"'; }
held() { unmerged && says 'Needs you: PR #5 https://github.com/o/r/pull/5 is held (' && has plabels flagged-risk; }
ship_x() { spec; echo "${1:-good x}" >app; go --spec "$GHS/spec" -- app; }
unmerged() { [ ! -f "$GHS/merged" ] && ! grep -q '^pr merge' "$GHS/log"; }
count() { [ "$(wc -l <"$GHS/$1" 2>/dev/null | tr -d ' ')" = "$2" ]; }

case_happy() {
  new happy; spec; echo 'good x' >app; echo note >stray; echo d >docs/adr/0001-d.md
  go --spec "$GHS/spec" --check 'grep x app' -- app
  ok 'a clean change ends at a ready PR, not a merge' ready
  ok 'the approval holds the words verbatim' has icomments 'please add "x" $HOME'
  ok 'the approval comment comes before the label' [ "$(grep -nE '^issue (comment|edit)' "$GHS/log" | head -1 | cut -d' ' -f2)" = comment ]
  ok 'a title never runs as code' [ ! -e pwned ]
  ok 'the reviewer shares no file with the developer (.git hardlinks)' eval '[ -f "$GHS/shared" ] && [ ! -s "$GHS/shared" ]'
  ok 'the PR body carries the proof' has prbody 'good x'
  ok 'an unnamed file is left out, and named' says 'left out (not named after --): stray'
  ok 'the reviewer gets the diff, the issue and the contract' eval 'has prompt "+good x" && has prompt "**Problem.** none" && has prompt "**Test command:**"'
  land; ok '"merge 5" merges it, and the words are on record' eval 'merged && has pcomments "merge 5"'
  ok 'the pending ADR shipped with the change' git cat-file -e origin/main:docs/adr/0001-d.md
  ok 'the checkout is back on main with the branch gone' eval '[ "$(git branch --format="%(refname:short)")" = main ] && [ -z "$(git ls-remote origin "refs/heads/t4-*")" ]'
}
case_held() {
  new held; spec; echo '# x' >>tests/validate.sh; go --spec "$GHS/spec" -- tests/validate.sh; ok 'a held path is a held PR' held
  go --merge 5 --spec /dev/null; ok '--merge without words does nothing' unmerged
  for w in 'looks fine' 'merge 55' 'should I merge 5?' "don't merge 5 yet" 'never merge 5' 'dont merge 5' 'you cannot merge 5' 'wait for Bob before you merge 5' $'merge 5\nno, wait'; do echo "$w" >"$GHS/no"; go --merge 5 --spec "$GHS/no"; ok "--merge on '${w//$'\n'/ }' does nothing" unmerged; done
  echo 'Yes, please merge PR #5.' >"$GHS/yes"; go --merge 5 --spec "$GHS/yes"
  ok 'the whole instruction merges it, and prints why it was held' eval 'merged && says "held because: flagged: yes"'
}
case_recheck() {  # --merge trusts nothing from the run before it
  new recheck; ship_x; echo red >"$GHS/ci"; land; ok '--merge on red CI does nothing' unmerged
  echo green >"$GHS/ci"; echo dev >"$GHS/prbase"; land; ok 'nor into another base' unmerged; echo main >"$GHS/prbase"
  git commit -q --allow-empty -m sneaked; git push -q origin HEAD; land; ok 'nor on a head that ship.sh did not prove' eval 'unmerged && says "did not prove"'
  git push -q -f origin HEAD~1:"$(git branch --show-current)"
  git push -q origin "$(git commit-tree -p origin/main -m moved 'origin/main^{tree}'):refs/heads/main"; land; ok 'nor when the base moved' eval 'unmerged && says "main moved"'
}
case_foreign() {
  new foreign; echo patch >"$GHS/pr"; git push -q origin main:refs/heads/patch; land; ok '--merge on a PR that ship.sh did not open does nothing' unmerged
}
case_fork() {
  new fork; ship_x; git rev-parse HEAD >"$GHS/fork"; land; ok '--merge on a PR from a fork does nothing' eval 'unmerged && says fork'
}
case_contract() {
  new contract; spec; sed 's/sh t.sh/true/' AGENTS.md >a && mv a AGENTS.md; go --spec "$GHS/spec" -- AGENTS.md; ok 'a changed Test command is held' held
}
case_red() {
  new red; echo red >"$GHS/ci"; ship_x; ok 'red CI is a stop' eval 'unmerged && [ $rc = 1 ] && ! says "Needs you"'
  echo green >"$GHS/ci"; go; ok 'a rerun without arguments goes on' ready; ok 'it does not review the same diff again' count reviews 1
}
case_noci() { new noci; echo none >"$GHS/ci"; ship_x; ok 'no CI is a hold' held; land; ok 'and --merge does not take it for green' unmerged; }
case_pending() { new pending; echo pending >"$GHS/ci"; SHIP_LIMIT=0 ship_x; ok 'CI that still runs is said so' eval 'ready && says "once CI is green"'; land; ok 'and --merge waits for it' unmerged; }
case_gate() {
  new gate; ship_x bad; ok 'a red gate pushes nothing' eval '[ $rc = 1 ] && [ ! -f "$GHS/pr" ] && [ "$(git ls-remote --heads origin | wc -l | tr -d " ")" = 1 ]'
}
case_findings() {
  new findings; finding >"$GHS/review1"; ship_x
  ok 'an important finding stops before the push' eval '[ $rc = 1 ] && says "x is wrong" && [ ! -f "$GHS/pr" ]'
  echo 'good z' >app; go -- app; ok 'after the fix the PR is ready' ready; ok 'the recheck gets the old findings and the severity rule' eval 'has prompt "x is wrong" && has prompt "is \`important\` only when"'
}
case_disputed() {
  new disputed; finding >"$GHS/review"; ship_x; go; ok 'an unfixed finding is held, with no new review' eval 'held && count reviews 1'
  land; ok '--merge prints the open finding first' eval 'merged && says "x is wrong"'
}
case_unheld() {
  new unheld; finding >"$GHS/review"; ship_x; go; echo 'verdict: pass' >"$GHS/review"; echo 'good z' >app; go -- app
  ok 'a held PR that is fixed is ready, without the hold label' eval 'ready && [ ! -s "$GHS/plabels" ]'
}
case_cap() {
  new cap; finding >"$GHS/review"; ship_x 'good 1'; for k in 2 3 4; do echo "good $k" >app; go -- app; done
  ok 'three failed reviews are a hold, and there is no fourth' eval 'held && says "x is wrong" && count reviews 3'
}
odd() {  # odd <case> <review>: none of these is a pass, not even after a rerun
  new "$1"; printf '%s\n' "$2" >"$GHS/review"; ship_x; go; ok "a review that says '${2//$'\n'/ / }' is not a pass" eval 'unmerged && ! says "is ready"'
}
case_passes() {
  new passes; printf 'app:1 | nit | bug | y\n\n**Verdict: pass**\n' >"$GHS/review"; ship_x; ok 'a clean pass with a nit is ready, and the nit is shown' eval 'ready && says "| bug | y"'
}
case_second() {
  new second; spec; echo '# x' >>tests/validate.sh; go --spec "$GHS/spec" -- tests/validate.sh; echo 'good x' >app
  printf 'Add y\n\n**Problem.** y\n--- words\nalso add y\n' >"$GHS/spec2"; go --spec "$GHS/spec2" -- app
  ok 'a second request on a held branch never ships under the first approval' eval '[ $rc = 1 ] && says "another request" && ! git show HEAD:app | grep -q x'
  git switch -q -c y; go --spec "$GHS/spec2" -- app
  ok 'nor from a branch cut from it' eval '[ $rc = 1 ] && says "the work of issue #4" && ! has icomments "also add y"'
  git branch -q -D "$(git branch --list 't4-*' --format='%(refname:short)')"; go --spec "$GHS/spec2" -- app; ok 'not even when the held branch is gone' eval '[ $rc = 1 ] && says "the work of issue #4"'
  git switch -q main; go --spec "$GHS/spec2" -- app
  ok 'from the base it gets its own issue, approval and branch' eval 'ready && has icomments "also add y" && ! git diff --name-only origin/main HEAD | grep -q validate && git log -1 --format=%s | grep -q "(#5)"'
}
case_index() {
  new index; spec; mkdir sub; echo 'good x' >sub/x; echo top >x; echo KEY=1 >.env; git add .env; cd sub; go --spec "$GHS/spec" -- x; cd ..
  ok 'a staged file that is not named is not shipped, and is reported' eval 'ready && ! git cat-file -e HEAD:.env && says ".env" && [ "$(git diff --cached --name-only)" = .env ]'
  ok 'a path after -- is read from the current directory' eval 'git cat-file -e HEAD:sub/x && ! git cat-file -e HEAD:x'
}
case_delta() {
  new delta; finding >"$GHS/review1"; ship_x 'good first'; echo 'unseen code' >extra; go -- app extra
  ok 'code changed since the reviewed head is reviewed, and only that' eval 'has prompt "+unseen code" && ! has prompt "+good first" && has prompt "Find bugs"'
}
case_attrs() {
  new attrs; spec; printf '* -diff\n' >.gitattributes; sed 's/sh t.sh/true/' AGENTS.md >a && mv a AGENTS.md; echo 'good hidden' >app; printf 'a\0b' >blob
  go --spec "$GHS/spec" -- AGENTS.md app blob .gitattributes; ok '.gitattributes cannot hide a changed Test command' held
  ok 'nor a file from the reviewer; a real binary is named as one' eval 'has prompt "+good hidden" && has prompt "b/blob differ"'
}
case_submodule() {
  new submodule; spec; git update-index --add --cacheinfo "160000,$(git rev-parse HEAD),lib"; printf '[submodule "lib"]\n\tpath = lib\n\turl = ../lib\n\tignore = all\n' >.gitmodules; git add .gitmodules; git commit -qm lib; git push -q origin main
  new_lib=$(git commit-tree -m lib 'HEAD^{tree}'); git switch -q -c bump; git update-index --cacheinfo "160000,$new_lib,lib"; git commit -qm bump; echo 'good x' >app; go --spec "$GHS/spec" -- app
  ok 'ignore = all in .gitmodules hides no submodule bump from the reviewer' has prompt "+Subproject commit $new_lib"
}
case_otherbase() {
  new otherbase; git switch -q -c feat; echo feat >"$GHS/pr"; echo dev >"$GHS/prbase"; ship_x; ok 'a PR of this branch into another base is not touched' eval 'ready && has log "pr create --base main"'
}
case_kept() {  # only a branch that ship.sh created is its to delete
  new kept; git switch -q -c dev; git push -q origin dev; ship_x; land; ok 'merging a branch that ship.sh did not create keeps it' eval 'merged && [ -n "$(git ls-remote origin refs/heads/dev)" ] && git rev-parse -q --verify refs/heads/dev >/dev/null'
}
case_late() {
  new late; ship_x; git push -q origin "$(git commit-tree -p HEAD -m later 'HEAD^{tree}'):refs/keep/later"; git ls-remote origin refs/keep/later | cut -f1 >"$GHS/late"
  land; ok 'a remote branch that moved after the merge is kept' eval 'merged && [ -n "$(git ls-remote origin "refs/heads/t4-*")" ]'
}
case_unread() {
  new unread; ship_x; touch "$GHS/failmerged"; land; ok 'a merge that cannot be confirmed is a stop' eval 'merged && [ $rc = 1 ]'
  go; ok 'and the next run sees that it is merged' eval '[ $rc = 0 ] && says "PR #5 is merged"'
}
case_github() {  # the developer merged it in GitHub
  new github; ship_x; git rev-parse HEAD >"$GHS/merged"; git push -q origin HEAD:main; go; ok 'a PR merged in GitHub is reported, and nothing more ships' eval '[ $rc = 0 ] && says "PR #5 is merged"'
  echo 'good y' >app; go -- app; ok 'new edits after that merge are named as unshipped' eval '[ $rc = 1 ] && says "PR #5 is merged" && says "not in it: app"'
  git stash -q -u; git switch -q main; git pull -q; git stash pop -q; ok 'the advice brings them to the base' eval 'grep -q y app && [ "$(git branch --show-current)" = main ]'
}
case_files() {
  new files; spec; git rm -q docs/a.md; echo 'good x' >app; echo tmp >new; go --spec "$GHS/spec" -- docs/a.md app new; rm new; go -- new docs/a.md
  ok 'a deletion ships, committed before or not' eval 'ready && ! git cat-file -e HEAD:new && ! git cat-file -e HEAD:docs/a.md'
  go -- docs/a.md new; ok 'a file that was added and then deleted may still be named' ready
  echo t >staged; git add staged; rm staged; go -- staged; ok 'also when it was only staged' ready
  go -- nosuch; ok 'a file that never was is a stop' eval '[ $rc = 1 ] && says "no such file: nosuch"'
}
case_words() {
  new words; printf 'Add x\n\nbody\n' >"$GHS/spec"; echo 'good x' >app; go --spec "$GHS/spec" -- app
  ok 'no words, no issue' eval '[ $rc = 1 ] && [ ! -f "$GHS/issue" ]'
  echo 'filed by hand' >"$GHS/issue"; go --issue 4 -- app; ok 'an unapproved issue is not built' eval '[ $rc = 1 ] && says "not approved"'
}
again() {  # again <gh command that fails once>
  new "again-${1// /-}"; echo "$1" >"$GHS/fail"; ship_x; first=$rc; [ "$1" != 'issue comment' ] || ok 'a failed approval comment leaves no label' [ ! -f "$GHS/ilabels" ]
  if [ "$1" = 'issue comment' ]; then echo 'issue view' >"$GHS/fail"; go --spec "$GHS/spec" -- app; ok 'an unreadable issue is a stop, not a second issue' eval '[ $rc = 1 ] && count issues 1'
    git stash -q; git switch -q main; git stash pop -q; go --spec "$GHS/spec" -- app; ok 'nor does the same text from the base branch file one' eval '[ $rc = 1 ] && count issues 1 && says "git switch t4-"'
    git stash -q; git switch -q -; git stash pop -q; fi
  go --spec "$GHS/spec" -- app
  ok "after '$1' fails, the same command finishes with one issue and one approval" eval '[ $first = 1 ] && ready && count issues 1 && [ "$(grep -c "Approved by" "$GHS/icomments")" = 1 ]'
}
moved() { git clone -q ../origin.git "$GHS/o" && (cd "$GHS/o" && echo "$2" >"$1" && git add -A && git commit -qm other && git push -q); }   # moved <file> <text>: a new commit on origin/main
case_stale() {
  new stale; moved other other; echo KEY=1 >.env; git add .env; ship_x
  ok 'a staged file that blocks the base merge is a stop, and stays staged' eval '[ $rc = 1 ] && says ".env" && [ "$(git diff --cached --name-only)" = .env ]'
  ok 'the advice is a command' says 'git stash push --staged'; git stash push -q --staged; go -- app; ok 'which works' eval 'ready && git cat-file -e HEAD:other'
  git stash pop -q; ok 'and brings the file back' [ "$(cat .env)" = KEY=1 ]
}
case_conflict() {
  new conflict; moved app 'good other'; ship_x
  ok 'a conflict with the base leaves no half merge' eval '[ $rc = 1 ] && says "conflicts" && [ ! -f .git/MERGE_HEAD ] && [ "$(cat app)" = "good x" ]'
  git merge -q origin/main >/dev/null 2>&1; echo 'good both' >app; git add app; go -- app
  ok 'a resolved merge that is not committed is left alone' eval '[ $rc = 1 ] && says "is in progress (MERGE_HEAD)" && [ -f .git/MERGE_HEAD ] && [ "$(cat app)" = "good both" ]'
  git commit -qm merged; go; ok 'and ships once it is committed' eval 'ready && git show HEAD:app | grep -q both'
}

# every case has its own repo, so they run side by side; a case that prints no result counts as a failure
i=0
run() { i=$((i + 1)); (exec >"$t/out$i" 2>&1; "$@"; echo "$SECONDS s" >"$t/done$i") & names[i]="$*"; }
for c in $(declare -F | sed -n 's/^declare -f case_//p'); do run "case_$c"; done
i0=$i; while IFS= read -r l; do run odd "odd$((i - i0))" "$(printf -- "$l")"; done <<'ODD'

looks good to me
a | important | bug | y\nverdict: pass
a | Important | bug | y\nverdict: pass
verdict: fail\nverdict: pass
verdict: fail - x\nverdict: pass
- verdict: fail\nverdict: pass
**Verdict:** fail\nverdict: pass
a | important (regression) | bug | y\nverdict: pass
verdict: pass, with one doubt
verdict: pass\nverdict: pass
ODD
for f in 'issue comment' 'pr create'; do run again "$f"; done
while [ "$(ls "$t"/done* 2>/dev/null | wc -l)" -lt $i ] && [ $SECONDS -lt "${SHIP_TEST_LIMIT:-300}" ]; do sleep 1; done
cat "$t"/out*; [ -z "${SHIP_TEST_TIMES:-}" ] || for k in $(seq 1 $i); do echo "${names[k]}: $(cat "$t/done$k" 2>/dev/null)"; done
for k in $(seq 1 $i); do [ -f "$t/done$k" ] || { echo "ship FAIL: '${names[k]}' did not finish in $SECONDS s"; late=1; }; done
[ -z "${late:-}" ] || { kill $(jobs -p); sleep 1; } 2>/dev/null
bad=$(cat "$t"/out* | grep -c '^ship FAIL'); for o in "$t"/out*; do grep -q '^ship ' "$o" || bad=$((bad + 1)); done
echo "$(cat "$t"/out* | grep -c '^ship ') ship checks, $bad unexpected, $SECONDS s"; [ "$bad" = 0 ] && [ -z "${late:-}" ]
