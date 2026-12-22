#!/usr/bin/env bash
# Exercises the delete-branch fence of procedures/queue.md against a bare origin,
# with the `gh` stub answering for GitHub. The assertions that matter are which
# branches origin still has, and which pull requests were retargeted.
# Needs a jq binary, pinned in mise.toml.
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "delete-branch:"

if ! command -v jq >/dev/null 2>&1; then
  echo "  note jq not installed; the delete-branch fence is not exercised here."
  summary "delete-branch"; exit $?
fi

TMP=$(cd "$(mktemp -d)" && pwd -P); trap 'rm -rf "$TMP"' EXIT
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
extract_accelerated delete-branch "$TMP/f.sh"

FX="$TMP/fx"; W="$TMP/w"; O="$TMP/origin.git"
A=; OPEN=; CLOSED=
fresh() { # a clone on feat/a, its pull request #12 merged into main, nothing else open
  rm -rf "$FX" "$W" "$O"; mkdir -p "$FX"
  git init -q --bare -b main "$O"; git clone -q "$O" "$W" 2>/dev/null
  git -C "$W" checkout -q -b main; git -C "$W" commit -q --allow-empty -m init
  git -C "$W" checkout -q -b feat/a; git -C "$W" commit -q --allow-empty -m a
  git -C "$W" checkout -q -b feat/b; git -C "$W" commit -q --allow-empty -m b
  git -C "$W" push -q origin --all; git -C "$W" checkout -q feat/a
  A=$(git -C "$W" rev-parse HEAD)
  printf 'main\n' > "$FX/repo"; OPEN='[]'; CLOSED='[]'
  add CLOSED 12 feat/a main
}
add() { # add <OPEN|CLOSED> <number> <head> <base> [key=value...]
  local list=$1 n=$2 h=$3 b=$4 sha=$A repo=o/r merged=2026-12-01T00:00:00Z kv; shift 4
  for kv in "$@"; do
    case $kv in sha=*) sha=${kv#sha=};; repo=*) repo=${kv#repo=};; merged=*) merged=${kv#merged=};; esac
  done
  printf -v "$list" '%s' "$(jq -c --argjson n "$n" --arg h "$h" --arg b "$b" --arg s "$sha" --arg r "$repo" --arg m "$merged" \
    '. + [{number:$n,merged_at:(if $m=="" then null else $m end),head:{ref:$h,sha:$s,repo:(if $r=="" then null else {full_name:$r} end)},base:{ref:$b,repo:{full_name:"o/r"}}}]' <<< "${!list}")"
}
r() { # runs the fence in the clone -> sets $out, $log and $heads
  printf '%s\n' "$OPEN" > "$FX/pulls.json"; printf '%s\n' "$CLOSED" > "$FX/closed.json"; : > "$TMP/log"
  out=$(cd "$W" && REVLOOP_FIXTURE="$FX" REVLOOP_PUT_LOG="$TMP/log" PATH="$ROOT/tests/bin:$PATH" bash "$TMP/f.sh" 2>/dev/null)
  log=$(cat "$TMP/log"); heads=$(git -C "$O" for-each-ref --format='%(refname:short)' refs/heads | tr '\n' ' ')
}

fresh; r
expect "a merged branch is deleted"           "$out" "BRANCH=deleted pr=12 branch=feat/a"
expect "  and origin keeps the others"        "[$heads]" "[feat/b main ]"
expect "  the checkout stays on it"           "$(git -C "$W" branch --show-current)" "feat/a"
expect "  nothing was retargeted"             "[$log]" "[]"
r
expect "a second run finds it gone"           "$out" "BRANCH=gone pr=12 branch=feat/a"

fresh; git -C "$O" update-ref -d refs/heads/feat/a; add OPEN 13 feat/b feat/a; r
expect "GitHub deleted it first"              "$out" "BRANCH=gone pr=12"
expect "  a dependent is still retargeted"    "$log" "pulls/13"

fresh; git -C "$W" push -q origin "$(git -C "$W" rev-parse feat/b):refs/heads/feat/a"; r
expect "a push after the merge keeps it"      "$out" "BRANCH=kept reason=moved"
expect "  at the pushed commit"               "$(git -C "$O" rev-parse feat/a)" "$(git -C "$W" rev-parse feat/b)"

