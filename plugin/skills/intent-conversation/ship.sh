#!/usr/bin/env bash
# ship.sh: every fixed step between a finished change and its merge or hold (ADR 0011).
#
#   ship.sh --spec - [--check '<command>']... [-- <file>...]   ship the change (stdin: see below)
#   ship.sh --issue <n> [--spec -] [--check ...] [-- <file>...]  the same, for an issue already filed
#   ship.sh [-- <file>...]                                     run again after a stop: it goes on where it stopped
#   ship.sh --file-only --spec -                               file the issue and stop
#   ship.sh --merge <pr> --spec -                              merge a held PR on the developer's words
#
# The spec: line 1 is the title, then the issue body, then a line `--- words`, then the developer's words
# verbatim. With --issue or --merge the whole text is their words. A file path works in place of `-`.
#
# Order: issue, approval comment, label, branch, commit, merge the base in, checks, the base's gate, one review,
# push, PR, CI, then merge or hold. Anything it cannot establish is a hold or a stop, never a merge.
# Exit 0: merged, held or filed. 1: stopped, with the reason. 2: usage. 3: CI still runs, run it again.
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE
export LC_ALL=C
MODEL=${SHIP_REVIEW_MODEL:-claude-haiku-5-5}
LIMIT=${SHIP_LIMIT:-540}      # seconds: end before the Bash tool's 10-minute cap
NO_CI=${SHIP_NO_CI:-120}      # seconds without any check before "no CI" is a hold
POLL=${SHIP_POLL:-10}
MAX_REVIEWS=3                 # the review and two rechecks (ADR 0010)

usage() { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
stop() { echo "stopped: $1"; [ -z "${2:-}" ] || echo "next: $2"; exit 1; }
hold() { holds="$holds${holds:+; }$1"; }
gd() { git diff --no-ext-diff --no-textconv --no-color --no-renames "$@"; }   # the user's diff config never reaches a check

spec=""; issue=""; merge=""; file_only=""; checks=(); files=()
while [ $# -gt 0 ]; do
  case $1 in
    --spec|--issue|--check|--merge) [ $# -ge 2 ] || usage
      case $1 in --spec) spec=$2 ;; --issue) issue=${2#\#} ;; --check) checks+=("$2") ;; --merge) merge=${2#\#} ;; esac; shift 2 ;;
    --file-only) file_only=1; shift ;;
    --) shift; files=("$@"); break ;;
    *) usage ;;
  esac
done
[[ $issue$merge =~ ^[0-9]*$ ]] || usage

top=$(git rev-parse --show-toplevel 2>/dev/null) || stop "not in a git repo"
cd "$top" || exit 1
base=$(sed -nE 's/^\*\*Base branch:\*\*[[:space:]]*`([^`]+)`.*/\1/p' AGENTS.md 2>/dev/null | head -1)
[ -n "$base" ] || stop "AGENTS.md has no **Base branch:** line" 'say "start a new project"'
work=$(mktemp -d "${TMPDIR:-/tmp}/ship.XXXXXX") || exit 1; trap 'rm -rf "$work"' EXIT
holds=""; : >"$work/text"
if [ "$spec" = - ]; then cat >"$work/text"; elif [ -n "$spec" ]; then cat -- "$spec" >"$work/text" || stop "cannot read $spec"; fi
tr -d '\r' <"$work/text" >"$work/t" && mv "$work/t" "$work/text"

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
do_merge() {  # do_merge <pr> <head> <branch>: merge exactly <head>, prove it, then tidy up
  gh pr merge "$1" --squash --match-head-commit "$2" >"$work/merge" 2>&1 || { tail -3 "$work/merge"; stop "gh did not merge PR #$1"; }
  [ "$(gh pr view "$1" --json state --jq .state)" = MERGED ] || stop "PR #$1 is not MERGED yet (a merge queue?)" "run the same command again"
  git push -q origin --delete "$3" >/dev/null 2>&1   # GitHub may have deleted it already
  git fetch -q origin "$base"
  if [ "$(git branch --show-current)" = "$3" ]; then git switch -q "$base" 2>/dev/null || echo "note: still on $3, local changes block the switch to $base"; fi
  if [ "$(git branch --show-current)" = "$base" ]; then git merge -q --ff-only "origin/$base" 2>/dev/null || echo "note: local $base has diverged from origin/$base"; fi
  # the local branch goes only when it holds nothing but the merged head
  [ "$(git rev-parse -q --verify "refs/heads/$3")" != "$2" ] || git branch -q -D "$3" 2>/dev/null
  echo "merged: PR #$1 into $base ($(git rev-parse --short "origin/$base"))"
}

