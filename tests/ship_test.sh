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
case $k in
  "issue list") [ ! -f "$s/issue" ] || echo "4 $(cat "$s/issue")" ;;
  "issue create") arg --title "$@" >"$s/issue"; cat "$(arg --body-file "$@")" >"$s/ibody"; echo x >>"$s/issues"; echo https://github.com/o/r/issues/4 ;;
  "issue view") case $(arg --json "$@") in title) cat "$s/issue" ;; comments) cat "$s/icomments" 2>/dev/null ;; labels) tr '\n' ' ' <"$s/ilabels" 2>/dev/null ;; *) cat "$s/issue" "$s/ibody" ;; esac; exit 0 ;;
  "issue comment") cat "$(arg --body-file "$@")" >>"$s/icomments" ;;
  "issue edit") arg --add-label "$@" >>"$s/ilabels" ;;
  "pr list") [ ! -f "$s/pr" ] || [ -f "$s/merged" ] || echo 5 ;;
  "pr create") arg --head "$@" >"$s/pr"; cat "$(arg --body-file "$@")" >"$s/prbody"; echo https://github.com/o/r/pull/5 ;;
  "pr edit") l=$(arg --add-label "$@"); [ -z "$l" ] || echo "$l" >>"$s/plabels"; f=$(arg --body-file "$@"); [ -z "$f" ] || cat "$f" >"$s/prbody" ;;
  "pr comment") cat "$(arg --body-file "$@")" >>"$s/pcomments" ;;
  "pr checks") cat "$s/ci" ;;
  "pr view") h=$(git -C "$s/origin.git" rev-parse "refs/heads/$(cat "$s/pr")" 2>/dev/null); st=OPEN; [ ! -f "$s/merged" ] || st=MERGED
    case $(arg --json "$@") in state) echo $st ;; headRefOid) echo "$h" ;; labels) tr '\n' ' ' <"$s/plabels" 2>/dev/null ;; url) echo https://github.com/o/r/pull/5 ;; *) echo "$st $(cat "$s/pr") $h main" ;; esac; exit 0 ;;
  "pr merge") h=$(git -C "$s/origin.git" rev-parse "refs/heads/$(cat "$s/pr")"); [ "$(arg --match-head-commit "$@")" = "$h" ] || exit 1
    git -C "$s/origin.git" update-ref refs/heads/main "$h"; echo "$num" >"$s/merged" ;;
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
unmerged() { [ ! -f "$GHS/merged" ] && ! grep -q '^pr merge' "$GHS/log"; }
count() { [ "$(wc -l <"$GHS/$1" 2>/dev/null | tr -d ' ')" = "$2" ]; }

