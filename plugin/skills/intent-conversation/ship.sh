#!/usr/bin/env bash
# ship.sh: every fixed step between a finished change and a reviewed PR (ADR 0011). It merges only with --merge.
#
#   ship.sh --spec - [--check '<command>']... [-- <file>...]   ship the change (stdin: see below)
#   ship.sh --issue <n> [--spec -] [--check ...] [-- <file>...]  the same, for an issue already filed
#   ship.sh [-- <file>...]                                     run again after a stop: it goes on where it stopped
#   ship.sh --merge <pr> --spec -                              merge it; their whole message must be "merge <pr>"
#
# The spec: line 1 is the title, then the issue body, then a line `--- words`, then the developer's words
# verbatim. With --issue or --merge the whole text is their words. A file path works in place of `-`.
#
# Order: issue, branch, approval comment, label, commit, merge the base in, checks, the base's gate, one review,
# push, PR, CI, then a `Needs you:` line: the PR is ready, or held with the reasons.
# Exit 0: ready, held or merged. 1: stopped, with the reason. 2: usage.
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE
export LC_ALL=C
MODEL=${SHIP_REVIEW_MODEL:-claude-haiku-5-5}
LIMIT=${SHIP_LIMIT:-540}      # seconds: end before the Bash tool's 10-minute cap
NO_CI=${SHIP_NO_CI:-120}      # seconds without any check before "no CI" is a hold
POLL=${SHIP_POLL:-10}
MAX_REVIEWS=3                 # the review and two rechecks (ADR 0010)

usage() { sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
stop() { echo "stopped: $1"; [ -z "${2:-}" ] || echo "next: $2"; exit 1; }
hold() { holds="$holds${holds:+; }$1"; }
none=$(git hash-object -t tree --stdin </dev/null)
# a diff that neither the user's config nor a .gitattributes in the change can alter or hide; a real binary still says so
gd() { git --attr-source="$none" --literal-pathspecs -c core.attributesFile=/dev/null diff --no-ext-diff --no-textconv --no-color --no-renames --ignore-submodules=none "$@"; }
dirty() { git status --porcelain --ignore-submodules=none "$@" | cut -c4- | head -20 | tr '\n' ' '; }

spec=""; issue=""; merge=""; checks=(); files=()
while [ $# -gt 0 ]; do
  case $1 in
    --spec|--issue|--check|--merge) [ $# -ge 2 ] || usage
      case $1 in --spec) spec=$2 ;; --issue) issue=${2#\#} ;; --check) checks+=("$2") ;; --merge) merge=${2#\#} ;; esac; shift 2 ;;
    --) shift; files=("$@"); break ;;
    *) usage ;;
  esac
done
[[ $issue$merge =~ ^[0-9]*$ ]] || usage

top=$(git rev-parse --show-toplevel 2>/dev/null) || stop "not in a git repo"
here=$PWD; cd "$top" || exit 1
gd HEAD HEAD >/dev/null 2>&1 || stop "ship.sh needs git 2.41 or newer, and a first commit"
base=$(sed -nE 's/^\*\*Base branch:\*\*[[:space:]]*`([^`]+)`.*/\1/p' AGENTS.md 2>/dev/null | head -1)
[ -n "$base" ] || stop "AGENTS.md has no **Base branch:** line" 'say "start a new project"'
work=$(mktemp -d "${TMPDIR:-/tmp}/ship.XXXXXX") || exit 1; trap 'rm -rf "$work"' EXIT
holds=""; : >"$work/text"
if [ "$spec" = - ]; then cat >"$work/text"; elif [ -n "$spec" ]; then (cd "$here" && cat -- "$spec") >"$work/text" || stop "cannot read $spec"; fi
tr -d '\r' <"$work/text" >"$work/t" && mv "$work/t" "$work/text"

for f in MERGE_HEAD rebase-merge rebase-apply CHERRY_PICK_HEAD REVERT_HEAD; do
  [ ! -e "$(git rev-parse --git-path $f)" ] || stop "a merge, rebase, cherry-pick or revert is in progress ($f): nothing was touched" "finish it and commit, then run this again"