# ---------- a held PR, on the developer's words ----------
if [ -n "$merge" ]; then
  [ -s "$work/text" ] || stop "--merge needs the developer's words (--spec -)"
  # the words must tell us to merge this PR; a question or a "not" is no checkoff
  grep -qiE "(^|[^a-z])merge +(pr +)?#?$merge([^0-9]|\$)" "$work/text" && ! grep -qiE "\?|n't|n’t|(^|[^a-z])not([^a-z]|\$)" "$work/text" \
    || stop "those words do not say \"merge $merge\"" "ask the developer to say: merge $merge"
  gh pr view "$merge" --json state,headRefName,headRefOid,baseRefName --jq '[.state, .headRefName, .headRefOid, .baseRefName] | join(" ")' >"$work/pr" || stop "cannot read PR #$merge"
  read -r state branch head into <"$work/pr"
  [ "$state" = OPEN ] || stop "PR #$merge is $state"
  [ "$into" = "$base" ] || stop "PR #$merge goes into $into, not $base"
  git fetch -q origin "$base" "$branch" || stop "cannot fetch origin"
  git merge-base --is-ancestor "origin/$base" "$head" || stop "$base moved since the checks ran" "run ship.sh again on $branch, then --merge"
  s=$(ci "$merge"); [ "$s" = green ] || stop "CI on PR #$merge is $s, not green"
  { echo "Checkoff by $(git config user.name) at $(date -u +%Y-%m-%dT%H:%M:%SZ):"; echo; cat "$work/text"; } >"$work/c"
  gh pr comment "$merge" --body-file "$work/c" >/dev/null || stop "the checkoff comment failed: not merged"
  do_merge "$merge" "$head" "$branch"; exit 0
fi

# ---------- issue and approval ----------
branch=$(git branch --show-current)
state_dir() { st=$(git rev-parse --absolute-git-dir)/ship/$branch; }
state_dir; n=$issue
if [ -z "$n" ] && [ -n "$branch" ] && [ "$branch" != "$base" ] && [ -s "$st/issue" ]; then n=$(cat "$st/issue"); : >"$work/text"; fi
if [ -n "$n" ]; then
  mv "$work/text" "$work/words"
  title=$(gh issue view "$n" --json title --jq .title) || stop "cannot read issue #$n"