case_happy() {
  new happy; spec; echo 'good x' >app; echo note >stray; echo d >docs/adr/0001-d.md
  go --spec "$GHS/spec" --check 'grep x app' -- app
  ok 'a clean change merges' merged
  ok 'the approval holds the words verbatim' has icomments 'please add "x" $HOME'
  ok 'the approval comment comes before the label' [ "$(grep -nE '^issue (comment|edit)' "$GHS/log" | head -1 | cut -d' ' -f2)" = comment ]
  ok 'a title never runs as code' [ ! -e pwned ]
  ok 'the reviewer shares no file with the developer (.git hardlinks)' eval '[ -f "$GHS/shared" ] && [ ! -s "$GHS/shared" ]'
  ok 'the pending ADR ships with the change' git cat-file -e origin/main:docs/adr/0001-d.md
  ok 'the PR body carries the proof' has prbody 'good x'
  ok 'an unnamed file is left out, and named' says 'left out (not named after --): stray'
  ok 'the checkout is back on main with the branch gone' [ "$(git branch --format='%(refname:short)')" = main ]
  ok 'the reviewer gets the diff, the issue and the contract' eval 'has prompt "+good x" && has prompt "**Problem.** none" && has prompt "**Test command:**"'
}
case_held() {
  new held; spec; echo '# x' >>tests/validate.sh; go --spec "$GHS/spec" -- tests/validate.sh
  ok 'a held path is not merged' unmerged; ok 'it gets the hold label' has plabels flagged-risk; ok 'it asks the developer' says 'Needs you: PR #5'
  go --merge 5 --spec /dev/null; ok '--merge without words does nothing' unmerged
  for w in 'looks fine' 'merge 55' 'should I merge 5?' "don't merge 5 yet"; do echo "$w" >"$GHS/no"; go --merge 5 --spec "$GHS/no"; ok "--merge on '$w' does nothing" unmerged; done
  echo 'OK, merge #5' >"$GHS/yes"; echo red >"$GHS/ci"; go --merge 5 --spec "$GHS/yes"; ok '--merge on red CI does nothing' unmerged
  echo green >"$GHS/ci"; go --merge 5 --spec "$GHS/yes"; ok '--merge with words on green merges' merged; ok 'the checkoff is on record' has pcomments 'merge #5'
}
case_contract() {
  new contract; spec; sed 's/sh t.sh/true/' AGENTS.md >a && mv a AGENTS.md; go --spec "$GHS/spec" -- AGENTS.md
  ok 'a changed Test command is held' unmerged
}
case_red() {
  new red; spec; echo 'good x' >app; echo red >"$GHS/ci"; go --spec "$GHS/spec" -- app
  ok 'red CI stops the merge' eval 'unmerged && [ $rc = 1 ]'
  echo green >"$GHS/ci"; go; ok 'a rerun without arguments goes on and merges' merged; ok 'it does not review the same diff again' count reviews 1
}
case_noci() {
  new noci; spec; echo 'good x' >app; echo none >"$GHS/ci"; go --spec "$GHS/spec" -- app
  ok 'no CI is a hold' eval 'unmerged && has plabels flagged-risk'
}
case_pending() {
  new pending; spec; echo 'good x' >app; echo pending >"$GHS/ci"; SHIP_LIMIT=0 go --spec "$GHS/spec" -- app
  ok 'pending CI ends with exit 3, not a merge' eval 'unmerged && [ $rc = 3 ]'
}
case_gate() {
  new gate; spec; echo bad >app; go --spec "$GHS/spec" -- app
  ok 'a red gate pushes nothing' eval '[ $rc = 1 ] && [ ! -f "$GHS/pr" ] && [ "$(git ls-remote --heads origin | wc -l | tr -d " ")" = 1 ]'
}
case_findings() {
  new findings; spec; echo 'good x' >app
  finding >"$GHS/review1"; go --spec "$GHS/spec" -- app
  ok 'an important finding stops before the push' eval '[ $rc = 1 ] && says "x is wrong" && [ ! -f "$GHS/pr" ]'
  echo 'good z' >app; go -- app; ok 'after the fix it merges' merged; ok 'the recheck gets the old findings only' eval 'has prompt "Report nothing new." && has prompt "is \`important\` only when"'
}
case_disputed() {
  new disputed; spec; echo 'good x' >app; finding >"$GHS/review"; go --spec "$GHS/spec" -- app; go
  ok 'an unfixed finding is held, with no new review' eval 'unmerged && has plabels flagged-risk && count reviews 1'
}
case_cap() {
  new cap; spec; finding >"$GHS/review"; echo 'good 1' >app; go --spec "$GHS/spec" -- app
  echo 'good 2' >app; go -- app; echo 'good 3' >app; go -- app
  echo 'good 4' >app; go -- app
  ok 'three failed reviews are a hold, and there is no fourth' eval 'unmerged && says "x is wrong" && has plabels flagged-risk && count reviews 3'
}
odd() {  # odd <case> <review>
  new "$1"; spec; echo 'good x' >app; printf '%s\n' "$2" >"$GHS/review"; go --spec "$GHS/spec" -- app
  ok "a review that says '${2:0:16}' never merges" unmerged
  [ "$1" = mixed ] || [ "$1" = capital ] || ok "a review without a verdict ('${2:0:16}') is a hold" has plabels flagged-risk
}
case_docs() {
  new docs; spec; echo b >>docs/a.md; go --spec "$GHS/spec" -- docs/a.md
  ok 'a docs-only change merges without a review' eval 'merged && [ ! -f "$GHS/reviews" ]'
}
case_docsplus() {
  new docsplus; spec; echo b >>docs/a.md; echo 'good x' >app; go --spec "$GHS/spec" -- docs/a.md app
  ok 'docs plus code is reviewed' count reviews 1
}
case_words() {
  new words; printf 'Add x\n\nbody\n' >"$GHS/spec"; echo 'good x' >app; go --spec "$GHS/spec" -- app
  ok 'no words, no issue' eval '[ $rc = 1 ] && [ ! -f "$GHS/issue" ]'
  go --file-only --spec "$GHS/spec"; ok '--file-only files and approves nothing' eval 'count issues 1 && [ ! -f "$GHS/ilabels" ]'
  go --issue 4 -- app; ok 'an unapproved issue is not built' eval 'unmerged && says "not approved"'
}
again() {  # again <gh command that fails once>
  new "again-${1// /-}"; spec; echo 'good x' >app; echo "$1" >"$GHS/fail"; go --spec "$GHS/spec" -- app
  first=$rc; [ "$1" != 'issue comment' ] || ok 'a failed approval comment leaves no label' [ ! -f "$GHS/ilabels" ]
  go --spec "$GHS/spec" -- app
  ok "after '$1' fails, the same command finishes with one issue and one approval" eval '[ $first = 1 ] && merged && count issues 1 && [ "$(grep -c "Approved by" "$GHS/icomments")" = 1 ]'
}
case_stale() {
  new stale; spec; git clone -q ../origin.git "$GHS/o" && (cd "$GHS/o" && echo other >other && git add -A && git commit -qm other && git push -q)
  echo 'good x' >app; go --spec "$GHS/spec" -- app
  ok 'a stale base is merged in first' eval 'merged && git cat-file -e origin/main:other'
}

# every case has its own repo, so they run side by side; a case that prints no result counts as a failure
i=0
run() { i=$((i + 1)); (exec >"$t/out$i" 2>&1; "$@"; echo "$SECONDS s" >"$t/done$i") & names[i]="$*"; }
for c in happy held contract red noci pending gate findings disputed cap docs docsplus words stale; do run "case_$c"; done
run odd silent ''; run odd prose 'looks good to me'; run odd mixed $'a | important | bug | y\nverdict: pass'; run odd capital $'a | Important | bug | y\nverdict: pass'
for f in 'issue comment' 'pr create' 'pr merge'; do run again "$f"; done
while [ "$(ls "$t"/done* 2>/dev/null | wc -l)" -lt $i ] && [ $SECONDS -lt "${SHIP_TEST_LIMIT:-300}" ]; do sleep 1; done
cat "$t"/out*
for k in $(seq 1 $i); do [ -f "$t/done$k" ] || { echo "ship FAIL: '${names[k]}' did not finish in $SECONDS s"; late=1; }; done
[ -z "${late:-}" ] || { kill $(jobs -p); sleep 1; } 2>/dev/null
bad=$(cat "$t"/out* | grep -c '^ship FAIL'); for o in "$t"/out*; do grep -q '^ship ' "$o" || bad=$((bad + 1)); done
echo "$(cat "$t"/out* | grep -c '^ship ') ship checks, $bad unexpected, $SECONDS s"; [ "$bad" = 0 ] && [ -z "${late:-}" ]
