#!/usr/bin/env bash
# ship.sh: every fixed step between a finished change and its merge or hold (ADR 0011).
#
#   ship.sh --spec - [--check '<command>']... [-- <file>...]   ship the change (stdin: see below)
#   ship.sh --issue <n> [--spec -] [--check ...] [-- <file>...]  the same, for an issue already filed
#   ship.sh [-- <file>...]                                     run again after a stop: it goes on where it stopped
#   ship.sh --file-only --spec -                               file the issue and stop
#   ship.sh --merge <pr> --spec -                              merge a held PR; their whole message must be "merge <pr>"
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
none=$(git hash-object -t tree --stdin </dev/null)
# a diff that neither the user's config nor a .gitattributes in the change can alter or hide; a real binary still says so
gd() { git --attr-source="$none" --literal-pathspecs -c core.attributesFile=/dev/null diff --no-ext-diff --no-textconv --no-color --no-renames "$@"; }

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
here=$PWD; cd "$top" || exit 1
gd HEAD HEAD >/dev/null 2>&1 || stop "ship.sh needs git 2.41 or newer, and a first commit"
base=$(sed -nE 's/^\*\*Base branch:\*\*[[:space:]]*`([^`]+)`.*/\1/p' AGENTS.md 2>/dev/null | head -1)
[ -n "$base" ] || stop "AGENTS.md has no **Base branch:** line" 'say "start a new project"'
work=$(mktemp -d "${TMPDIR:-/tmp}/ship.XXXXXX") || exit 1; trap 'rm -rf "$work"' EXIT
holds=""; : >"$work/text"
if [ "$spec" = - ]; then cat >"$work/text"; elif [ -n "$spec" ]; then (cd "$here" && cat -- "$spec") >"$work/text" || stop "cannot read $spec"; fi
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
facts() {  # facts <pr>: p_state p_branch p_head p_base p_fork
  gh pr view "$1" --json state,headRefName,headRefOid,baseRefName,isCrossRepository \
    --jq '[.state, .headRefName, .headRefOid, .baseRefName, .isCrossRepository] | map(tostring) | join(" ")' >"$work/pr" || return 1
  read -r p_state p_branch p_head p_base p_fork <"$work/pr"; [ -n "$p_fork" ]
}
state=$(git rev-parse --absolute-git-dir)/ship   # $state/<branch>/: the request that branch carries; $state/.req/<hash>: its issue
finish() {  # finish <pr> <head>: merge exactly <head> into the base, prove it, tidy up; a merged PR is only tidied up
  local f n
  facts "$1" || stop "cannot read PR #$1" "run the same command again"
  [ "$p_base" = "$base" ] || stop "PR #$1 goes into $p_base, not $base"
  if [ "$p_state" != MERGED ]; then
    gh pr merge "$1" --squash --match-head-commit "$2" >"$work/merge" 2>&1 || { tail -3 "$work/merge"; stop "gh did not merge PR #$1"; }
    facts "$1" && [ "$p_state" = MERGED ] || stop "cannot see that PR #$1 is merged" "run the same command again"
  fi
  # a branch goes only while it holds nothing but the merged head; one of the same name as a fork's is not ours to delete
  [ "$p_fork" = true ] || git push -q --force-with-lease="refs/heads/$p_branch:$p_head" origin ":refs/heads/$p_branch" >/dev/null 2>&1
  git fetch -q origin "$base"
  if [ "$(git rev-parse -q --verify "refs/heads/$p_branch")" = "$p_head" ]; then
    [ "$(git branch --show-current)" != "$p_branch" ] || git switch -q "$base" 2>/dev/null || echo "note: still on $p_branch, local changes block the switch to $base"
    if git branch -q -D "$p_branch" 2>/dev/null; then
      n=$(cat "$state/$p_branch/issue" 2>/dev/null); rm -rf "${state:?}/$p_branch"
      for f in "$state"/.req/*; do [ -z "$n" ] || [ "$(cat "$f" 2>/dev/null)" != "$n" ] || rm -f "$f"; done
    fi
  fi
  if [ "$(git branch --show-current)" = "$base" ]; then git merge -q --ff-only "origin/$base" 2>/dev/null || echo "note: local $base has diverged from origin/$base"; fi
  echo "merged: PR #$1 into $base ($(git rev-parse --short "origin/$base"))"
}

# ---------- a held PR, on the developer's words ----------
if [ -n "$merge" ]; then
  # the whole message is the instruction, or it is no checkoff: no list of refusals is ever complete
  words=$(tr -s '[:space:]' ' ' <"$work/text" | tr '[:upper:]' '[:lower:]' | sed 's/^ //; s/ $//')
  [[ $words =~ ^((yes|ok|please)[,.]?\ )*merge\ (pr\ )?#?$merge(\ please)?[.!]?$ ]] \
    || stop "the developer's whole message must be: merge $merge" "ask them to say exactly that"
  facts "$merge" || stop "cannot read PR #$merge"
  if [ "$p_state" = OPEN ]; then
    git fetch -q origin "$base" "$p_head" || stop "cannot fetch origin"
    git merge-base --is-ancestor "origin/$base" "$p_head" || stop "$base moved since the checks ran" "run ship.sh again on $p_branch, then --merge"
    s=$(ci "$merge"); [ "$s" = green ] || stop "CI on PR #$merge is $s, not green"
    { echo "Checkoff by $(git config user.name) at $(date -u +%Y-%m-%dT%H:%M:%SZ):"; echo; cat "$work/text"; } >"$work/c"
    gh pr comment "$merge" --body-file "$work/c" >/dev/null || stop "the checkoff comment failed: not merged"
  elif [ "$p_state" != MERGED ]; then stop "PR #$merge is $p_state"; fi
  finish "$merge" "$p_head"; exit 0
fi

# ---------- issue and approval ----------
branch=$(git branch --show-current); st=$state/$branch; n=$issue; req=""; known=""; own=""
if [ -s "$work/text" ] && [ -z "$issue" ]; then req=$state/.req/$(git hash-object --stdin <"$work/text"); known=$(cat "$req" 2>/dev/null); fi
[ -z "$branch" ] || [ "$branch" = "$base" ] || [ -n "$file_only" ] || own=$(cat "$st/issue" 2>/dev/null)
if [ -n "$own" ]; then   # this branch carries a request already: go on with that one, or stop
  if [ -s "$work/text" ] || [ -n "$issue" ]; then
    [ "${issue:-$known}" = "$own" ] || stop "$branch carries issue #$own, and this is another request: nothing was filed or shipped" \
      "for #$own, run ship.sh without --spec; for the new request, git switch $base first"
  fi
  n=$own; known=""; [ -n "$issue" ] || : >"$work/text"
  head=$(git rev-parse HEAD)
  pr=$(gh pr list --head "$branch" --base "$base" --state merged --json number,headRefOid --jq "[.[] | select(.headRefOid == \"$head\")][0].number // empty") || stop "cannot list PRs"
  if [ -n "$pr" ]; then finish "$pr" "$head"; exit 0; fi
elif [ -n "$known" ]; then   # an interrupted run filed this very text
  [ "$(gh issue view "$known" --json state --jq .state)" != OPEN ] || n=$known
fi
ahead() { [ "$(git rev-list --count "origin/$base..HEAD" 2>/dev/null || echo 0)" -gt 0 ]; }
if [ -n "$n" ] && [ -z "$known" ]; then
  mv "$work/text" "$work/words"
  title=$(gh issue view "$n" --json title --jq .title) || stop "cannot read issue #$n"
else
  title=$(sed -n 1p "$work/text")
  [ -n "$title" ] || stop "no spec: line 1 is the title" "pass --spec -, or --issue <n>"
  awk 'NR == 1 {next} /^--- words$/ {exit} {print}' "$work/text" >"$work/body"
  awk 'on {print} /^--- words$/ {on = 1}' "$work/text" >"$work/words"
  [ -n "$file_only" ] || grep -q '[^[:space:]]' "$work/words" || stop "no approval: the spec has no developer's words after '--- words'"
  if [ ${#checks[@]} -gt 0 ]; then { echo; echo "**Acceptance**"; echo; printf -- '- `%s`\n' "${checks[@]}"; } >>"$work/body"; fi
  if [ -z "$n" ]; then
    [ -n "$file_only" ] || [ -n "$(git status --porcelain)" ] || ahead || stop "nothing to ship: no change in this checkout"
    url=$(gh issue create --title "$title" --body-file "$work/body") || stop "the issue was not filed"
    n=${url##*/}; [[ $n =~ ^[0-9]+$ ]] || stop "no issue number in: $url"
    mkdir -p "$state/.req" && echo "$n" >"$req" || stop "cannot write $req"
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
st=$state/$branch; mkdir -p "$st" && echo "$n" >"$st/issue" || stop "cannot write $st"
# commit the named files and any pending ADR, and nothing else that is staged; paths are read from where the command ran
at() { git --literal-pathspecs -C "$here" "$@"; }; todo=()
for f in ${files[@]+"${files[@]}"}; do
  if (cd "$here" && { [ -e "$f" ] || [ -L "$f" ]; }); then at add -- "$f" || stop "cannot add $f"
  elif [ -z "$(at ls-tree HEAD -- "$f")" ]; then
    [ -n "$(at ls-tree "$(git merge-base "origin/$base" HEAD)" -- "$f")" ] || stop "no such file: $f"
    continue   # its deletion is committed already
  fi
  todo+=("$f")