done
# $state/<issue>/ is one request: spec, words (then approved), branch, created (the branch ship.sh made), tip, pr, head and holds (what it proved), and the review
state=$(git rev-parse --path-format=absolute --git-common-dir)/ship

# ---------- GitHub helpers ----------
add_label() {  # add_label issue|pr <n> <label>
  gh "$1" edit "$2" --add-label "$3" >/dev/null 2>&1 && return
  gh label create "$3" >/dev/null 2>&1; gh "$1" edit "$2" --add-label "$3" >/dev/null
}
ci() {  # green | red | pending | none, for the PR's head
  local s
  s=$(gh pr checks "$1" --json name,bucket --jq 'if length == 0 then "none"
    elif any(.[]; .bucket == "fail" or .bucket == "cancel") then "red"
    elif any(.[]; .name | startswith("gate")) and all(.[]; .bucket == "pass" or (.bucket == "skipping" and (.name | startswith("gate") | not))) then "green"
    else "pending" end' 2>/dev/null)
  echo "${s:-none}"
}
facts() {  # facts <pr>: p_state p_branch p_head p_base p_fork
  gh pr view "$1" --json state,headRefName,headRefOid,baseRefName,isCrossRepository \
    --jq '[.state, .headRefName, .headRefOid, .baseRefName, .isCrossRepository] | map(tostring) | join(" ")' >"$work/pr" || return 1
  read -r p_state p_branch p_head p_base p_fork <"$work/pr"; [ -n "$p_fork" ]
}
open_findings() { [ "$(cut -d" " -f1 "$st/verdict" 2>/dev/null)" != fail ] || head -40 "$st/review" | cut -c1-600; }

# ---------- merge, on the developer's words ----------
if [ -n "$merge" ]; then
  # the whole message is the instruction, or it is no checkoff: no list of refusals is ever complete
  words=$(tr -s '[:space:]' ' ' <"$work/text" | tr '[:upper:]' '[:lower:]' | sed 's/^ //; s/ $//')
  [[ $words =~ ^((yes|ok|please)[,.]?\ )*merge\ (pr\ )?#?$merge(\ please)?[.!]?$ ]] \
    || stop "the developer's whole message must be: merge $merge" "ask them to say exactly that"
  st=""; for d in "$state"/[0-9]*; do [ "$(cat "$d/pr" 2>/dev/null)" != "$merge" ] || st=$d; done
  [ -n "$st" ] || stop "ship.sh did not open PR #$merge from this checkout" "merge it in GitHub"
  facts "$merge" || stop "cannot read PR #$merge" "run the same command again"
  [ "$p_fork" = false ] || stop "PR #$merge comes from a fork"
  [ "$p_base" = "$base" ] || stop "PR #$merge goes into $p_base, not $base"
  [ "$p_head" = "$(cat "$st/head")" ] || stop "PR #$merge is at ${p_head:0:7}, which ship.sh did not prove" "run ship.sh again on $p_branch, then --merge"
  [ "$p_state" = OPEN ] || stop "PR #$merge is $p_state"
  git fetch -q origin "$base" "$p_head" || stop "cannot fetch origin"
  git merge-base --is-ancestor "origin/$base" "$p_head" || stop "$base moved since the checks ran" "run ship.sh again on $p_branch, then --merge"
  s=$(ci "$merge"); [ "$s" = green ] || stop "CI on PR #$merge is $s, not green"
  if [ -s "$st/holds" ]; then echo "held because: $(cat "$st/holds")"; open_findings; fi
  { echo "Checkoff by $(git config user.name) at $(date -u +%Y-%m-%dT%H:%M:%SZ):"; echo; cat "$work/text"; } >"$work/c"
  gh pr comment "$merge" --body-file "$work/c" >/dev/null || stop "the checkoff comment failed: not merged"
  gh pr merge "$merge" --squash --match-head-commit "$p_head" >"$work/out" 2>&1 || { tail -3 "$work/out"; stop "gh did not merge PR #$merge"; }
  facts "$merge" && [ "$p_state" = MERGED ] || stop "cannot see that PR #$merge is merged" "look at it in GitHub"
  echo "merged: PR #$merge into $base"
  git fetch -q origin "$base"
  if [ "$(cat "$st/created" 2>/dev/null)" = "$p_branch" ]; then   # only a branch that ship.sh created goes, and only while it is at the merged head
    git push -q --force-with-lease="refs/heads/$p_branch:$p_head" origin ":refs/heads/$p_branch" >/dev/null 2>&1
    if [ "$(git branch --show-current)" = "$p_branch" ]; then git switch -q "$base" && git merge -q --ff-only "origin/$base" || echo "note: this checkout is not at origin/$base"; fi
    [ "$(git rev-parse -q --verify "refs/heads/$p_branch")" != "$p_head" ] || git branch -q -D "$p_branch"
  fi
  rm -rf "$st"; exit 0
fi

# ---------- which request is this ----------
branch=$(git branch --show-current); n=$issue
git fetch -q origin "$base" || stop "cannot fetch origin/$base"
ahead() { [ "$(git rev-list --count "origin/$base..HEAD" 2>/dev/null || echo 0)" -gt 0 ]; }
for d in "$state"/[0-9]*; do
  [ -f "$d/branch" ] || continue; i=${d##*/}; b=$(cat "$d/branch"); same=""
  [ -z "$issue" ] && [ -s "$work/text" ] && cmp -s "$work/text" "$d/spec" && same=1   # the command of an earlier run, again
  if [ "$b" = "$branch" ]; then
    if [ -n "$same" ]; then : >"$work/text"; elif [ -n "$issue" ]; then [ "$issue" = "$i" ]; else [ ! -s "$work/text" ]; fi \
      || stop "$b carries issue #$i, and this is another request: nothing was filed or shipped" "for #$i, run ship.sh without --spec; for the new request, git switch $base first"
    n=$i; continue
  fi
  [ -z "$same" ] || stop "this same text is issue #$i, on the branch $b" "git switch $b, then run this again"
  [ "$i" != "$issue" ] || continue
  for c in "refs/heads/$b" "$(cat "$d/tip" 2>/dev/null)"; do   # commits of another request are under its approval, not this one's
    c=$(git merge-base "$c" HEAD 2>/dev/null) && ! git merge-base --is-ancestor "$c" "origin/$base" || continue
    stop "this branch holds the work of issue #$i, which is not in $base" "git switch $base, and ship the new request from there"
  done
done
if [ -n "$n" ] && [ -s "$state/$n/pr" ]; then
  pr=$(cat "$state/$n/pr"); facts "$pr" || stop "cannot read PR #$pr" "run the same command again"
  if [ "$p_state" = MERGED ]; then
    left=$(dirty); git merge-base --is-ancestor HEAD "$p_head" 2>/dev/null || left="commits after ${p_head:0:7} $left"
    [ -z "$left" ] || stop "PR #$pr is merged, and this checkout has work that is not in it: $left" "git stash -u; git switch $base; git pull; git stash pop; then ship it as a new request (cherry-pick any commit)"
    echo "PR #$pr is merged: nothing to ship"; echo "next: git switch $base; git pull"; exit 0
  fi
fi

# ---------- issue, branch, approval ----------
if [ -n "$n" ]; then
  title=$(gh issue view "$n" --json title --jq .title) && [ -n "$title" ] || stop "cannot read issue #$n" "run the same command again"
  mv "$work/text" "$work/words"
else
  title=$(sed -n 1p "$work/text")
  [ -n "$title" ] || stop "no spec: line 1 is the title" "pass --spec -, or --issue <n>"
  awk 'NR == 1 {next} /^--- words$/ {exit} {print}' "$work/text" >"$work/body"
  awk 'on {print} /^--- words$/ {on = 1}' "$work/text" >"$work/words"
  grep -q '[^[:space:]]' "$work/words" || stop "no approval: the spec has no developer's words after '--- words'"
  if [ ${#checks[@]} -gt 0 ]; then { echo; echo "**Acceptance**"; echo; printf -- '- `%s`\n' "${checks[@]}"; } >>"$work/body"; fi
  [ -n "$(dirty)" ] || ahead || stop "nothing to ship: no change in this checkout"
  url=$(gh issue create --title "$title" --body-file "$work/body") || stop "the issue was not filed"
  n=${url##*/}; [[ $n =~ ^[0-9]+$ ]] || stop "no issue number in: $url"
fi
st=$state/$n; mkdir -p "$st" || stop "cannot write $st"
if [ -z "$branch" ] || [ "$branch" = "$base" ]; then
  slug=$(printf '%s' "$title" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' - | cut -c1-40 | sed 's/^-*//; s/-*$//')
  branch=t$n${slug:+-$slug}
  git switch -q -c "$branch" || stop "cannot create the branch $branch for issue #$n" "if it is there already: git switch $branch, then ship.sh --issue $n --spec - with their words"
  echo "$branch" >"$st/created"
fi
[ ! -s "$work/text" ] || cp "$work/text" "$st/spec"; echo "$branch" >"$st/branch"
if grep -q '[^[:space:]]' "$work/words" && ! cmp -s "$work/words" "$st/approved"; then cp "$work/words" "$st/words"; fi
if [ -s "$st/words" ]; then
  { echo "Approved by $(git config user.name), recorded at $(date -u +%Y-%m-%dT%H:%M:%SZ):"; echo; cat "$st/words"; } >"$work/c"
  gh issue comment "$n" --body-file "$work/c" >/dev/null || stop "the approval comment on #$n failed: nothing is approved" "run the same command again"
  add_label issue "$n" ready-for-agent || stop "cannot label #$n ready-for-agent" "run the same command again"
  mv "$st/words" "$st/approved"
fi
# only a collaborator can set a label, so the label is the approval; a comment alone is not
labels=$(gh issue view "$n" --json labels --jq '[.labels[].name] | join(" ")') || stop "cannot read the labels on #$n"
[[ " $labels " == *" ready-for-agent "* ]] || stop "issue #$n is not approved" "pass the developer's words with --spec -"
[[ " $labels " != *" ready-for-human "* ]] || hold "issue #$n is labelled ready-for-human"
echo "issue: #$n, approved"

# ---------- commit, base ----------
# commit the named files and any pending ADR, and nothing else that is staged; paths are read from where the command ran
at() { git --literal-pathspecs -C "$here" "$@"; }; todo=()
for f in ${files[@]+"${files[@]}"}; do
  there=""; (cd "$here" && { [ -e "$f" ] || [ -L "$f" ]; }) && there=1
  if [ -n "$there" ] || [ -n "$(at ls-files -- "$f")" ]; then at add -- "$f" || stop "cannot add $f"
  elif [ -z "$(at log -1 --full-history --format=%h HEAD -- "$f")" ]; then stop "no such file: $f"; fi
  if [ -n "$there" ] || [ -n "$(at ls-tree HEAD -- "$f")" ]; then todo+=("$f"); fi   # else its deletion is committed already
done
if [ -n "$(dirty -- docs/adr)" ]; then [ ! -d docs/adr ] || git add -- docs/adr; todo+=("$top/docs/adr"); fi
if [ ${#todo[@]} -gt 0 ] && ! at diff --quiet --ignore-submodules=none HEAD -- "${todo[@]}"; then
  at commit -q -m "$title (#$n)" -- "${todo[@]}" >"$work/out" 2>&1 || { tail -20 "$work/out"; stop "the commit failed"; }
fi
ahead || stop "nothing to ship: no commit ahead of origin/$base" "name the changed files after --"
left=$(dirty); [ -z "$left" ] || echo "left out (not named after --): $left"
if ! git merge-base --is-ancestor "origin/$base" HEAD; then
  staged=$(git diff --cached --name-only | tr '\n' ' ')
  [ -z "$staged" ] || stop "$base moved, and git merges it in only when nothing is staged: $staged" "git stash push --staged; run ship.sh again; git stash pop"
  if ! git merge -q --no-edit "origin/$base" >"$work/out" 2>&1; then
    tail -8 "$work/out"
    [ ! -e "$(git rev-parse --git-path MERGE_HEAD)" ] || { git merge --abort; stop "origin/$base conflicts with $branch" "git merge origin/$base, resolve, git add, git commit, then run ship.sh again"; }
    stop "cannot merge origin/$base into $branch" "commit or stash the files named above, then run ship.sh again"
  fi
fi
head=$(git rev-parse HEAD); range=origin/$base..HEAD; echo "$head" >"$st/tip"
echo "branch: $branch at ${head:0:7},$(gd --shortstat "origin/$base...HEAD")"

# ---------- proof: the acceptance checks, then the base's gate ----------
if [ ${#checks[@]} -gt 0 ]; then printf '%s\n' "${checks[@]}" >"$st/checks"; elif [ -s "$st/checks" ]; then
  while IFS= read -r c; do checks+=("$c"); done <"$st/checks"; fi
: >"$work/proof"
prove() {  # prove <label> <output file>: a tail for the PR body
  { printf '\n`%s`\n\n~~~~text\n' "$1"; tail -15 "$2" | cut -c1-300 | sed 's/~~~~/~ ~ ~/g'; echo '~~~~'; } >>"$work/proof"
}
for c in ${checks[@]+"${checks[@]}"}; do
  bash -c "$c" >"$work/out" 2>&1 </dev/null || { tail -25 "$work/out"; stop "this check fails: $c" "fix it, then run ship.sh -- <files>"; }
  prove "$c" "$work/out"
done
# the base's script, so a change never clears its own hold
git show "origin/$base:tests/validate.sh" >"$work/gate.sh" 2>/dev/null || stop "origin/$base has no tests/validate.sh"
bash -s -- "$range" <"$work/gate.sh" >"$work/out" 2>&1 || { tail -25 "$work/out"; stop "the gate fails" "fix it, then run ship.sh -- <files>"; }
flagged=$(grep -m1 '^flagged: ' "$work/out"); prove "tests/validate.sh $range" "$work/out"
[ "$flagged" = "flagged: no" ] || hold "${flagged:-the gate printed no flagged: line}"
# the lines that choose what the gate runs, and against what
contract() { git cat-file blob "$1:AGENTS.md" 2>/dev/null | grep -E '^\*\*(Test command|Base branch):'; }
[ "$(contract "origin/$base")" = "$(contract HEAD)" ] || hold "the change alters the Test command or the Base branch in AGENTS.md"
echo "checks: ${#checks[@]} ok; gate ok, ${flagged:-no flagged: line}"

# ---------- one review ----------
ask_reviewer() {  # throwaway clones of head and base, in an OS sandbox: it writes only there and in temp folders, with no network
  local c=$work/rev d from="origin/$base...HEAD" old f; local -a names=(); mkdir "$c"
  for d in head base; do
    git clone -q --no-hardlinks --no-checkout "$top" "$c/$d" 2>/dev/null && git -C "$c/$d" fetch -q origin "refs/remotes/origin/$base:refs/heads/base" \
      && git -C "$c/$d" checkout -q --detach "$([ $d = base ] && echo base || echo "$head")" && git -C "$c/$d" remote remove origin || return 1
  done
  gh issue view "$n" --json title,body --jq '"# \(.title)\n\n\(.body)"' >"$work/issue" || return 1
  old=$(sed -n 's/^fail .* //p' "$st/verdict" 2>/dev/null)   # the head whose review failed
  if [ -n "$old" ]; then   # only this change's own files: a merged base is not new code
    from=$old..HEAD; while IFS= read -r -d '' f; do names+=("$f"); done < <(gd --name-only -z "origin/$base...HEAD")
  fi
  gd -W "$from" -- ${names[@]+"${names[@]}"} >"$work/diff" || return 1
  {
    if [ -n "$old" ]; then
      printf 'An earlier review of this change found the defects below, and the author then changed the code. Do two things.\n\n1. For each finding, rerun its command on the current code. Report it again, in the same format, only when the defect is still there.\n2. The diff below holds only the code that changed since that review. Review it as new code, and report nothing about the rest of the change.\n\n<findings>\n'; cat "$st/review"; printf '\n</findings>\n\n'
    else printf 'Review this change. '; fi
    cat <<'BRIEF'
Find bugs (logic, edge cases, regressions), security faults (injection, secrets, personal data in logs) and compliance faults (the diff does not do what the issue says, breaks something the issue says must keep working, or breaks a rule in AGENTS.md). Compare each changed line with what it replaced: which inputs, callers and documented behaviours give another result now? Check that new docs and strings are true.

A finding is `important` only when the diff does not do what the issue asks, or when a command you ran shows a regression against the base. Under each important finding, give the command and the output it printed. Everything else is `nit`. No finding is a valid result.
BRIEF
    printf '\nWrite one finding per line: `<file>:<line> | important or nit | bug, security or compliance | what breaks, and how`. The last line is exactly `verdict: pass` (no important finding) or `verdict: fail`, with nothing else on it. A script reads your answer: use the words "important" and "verdict" nowhere else.\n\n'
    printf 'The folder `head/` is a clone with the change, and `base/` is the code before it. The diff, the issue and AGENTS.md are below: do not fetch them again. Test the cases you suspect in as few commands as you can, several per command, on head and on base. Untracked dependencies, such as a virtualenv, are only in %s, which you can read.\n' "$top"
    printf '\n<issue>\n'; cat "$work/issue"; printf '\n</issue>\n\n<agents-md>\n'; cat AGENTS.md; printf '\n</agents-md>\n\n<diff>\n'
    if [ "$(wc -c <"$work/diff")" -le 150000 ]; then cat "$work/diff"; else echo "Too large to show: in head/, run \`git diff --text --ignore-submodules=none ${from/#origin\/$base/base} -- <path>\` for each path."; gd --stat "$from"; fi
    printf '\n</diff>\n'
  } >"$work/prompt"
  (cd "$c" && env -u CLAUDECODE claude -p --model "$MODEL" --effort medium --tools Bash --allowedTools Bash --setting-sources "" --strict-mcp-config \
    --no-session-persistence --max-budget-usd 2 --system-prompt 'You are a strict, fair code reviewer who did not write this change. You report only what you can show.' \
    --settings '{"sandbox":{"enabled":true,"failIfUnavailable":true,"autoAllowBashIfSandboxed":true,"allowUnsandboxedCommands":false}}' \
    <"$work/prompt" >"$work/review" 2>/dev/null)
}
key=$(gd "origin/$base...HEAD" | git hash-object --stdin) || stop "cannot read the diff"; review=""
runs=$(cat "$st/runs" 2>/dev/null || echo 0); read -r was diff _ 2>/dev/null <"$st/verdict"   # pass|fail <diff> <head>
if [ "${diff:-}" = "$key" ]; then   # this very diff was reviewed; after a fail, the author disputes the finding
  cp "$st/review" "$work/review"; review=$was; [ "$was" = pass ] || hold "review findings are open and the code did not change"
elif [ "$runs" -ge $MAX_REVIEWS ]; then review="none on this head"; hold "$MAX_REVIEWS reviews used up"
else
  echo $((runs + 1)) >"$st/runs"
  ask_reviewer; rc=$?
  # a pass is one verdict line that says exactly that, and no other line with "important"; all else is not a pass
  verdict=$(grep -i verdict "$work/review" 2>/dev/null | tr '[:upper:]' '[:lower:]' | tr -d '`*. \r')
  if [ $rc != 0 ] || [ -z "$verdict" ]; then review="no verdict"; hold "the reviewer gave no verdict"
  else
    review=fail; [ "$verdict" != verdict:pass ] || grep -qi important "$work/review" || review=pass
    cp "$work/review" "$st/review"; echo "$review $key $head" >"$st/verdict"
    if [ $review = fail ]; then
      [ $((runs + 1)) -ge $MAX_REVIEWS ] || { cat "$work/review"; stop "the review found the defects above" "fix each, keep its repro as a test, run ship.sh -- <files>; if a finding is wrong, run it again unchanged and the PR is held"; }
      hold "review findings are still open after $MAX_REVIEWS reviews"
    fi
  fi
fi
echo "review: $review"
open_findings   # and the first nits, which block nothing
[ "$review" != pass ] || grep -E '\|[ `*]*nit[ `*]*\|' "$work/review" | cut -c1-220 | head -5

# ---------- push, PR, CI ----------
was_held=$(cat "$st/holds" 2>/dev/null); echo "$head" >"$st/head"; printf '%s' "$holds" >"$st/holds"   # what --merge goes by
git push -q -u origin "HEAD:refs/heads/$branch" 2>"$work/out" || { tail -3 "$work/out"; stop "the push failed"; }
{ echo "Closes #$n"; echo; echo "**Proof** at \`$head\`"; cat "$work/proof"; echo; echo "**Review** ($MODEL): $review"
  if [ -s "$work/review" ]; then printf '\n~~~~text\n'; sed 's/~~~~/~ ~ ~/g' "$work/review" | head -c 20000; printf '\n~~~~\n'; fi; } >"$work/prbody"
# only our own PR into this base: a fork's, or this branch's PR into another base, is a different PR
pr=$(gh pr list --head "$branch" --base "$base" --state open --json number,isCrossRepository --jq '[.[] | select(.isCrossRepository | not)][0].number // empty') || stop "cannot list PRs"
if [ -z "$pr" ]; then
  url=$(gh pr create --base "$base" --head "$branch" --title "$title (#$n)" --body-file "$work/prbody") || stop "the PR was not opened" "run the same command again"
  pr=${url##*/}; [[ $pr =~ ^[0-9]+$ ]] || stop "no PR number in: $url"
else gh pr edit "$pr" --body-file "$work/prbody" >/dev/null || stop "cannot update PR #$pr"; fi
echo "$pr" >"$st/pr"
if [ -n "$holds" ]; then add_label pr "$pr" flagged-risk || stop "cannot label PR #$pr flagged-risk"
elif [ -n "$was_held" ]; then gh pr edit "$pr" --remove-label flagged-risk >/dev/null 2>&1; fi
t0=$SECONDS
while :; do
  s=pending; [ "$(gh pr view "$pr" --json headRefOid --jq .headRefOid)" != "$head" ] || s=$(ci "$pr")
  case $s in green|red) break ;; none) [ $((SECONDS - t0)) -lt "$NO_CI" ] || break ;; esac
  [ $SECONDS -lt "$LIMIT" ] || break; sleep "$POLL"
done
if [ "$s" = red ]; then gh pr checks "$pr" 2>/dev/null | head -8; stop "CI is red on PR #$pr" "fix it, then run ship.sh -- <files>"; fi
if [ "$s" = none ]; then hold "no CI check reported"; add_label pr "$pr" flagged-risk; fi
printf '%s' "$holds" >"$st/holds"
is=ready; [ -z "$holds" ] || is="held ($holds)"
say="say \"merge $pr\""
case $s in none) say="merge it in GitHub, because \"merge $pr\" needs a green CI" ;; pending) say="$say once CI is green" ;; esac
echo "Needs you: PR #$pr $(gh pr view "$pr" --json url --jq .url) is $is · CI $s · review $review: $say"