else
  title=$(sed -n 1p "$work/text")
  [ -n "$title" ] || stop "no spec: line 1 is the title" "pass --spec -, or --issue <n>"
  awk 'NR == 1 {next} /^--- words$/ {exit} {print}' "$work/text" >"$work/body"
  awk 'on {print} /^--- words$/ {on = 1}' "$work/text" >"$work/words"
  [ -n "$file_only" ] || grep -q '[^[:space:]]' "$work/words" || stop "no approval: the spec has no developer's words after '--- words'"
  if [ ${#checks[@]} -gt 0 ]; then { echo; echo "**Acceptance**"; echo; printf -- '- `%s`\n' "${checks[@]}"; } >>"$work/body"; fi
  # an open issue with this exact title is the one an interrupted run filed
  gh issue list --state open --limit 200 --json number,title --jq '.[] | "\(.number) \(.title)"' >"$work/open" || stop "cannot list issues"
  n=$(T=$title awk '{i = index($0, " ")} substr($0, i + 1) == ENVIRON["T"] {print $1; exit}' "$work/open")
  if [ -z "$n" ]; then
    url=$(gh issue create --title "$title" --body-file "$work/body") || stop "the issue was not filed"
    n=${url##*/}; [[ $n =~ ^[0-9]+$ ]] || stop "no issue number in: $url"
  fi
fi
[ -z "$file_only" ] || { echo "filed: issue #$n, not approved, nothing built"; exit 0; }
if grep -q '[^[:space:]]' "$work/words"; then
  gh issue view "$n" --json comments --jq '.comments[].body' | tr -d '\r' >"$work/comments" || stop "cannot read the comments on #$n"
  if [[ $(cat "$work/comments") != *"Approved by "*$':\n\n'"$(cat "$work/words")"* ]]; then
    { echo "Approved by $(git config user.name), recorded at $(date -u +%Y-%m-%dT%H:%M:%SZ):"; echo; cat "$work/words"; } >"$work/c"
    gh issue comment "$n" --body-file "$work/c" >/dev/null || stop "the approval comment on #$n failed: nothing is approved" "run the same command again"
  fi
  add_label issue "$n" ready-for-agent || stop "cannot label #$n ready-for-agent"
fi
# only a collaborator can set a label, so the label is the approval; a comment alone is not
labels=$(gh issue view "$n" --json labels --jq '[.labels[].name] | join(" ")') || stop "cannot read the labels on #$n"
[[ " $labels " == *" ready-for-agent "* ]] || stop "issue #$n is not approved" "pass the developer's words with --spec -"
[[ " $labels " != *" ready-for-human "* ]] || hold "issue #$n is labelled ready-for-human"
echo "issue: #$n, approved"

# ---------- branch, commit, base ----------
git fetch -q origin "$base" || stop "cannot fetch origin/$base"
if [ -z "$branch" ] || [ "$branch" = "$base" ]; then
  slug=$(printf '%s' "$title" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' - | cut -c1-40 | sed 's/^-*//; s/-*$//')
  branch=t$n${slug:+-$slug}
  git switch -q "$branch" 2>/dev/null || git switch -q -c "$branch" || stop "cannot switch to $branch"
fi
state_dir; mkdir -p "$st" && echo "$n" >"$st/issue" || stop "cannot write $st"
if [ ${#files[@]} -gt 0 ]; then git add -- "${files[@]}" || stop "cannot add the files"; fi
[ ! -d docs/adr ] || git add -- docs/adr   # a pending ADR ships with the change
if ! git diff --cached --quiet; then
  git commit -q -m "$title (#$n)" >"$work/out" 2>&1 || { tail -20 "$work/out"; stop "the commit failed"; }
fi
[ "$(git rev-list --count "origin/$base..HEAD" 2>/dev/null || echo 0)" -gt 0 ] || stop "nothing to ship: no commit ahead of origin/$base" "name the changed files after --"
left=$(git status --porcelain | cut -c4- | head -5 | tr '\n' ' '); [ -z "$left" ] || echo "left out (not named after --): $left"
if ! git merge-base --is-ancestor "origin/$base" HEAD; then
  git merge -q --no-edit "origin/$base" >/dev/null 2>&1 || { git merge --abort 2>/dev/null; stop "origin/$base conflicts with $branch" "git merge origin/$base, resolve, commit, run this again"; }
fi
head=$(git rev-parse HEAD); range=origin/$base..HEAD
echo "branch: $branch at ${head:0:7},$(git diff --shortstat "origin/$base...HEAD")"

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
gd "origin/$base...HEAD" -- AGENTS.md >"$work/contract" || stop "cannot read the diff"
! grep -qE '^[-+]\*\*(Test command|Base branch):' "$work/contract" || hold "the diff changes the Test command or the Base branch in AGENTS.md"
echo "checks: ${#checks[@]} ok; gate ok, ${flagged:-no flagged: line}"

# ---------- one review ----------
docs_only() {  # every path is a plain file under docs/, or README.md; an empty or unreadable diff is not docs-only
  local raw; raw=$(gd --raw "origin/$base...HEAD") && [ -n "$raw" ] || return 1
  ! grep -qvE $'^:[0-7]+ (100644|000000) [0-9a-f.]+ [0-9a-f.]+ [AMD]\t(docs/.+\\.(md|txt)|README\\.md)$' <<<"$raw"
}
ask_reviewer() {  # throwaway clones of head and base, in an OS sandbox: it writes only there and in temp folders, with no network
  local c=$work/rev d; mkdir "$c"
  for d in head base; do
    git clone -q --no-hardlinks --no-checkout "$top" "$c/$d" 2>/dev/null && git -C "$c/$d" fetch -q origin "refs/remotes/origin/$base:refs/heads/base" || return 1
  done
  git -C "$c/head" checkout -q --detach "$head" && git -C "$c/base" checkout -q base || return 1
  git -C "$c/head" remote remove origin; git -C "$c/base" remote remove origin
  gh issue view "$n" --json title,body --jq '"# \(.title)\n\n\(.body)"' >"$work/issue" || return 1
  {
    if [ -s "$st/findings" ]; then
      printf 'An earlier review of this change found the defects below, and the author then changed the code. For each one, rerun its command on the current code. Report a finding again only when the defect is still there, in the same format. Report nothing new.\n\n<findings>\n'; cat "$st/findings"; printf '\n</findings>\n'
    else cat <<'BRIEF'
Review this change. Find bugs (logic, edge cases, regressions), security faults (injection, secrets, personal data in logs) and compliance faults (the diff does not do what the issue says, breaks something the issue says must keep working, or breaks a rule in AGENTS.md). Compare each changed line with what it replaced: which inputs, callers and documented behaviours give another result now? Check that new docs and strings are true.
BRIEF
    fi
    cat <<'BRIEF'

A finding is `important` only when the diff does not do what the issue asks, or when a command you ran shows a regression against the base. Under each important finding, give the command and the output it printed. Everything else is `nit`. No finding is a valid result.
BRIEF
    printf '\nWrite one finding per line: `<file>:<line> | important or nit | bug, security or compliance | what breaks, and how`. The last line is `verdict: pass` (no important finding) or `verdict: fail`.\n\n'
    printf 'The folder `head/` is a clone with the change, and `base/` is the code before it. The diff, the issue and AGENTS.md are below: do not fetch them again. Test the cases you suspect in as few commands as you can, several per command, on head and on base. Untracked dependencies, such as a virtualenv, are only in %s, which you can read.\n' "$top"
    printf '\n<issue>\n'; cat "$work/issue"; printf '\n</issue>\n\n<agents-md>\n'; cat AGENTS.md; printf '\n</agents-md>\n\n<diff>\n'
    gd -W "origin/$base...HEAD" >"$work/diff"; [ "$(wc -c <"$work/diff")" -le 150000 ] || gd "origin/$base...HEAD" >"$work/diff"
    if [ "$(wc -c <"$work/diff")" -le 150000 ]; then cat "$work/diff"; else echo 'Too large to show: in head/, run `git diff base...HEAD -- <path>` for each path.'; git diff --stat "origin/$base...HEAD"; fi
    printf '\n</diff>\n'
  } >"$work/prompt"
  (cd "$c" && env -u CLAUDECODE claude -p --model "$MODEL" --effort medium --tools Bash --allowedTools Bash --setting-sources "" --strict-mcp-config \
    --no-session-persistence --max-budget-usd 2 --system-prompt 'You are a strict, fair code reviewer who did not write this change. You report only what you can show.' \
    --settings '{"sandbox":{"enabled":true,"failIfUnavailable":true,"autoAllowBashIfSandboxed":true,"allowUnsandboxedCommands":false}}' \
    <"$work/prompt" >"$work/review" 2>/dev/null)
}
key=$(gd "origin/$base...HEAD" | git hash-object --stdin); review=""
runs=$(cat "$st/runs" 2>/dev/null || echo 0)
if docs_only; then review="skipped, docs only"
elif [ "$(cat "$st/passed" 2>/dev/null)" = "$key" ]; then cp "$st/review" "$work/review"; review="pass"
elif [ -s "$st/findings" ] && [ "$(cat "$st/failed" 2>/dev/null)" = "$key" ]; then   # nothing changed: the author disputes it
  cp "$st/findings" "$work/review"; review="fail"; hold "review findings are open and the code did not change"
elif [ "$runs" -ge $MAX_REVIEWS ]; then review="none on this head"; cat "$st/findings" 2>/dev/null; hold "$MAX_REVIEWS reviews used up"
else
  echo $((runs + 1)) >"$st/runs"
  ask_reviewer; rc=$?
  verdict=$(grep -E '^[`*]*verdict: (pass|fail)[`*. ]*$' "$work/review" 2>/dev/null | tail -1 | tr -d '`*. ')
  important=$(grep -ciE '\|[ `*]*important[ `*]*\|' "$work/review" 2>/dev/null)
  if [ $rc != 0 ] || [ -z "$verdict" ]; then review="no verdict"; hold "the reviewer gave no verdict"
  elif [ "$verdict" = verdict:pass ] && [ "$important" = 0 ]; then
    review="pass"; cp "$work/review" "$st/review"; echo "$key" >"$st/passed"; rm -f "$st/findings"
  else
    cp "$work/review" "$st/findings"; echo "$key" >"$st/failed"
    if [ $((runs + 1)) -lt $MAX_REVIEWS ]; then
      cat "$work/review"
      stop "the review found the defects above" "fix each, keep its repro as a test, run ship.sh -- <files>; if a finding is wrong, run it again unchanged and the PR is held"
    fi
    review="fail"; hold "review findings are still open after $MAX_REVIEWS reviews"
  fi
fi
echo "review: $review"
# for the developer: every open finding when the PR is held on it, else the first nits, which block nothing
if [ "$review" = fail ]; then grep -iE '\|[ `*]*important[ `*]*\|' "$work/review" | cut -c1-600; elif [ -s "$work/review" ]; then grep -E '\|[ `*]*nit[ `*]*\|' "$work/review" | cut -c1-220 | head -5; fi

# ---------- push, PR, CI ----------
git push -q -u origin "HEAD:refs/heads/$branch" 2>"$work/out" || { tail -3 "$work/out"; stop "the push failed"; }
{ echo "Closes #$n"; echo; echo "**Proof** at \`$head\`"; cat "$work/proof"; echo; echo "**Review** ($MODEL): $review"
  if [ -s "$work/review" ]; then printf '\n~~~~text\n'; sed 's/~~~~/~ ~ ~/g' "$work/review" | head -c 20000; printf '\n~~~~\n'; fi; } >"$work/prbody"
pr=$(gh pr list --head "$branch" --state open --json number --jq '.[0].number // empty') || stop "cannot list PRs"
if [ -z "$pr" ]; then
  url=$(gh pr create --base "$base" --head "$branch" --title "$title (#$n)" --body-file "$work/prbody") || stop "the PR was not opened" "run the same command again"
  pr=${url##*/}; [[ $pr =~ ^[0-9]+$ ]] || stop "no PR number in: $url"
else gh pr edit "$pr" --body-file "$work/prbody" >/dev/null || stop "cannot update PR #$pr"; fi
if [ -n "$holds" ]; then add_label pr "$pr" flagged-risk || stop "cannot label PR #$pr flagged-risk"; fi
t0=$SECONDS
while :; do
  s=pending
  if [ "$(gh pr view "$pr" --json headRefOid --jq .headRefOid)" = "$head" ]; then s=$(ci "$pr"); fi
  case $s in
    green) break ;;
    red) gh pr checks "$pr" 2>/dev/null | head -8; stop "CI is red on PR #$pr" "fix it, then run ship.sh -- <files>" ;;
    none) [ $((SECONDS - t0)) -lt "$NO_CI" ] || { hold "no CI check reported"; add_label pr "$pr" flagged-risk; break; } ;;
  esac
  [ $SECONDS -lt "$LIMIT" ] || { echo "CI: still running on PR #$pr"; echo "next: run ship.sh again"; exit 3; }
  sleep "$POLL"
done
echo "CI: $s"

# ---------- merge or hold ----------
pr_labels=$(gh pr view "$pr" --json labels --jq '[.labels[].name] | join(" ")') || stop "cannot read the labels on PR #$pr"
[[ ! " $pr_labels " =~ \ (flagged-risk|ready-for-human)\  ]] || [ -n "$holds" ] || hold "PR #$pr has a hold label"
if [ -n "$holds" ]; then
  echo "held: PR #$pr $(gh pr view "$pr" --json url --jq .url)"
  echo "Needs you: PR #$pr is held ($holds) · CI $s · review $review. Say \"merge $pr\", or merge it in GitHub."
  exit 0
fi
git fetch -q origin "$base" && git merge-base --is-ancestor "origin/$base" "$head" || stop "$base moved while CI ran" "run ship.sh again"
do_merge "$pr" "$head" "$branch"
rm -rf "$st"