done
if [ -n "$(git status --porcelain -- docs/adr)" ]; then [ ! -d docs/adr ] || git add -- docs/adr; todo+=("$top/docs/adr"); fi
if [ ${#todo[@]} -gt 0 ] && ! at diff --quiet HEAD -- "${todo[@]}"; then
  at commit -q -m "$title (#$n)" -- "${todo[@]}" >"$work/out" 2>&1 || { tail -20 "$work/out"; stop "the commit failed"; }
fi
ahead || stop "nothing to ship: no commit ahead of origin/$base" "name the changed files after --"
left=$(git status --porcelain | cut -c4- | head -20 | tr '\n' ' '); [ -z "$left" ] || echo "left out (not named after --): $left"
if ! git merge-base --is-ancestor "origin/$base" HEAD; then
  git merge -q --no-edit "origin/$base" >"$work/out" 2>&1 || { tail -5 "$work/out"; git merge --abort 2>/dev/null; stop "cannot merge origin/$base into $branch" "git merge origin/$base, resolve, commit, run this again"; }
fi
head=$(git rev-parse HEAD); range=origin/$base..HEAD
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
docs_only() {  # every path is a plain .md file under docs/, or README.md; an empty or unreadable diff is not docs-only
  local raw; raw=$(gd --raw "origin/$base...HEAD") && [ -n "$raw" ] || return 1
  ! grep -qvE $'^:[0-7]+ (100644|000000) [0-9a-f.]+ [0-9a-f.]+ [AMD]\t(docs/.+\\.md|README\\.md)$' <<<"$raw"
}
ask_reviewer() {  # throwaway clones of head and base, in an OS sandbox: it writes only there and in temp folders, with no network
  local c=$work/rev d; mkdir "$c"
  for d in head base; do
    git clone -q --no-hardlinks --no-checkout "$top" "$c/$d" 2>/dev/null && git -C "$c/$d" fetch -q origin "refs/remotes/origin/$base:refs/heads/base" || return 1
  done
  git -C "$c/head" checkout -q --detach "$head" && git -C "$c/base" checkout -q base || return 1
  git -C "$c/head" remote remove origin; git -C "$c/base" remote remove origin
  gh issue view "$n" --json title,body --jq '"# \(.title)\n\n\(.body)"' >"$work/issue" || return 1
  local from="origin/$base...HEAD" old f; local -a names=()
  if [ -s "$st/findings" ]; then
    old=$(cat "$st/reviewed" 2>/dev/null)
    if git cat-file -e "$old^{commit}" 2>/dev/null; then   # only this change's own files: a merged base is not new code
      from=$old..HEAD; while IFS= read -r -d '' f; do names+=("$f"); done < <(gd --name-only -z "origin/$base...HEAD")
    fi
  fi
  gd -W "$from" -- ${names[@]+"${names[@]}"} >"$work/diff" || return 1
  [ "$(wc -c <"$work/diff")" -le 150000 ] || gd "$from" -- ${names[@]+"${names[@]}"} >"$work/diff" || return 1
  {
    if [ -s "$st/findings" ]; then
      printf 'An earlier review of this change found the defects below, and the author then changed the code. Do two things.\n\n1. For each finding, rerun its command on the current code. Report it again, in the same format, only when the defect is still there.\n2. The diff below holds only the code that changed since that review. Review it as new code, and report nothing about the rest of the change.\n\n<findings>\n'; cat "$st/findings"; printf '\n</findings>\n\n'
    else printf 'Review this change. '; fi
    cat <<'BRIEF'
Find bugs (logic, edge cases, regressions), security faults (injection, secrets, personal data in logs) and compliance faults (the diff does not do what the issue says, breaks something the issue says must keep working, or breaks a rule in AGENTS.md). Compare each changed line with what it replaced: which inputs, callers and documented behaviours give another result now? Check that new docs and strings are true.

A finding is `important` only when the diff does not do what the issue asks, or when a command you ran shows a regression against the base. Under each important finding, give the command and the output it printed. Everything else is `nit`. No finding is a valid result.
BRIEF
    printf '\nWrite one finding per line: `<file>:<line> | important or nit | bug, security or compliance | what breaks, and how`. The last line is `verdict: pass` (no important finding) or `verdict: fail`.\n\n'
    printf 'The folder `head/` is a clone with the change, and `base/` is the code before it. The diff, the issue and AGENTS.md are below: do not fetch them again. Test the cases you suspect in as few commands as you can, several per command, on head and on base. Untracked dependencies, such as a virtualenv, are only in %s, which you can read.\n' "$top"
    printf '\n<issue>\n'; cat "$work/issue"; printf '\n</issue>\n\n<agents-md>\n'; cat AGENTS.md; printf '\n</agents-md>\n\n<diff>\n'
    if [ "$(wc -c <"$work/diff")" -le 150000 ]; then cat "$work/diff"; else echo "Too large to show: in head/, run \`git diff --text ${from/#origin\/$base/base} -- <path>\` for each path."; gd --stat "$from"; fi
    printf '\n</diff>\n'
  } >"$work/prompt"
  (cd "$c" && env -u CLAUDECODE claude -p --model "$MODEL" --effort medium --tools Bash --allowedTools Bash --setting-sources "" --strict-mcp-config \
    --no-session-persistence --max-budget-usd 2 --system-prompt 'You are a strict, fair code reviewer who did not write this change. You report only what you can show.' \
    --settings '{"sandbox":{"enabled":true,"failIfUnavailable":true,"autoAllowBashIfSandboxed":true,"allowUnsandboxedCommands":false}}' \
    <"$work/prompt" >"$work/review" 2>/dev/null)
}
key=$(gd "origin/$base...HEAD" | git hash-object --stdin) || stop "cannot read the diff"; review=""
runs=$(cat "$st/runs" 2>/dev/null || echo 0)
if docs_only; then review="skipped, docs only"
elif [ "$(cat "$st/passed" 2>/dev/null)" = "$key" ]; then cp "$st/review" "$work/review"; review="pass"
elif [ -s "$st/findings" ] && [ "$(cat "$st/failed" 2>/dev/null)" = "$key" ]; then   # nothing changed: the author disputes it
  cp "$st/findings" "$work/review"; review="fail"; hold "review findings are open and the code did not change"
elif [ "$runs" -ge $MAX_REVIEWS ]; then review="none on this head"; cat "$st/findings" 2>/dev/null; hold "$MAX_REVIEWS reviews used up"
else
  echo $((runs + 1)) >"$st/runs"
  ask_reviewer; rc=$?
  # exactly one verdict counts; a reviewer that says both has said nothing
  verdict=$(grep -iE '^[`*]*verdict: (pass|fail)[`*. ]*$' "$work/review" 2>/dev/null | tr '[:upper:]' '[:lower:]' | tr -d '`*. ' | sort -u)
  important=$(grep -ciE '\|[ `*]*important[ `*]*\|' "$work/review" 2>/dev/null)
  if [ $rc != 0 ] || [[ ! $verdict =~ ^verdict:(pass|fail)$ ]]; then review="no verdict"; hold "the reviewer gave no single verdict"
  elif [ "$verdict" = verdict:pass ] && [ "$important" = 0 ]; then
    review="pass"; cp "$work/review" "$st/review"; echo "$key" >"$st/passed"; rm -f "$st/findings"
  else
    cp "$work/review" "$st/findings"; echo "$key" >"$st/failed"; echo "$head" >"$st/reviewed"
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
# only our own PR into this base: a fork's, or this branch's PR into another base, is a different PR
pr=$(gh pr list --head "$branch" --base "$base" --state open --json number,isCrossRepository --jq '[.[] | select(.isCrossRepository | not)][0].number // empty') || stop "cannot list PRs"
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
finish "$pr" "$head"