fresh; git -C "$O" config receive.denyDeletes true; r
expect "a refused deletion keeps it"          "$out" "BRANCH=kept reason=push-refused"
expect "  origin still has it"                "$heads" "feat/a"

fresh; CLOSED='[]'; r
expect "no merged pull request keeps it"      "$out" "BRANCH=kept reason=not-merged"
fresh; CLOSED='[]'; add CLOSED 12 feat/a main merged=; r
expect "so does one closed unmerged"          "$out" "BRANCH=kept reason=not-merged"
fresh; CLOSED='[]'; add CLOSED 12 feat/a main sha="$(git -C "$W" rev-parse feat/b)"; r
expect "and one merged at another commit"     "$out" "BRANCH=kept reason=not-merged"
fresh; CLOSED='[]'; add CLOSED 12 feat/a main repo=x/r; r
expect "and one from a fork"                  "$out" "BRANCH=kept reason=not-merged"
fresh; CLOSED='[]'; add CLOSED 12 feat/z main; r
expect "and another branch's, if GitHub drops the filter" "$out" "BRANCH=kept reason=not-merged"
expect "  origin still has it"                "$heads" "feat/a"

fresh; printf 'feat/a\n' > "$FX/repo"; r
expect "the default branch is kept"           "$out" "BRANCH=kept reason=default-branch"
expect "  origin still has it"                "$heads" "feat/a"

fresh; add OPEN 14 feat/a develop; r
expect "another open pull request on it keeps it" "$out" "BRANCH=kept reason=open-pr pr=14"
expect "  origin still has it"                "$heads" "feat/a"
fresh; add OPEN 14 feat/a main repo=x/r; r
expect "a fork's branch of that name does not" "$out" "BRANCH=deleted"

fresh; add OPEN 13 feat/b feat/a; add OPEN 15 feat/b main; add OPEN 16 feat/b feat/a repo=; r
expect "what targets it is retargeted"        "$out" "RETARGET=ok pr=13 base=main"
expect "  a deleted fork's too"               "$out" "RETARGET=ok pr=16 base=main"
expect "  then it is deleted"                 "$out" "BRANCH=deleted"
expect "  in that order"                      "$(printf '%s\n' "$out" | tail -1)" "BRANCH="
refute "  another target is left alone"       "$log" "pulls/15"
fresh; add OPEN 13 feat/b feat/a; : > "$FX/patch-fail"; r
expect "a failed retarget keeps it"           "$out" "BRANCH=kept reason=retarget pr=13"
expect "  origin still has it"                "$heads" "feat/a"

fresh; : > "$FX/pulls-fail"; r
expect "a failed open list keeps it"          "$out" "BRANCH=kept reason=api stage=open"
expect "  origin still has it"                "$heads" "feat/a"
fresh; : > "$FX/closed-fail"; r
expect "so does a failed merged list"         "$out" "BRANCH=kept reason=api stage=merged"
fresh; printf 'FAIL\n' > "$FX/repo"; r
expect "and a failed repository read"         "$out" "BRANCH=kept reason=api stage=setup"
fresh; printf '\n' > "$FX/repo"; r
expect "and one that names no default branch" "$out" "BRANCH=kept reason=api stage=setup"
fresh; git -C "$W" remote set-url origin "$TMP/none.git"; r
expect "and an origin that does not answer"   "$out" "BRANCH=kept reason=api stage=origin"

fresh; git -C "$W" checkout -q --detach; r
expect "a detached HEAD keeps everything"     "$out" "BRANCH=kept reason=no-branch"
expect "  origin still has it"                "$heads" "feat/a"
fresh; git -C "$W" checkout -q -b 'feat/#g'; r
expect "an odd name is refused"               "$out" "BRANCH=kept reason=odd-ref"

# A branch whose name ends like the merged one is another branch.
fresh; git -C "$O" update-ref refs/heads/x/refs/heads/feat/a main; git -C "$O" update-ref -d refs/heads/feat/a; r
expect "a longer ref is not the branch"       "$out" "BRANCH=gone"
expect "  and is left alone"                  "$heads" "x/refs/heads/feat/a"

summary "delete-branch"
