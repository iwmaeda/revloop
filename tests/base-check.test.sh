#!/usr/bin/env bash
# Step 5's base-check block fetches the target branch and says whether HEAD
# already holds it, merges it cleanly, conflicts with it or cannot start the
# merge. Only a conflict leaves a merge in progress. Step 5's merge-markers
# check finds a conflict marker left in a staged resolution. Both are taken from
# procedures/remote-loop.md by their markers. Fixtures are throwaway
# repositories with a bare origin. Also pins the rules around them in the
# procedures' prose.
# Literal backticks are the text under test, not expansions.
# shellcheck disable=SC2016
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

echo "base-check:"

same() { # same <label> <actual> <expected>
  if [ "$2" = "$3" ]; then
    PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"
  else
    FAIL=$((FAIL + 1)); printf '  FAIL %s\n       want: %s\n       got:  %s\n' "$1" "$3" "$2"
  fi
}

TMP=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$TMP"' EXIT
SRC="$ROOT/procedures/remote-loop.md"

# The user's own git configuration must not reach the fixtures.
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

extract() { # extract <kind> <id> -> the ```bash fence after `revloop:<kind> id=<id>`, unindented
  awk -v m="revloop:$1 id=$2 " '
    index($0, m) { armed = 1; next }
    armed && !opened { l = $0; sub(/^[ \t]*/, "", l); if (l == "```bash") { match($0, /^[ \t]*/); ind = RLENGTH; opened = 1 }; next }
    opened { l = $0; sub(/^[ \t]*/, "", l); if (l == "```") exit; print substr($0, ind + 1) }
    END { if (!opened) { print "extract: not found: " m > "/dev/stderr"; exit 1 } }
  ' "$SRC"
}

BLOCK=$(extract block base-check) || exit 1
CHECK=$(extract check merge-markers) || exit 1
expect "the block is found"      "$BLOCK" "git merge -s ort --no-commit --no-ff"
expect "the check is found"      "$CHECK" "git diff -O/dev/null --cached --no-relative --check MERGE_HEAD"
refute "the block never rebases" "$BLOCK" "rebase"
refute "the block never pushes"  "$BLOCK" "git push"
refute "the block never commits" "$BLOCK" "git commit"

# --- the rules around the block ---
# The prose wraps at 100 columns and expect matches within a line.
RFLAT=$(tr '\n' ' ' < "$SRC" | tr -s ' ')
LFLAT=$(tr '\n' ' ' < "$ROOT/procedures/local-loop.md" | tr -s ' ')
expect "the preamble names the conflict stop"    "$RFLAT" 'The stop points are the commit-split proposal, a base-conflict resolution and just before merging; `--auto` suppresses all three.'
expect "step 1 refuses a merge in progress"      "$RFLAT" '`reason=merge-in-progress`'
expect "the pull-request read names the target"  "$RFLAT" 'opened=\(.created_at) base=\(.base.ref)'
expect "the target is merged, never rebased"     "$RFLAT" 'Merge the target in; never rebase onto it.'
expect "the resolution stops unless --auto"      "$RFLAT" 'Unless `--auto`, stop for confirmation before staging.'
expect "an abort undoes the merge first"         "$RFLAT" 'every abort first runs `git merge --abort`'
expect "the resolution is never handed off"      "$RFLAT" "Resolve a conflict in this session: it is not step 10's edit to hand off."
expect "the gate runs the base check"            "$RFLAT" "run step 5's base check against the re-read's \`base=\`"
expect "a conflict at the gate does not converge" "$RFLAT" 'local only, do not converge'
expect "the merge phase reads mergeability"      "$RFLAT" '`reason=base-conflict-at-merge`'
expect "the local loop never merges the target"  "$LFLAT" "The exception is step 5's base check: this loop never merges the target branch in."

block() { # block <dir> <target> -> the block's output, run in <dir>
  local b=${BLOCK//<target>/$2}
  ( cd "$1" && bash -c "$b" 2>&1 )
}

check() { # check <dir> <path> -> the check's output and its exit status, run in <dir>
  local c=${CHECK//<edited-path> \[<edited-path>...\]/$2}
  ( cd "$1" && bash -c "$c" 2>&1; echo "rc=$?" )
}

new_pair() { # new_pair <name> -> path of a clone on feat/x; <name>/up is a second clone on main
  local d="$TMP/$1"
  mkdir -p "$d"
  git init -q --bare -b main "$d/origin.git"
  git clone -q "$d/origin.git" "$d/up" 2>/dev/null
  git -C "$d/up" checkout -q -b main
  printf 'a\nb\nc\n' > "$d/up/f.txt"
  printf 'x\n' > "$d/up/g.txt"
  git -C "$d/up" add f.txt g.txt
  git -C "$d/up" commit -q -m init
  git -C "$d/up" push -q origin main
  git clone -q "$d/origin.git" "$d/w"
  git -C "$d/w" checkout -q -b feat/x
  printf '%s' "$d/w"
}

commit() { # commit <repo> <file> <content>
  printf '%s\n' "$3" > "$1/$2"
  git -C "$1" add "$2"
  git -C "$1" commit -q -m "edit $2"
}

base() { # base <clone> <file> <content> -> a commit on origin's main, from <name>/up
  local up; up="$(dirname "$1")/up"
  commit "$up" "$2" "$3"
  git -C "$up" push -q origin main
}

merging() { if git -C "$1" rev-parse -q --verify MERGE_HEAD >/dev/null; then echo yes; else echo no; fi; }

# --- the target is already in HEAD -------------------------------------------
W=$(new_pair current)
commit "$W" f.txt 'a branch'
H=$(git -C "$W" rev-parse HEAD)
OUT=$(block "$W" main)
expect "a target HEAD holds is current"      "$OUT" "BASE=current target=origin/main"
same   "HEAD does not move"                  "$(git -C "$W" rev-parse HEAD)" "$H"
same   "no merge is in progress"             "$(merging "$W")" "no"

# --- the target moved and merges cleanly -------------------------------------
W=$(new_pair clean)
commit "$W" f.txt 'a branch'
base "$W" g.txt 'y base'
H=$(git -C "$W" rev-parse HEAD)
OUT=$(block "$W" main)
expect "a clean merge reads clean"           "$OUT" "BASE=clean target=origin/main"
same   "the block fetched the target"        "$(git -C "$W" rev-parse origin/main)" "$(git -C "$(dirname "$W")/up" rev-parse HEAD)"
same   "HEAD does not move"                  "$(git -C "$W" rev-parse HEAD)" "$H"
same   "the trial merge is aborted"          "$(merging "$W")" "no"
same   "the tree is clean"                   "$(git -C "$W" status --porcelain -uall)" ""

# --- the target conflicts ----------------------------------------------------
W=$(new_pair conflict)
commit "$W" f.txt 'a branch'
base "$W" f.txt 'a base'
H=$(git -C "$W" rev-parse HEAD)
OUT=$(block "$W" main)
expect "a conflict reads conflict"           "$OUT" "BASE=conflict target=origin/main paths=1"
same   "it lists the conflicted path first"  "$(printf '%s\n' "$OUT" | grep -v '^BASE=')" "f.txt"
same   "the merge stays in progress"         "$(merging "$W")" "yes"
same   "it merges the fetched target"        "$(git -C "$W" rev-parse MERGE_HEAD)" "$(git -C "$W" rev-parse origin/main)"
same   "HEAD does not move"                  "$(git -C "$W" rev-parse HEAD)" "$H"

OUT=$(block "$W" main)
same   "a second run refuses the merge in progress" "$OUT" "BASE=error reason=merge-in-progress"

# The merge-markers check, on that resolution.
git -C "$W" add f.txt
OUT=$(check "$W" f.txt)
expect "a staged marker is found"            "$OUT" "leftover conflict marker"
refute "and fails the check"                 "$OUT" "rc=0"
printf 'a branch\na base\n' > "$W/f.txt"
git -C "$W" add f.txt
same   "a resolved path passes"              "$(check "$W" f.txt)" "rc=0"

W=$(new_pair two-paths)
commit "$W" f.txt 'f branch'
commit "$W" g.txt 'g branch'
base "$W" f.txt 'f base'
base "$W" g.txt 'g base'
OUT=$(block "$W" main)
expect "two conflicts are counted"           "$OUT" "BASE=conflict target=origin/main paths=2"
same   "and both are listed"                 "$(printf '%s\n' "$OUT" | grep -v '^BASE=' | sort | tr '\n' ' ')" "f.txt g.txt "

# --- local configuration that would resolve a conflict GitHub still sees ----
# rerere with autoupdate stages a recorded resolution, leaving no unmerged path.
W=$(new_pair rerere)
commit "$W" f.txt 'a branch'
base "$W" f.txt 'a base'
git -C "$W" config rerere.enabled true
git -C "$W" config rerere.autoupdate true
git -C "$W" fetch -q origin
git -C "$W" merge -q --no-commit origin/main >/dev/null 2>&1
printf 'recorded\n' > "$W/f.txt"
git -C "$W" add f.txt
git -C "$W" commit -q -m resolved >/dev/null 2>&1
git -C "$W" reset -q --hard HEAD~1
OUT=$(block "$W" main)
expect "a recorded rerere resolution still reads conflict" "$OUT" "BASE=conflict target=origin/main paths=1"
same   "and stays out of the index"          "$(git -C "$W" diff --name-only --diff-filter=U)" "f.txt"
same   "while the tree holds the proposal"   "$(cat "$W/f.txt")" "recorded"
git -C "$W" merge --abort

# A branch's own mergeOptions would resolve the conflict with -X ours or -X theirs.
for x in ours theirs; do
  W=$(new_pair "merge-options-$x")
  commit "$W" f.txt 'a branch'
  base "$W" f.txt 'a base'
  git -C "$W" config branch.feat/x.mergeOptions "-X $x"
  expect "mergeOptions '-X $x' still reads conflict" "$(block "$W" main)" "BASE=conflict target=origin/main paths=1"
  same   "and the option is left configured" "$(git -C "$W" config branch.feat/x.mergeOptions)" "-X $x"
done

# Settings that pick a resolving strategy or driver, each pinned by the block.
textual() { # textual <name> -> a clone whose branch and target both edit f.txt
  local w; w=$(new_pair "$1")
  commit "$w" f.txt 'a branch'
  base "$w" f.txt 'a base'
  printf '%s' "$w"
}
W=$(textual twohead);      git -C "$W" config pull.twohead ours
expect "pull.twohead=ours still reads conflict"     "$(block "$W" main)" "BASE=conflict target=origin/main paths=1"
W=$(textual default);      git -C "$W" config merge.default union
expect "merge.default=union still reads conflict"   "$(block "$W" main)" "BASE=conflict target=origin/main paths=1"
W=$(textual attrfile);     printf 'f.txt merge=union\n' > "$TMP/attrfile.attr"; git -C "$W" config core.attributesFile "$TMP/attrfile.attr"
expect "a core.attributesFile union still reads conflict" "$(block "$W" main)" "BASE=conflict target=origin/main paths=1"

# A directory renamed on the branch while the target adds a file in it.
dirrename() { # dirrename <name> -> such a clone
  local w; w=$(new_pair "$1")
  mkdir "$w/old"; printf '1\n' > "$w/old/a"; git -C "$w" add old/a; git -C "$w" commit -q -m old
  git -C "$w" push -q origin HEAD:main
  local up; up="$(dirname "$w")/up"
  git -C "$up" pull -q origin main
  git -C "$w" mv old new; git -C "$w" commit -q -m rename
  printf '2\n' > "$up/old/b"; git -C "$up" add old/b; git -C "$up" commit -q -m add; git -C "$up" push -q origin main
  printf '%s' "$w"
}
W=$(dirrename dir-default)
expect "a directory rename against an addition reads conflict" "$(block "$W" main)" "BASE=conflict target=origin/main paths=1"
for v in true false; do
  W=$(dirrename "dir-$v"); git -C "$W" config merge.directoryRenames "$v"
  expect "merge.directoryRenames=$v still reads conflict" "$(block "$W" main)" "BASE=conflict target=origin/main paths=1"
done

# A merge attribute in the repository's own attribute files cannot be pinned:
# the documented limit, which step 11's mergeability read covers.
W=$(textual info-attributes); printf 'f.txt merge=union\n' > "$W/.git/info/attributes"
expect "a union attribute in .git/info/attributes reads clean, as step 5 says" "$(block "$W" main)" "BASE=clean target=origin/main"
expect "the procedure names that limit" "$RFLAT" 'A `merge` attribute in `.gitattributes` or `.git/info/attributes` cannot be pinned'
expect "the gate reads GitHub's mergeability"  "$RFLAT" "read GitHub's mergeability with step 12's read"
expect "a conflict only GitHub sees aborts"    "$RFLAT" '`reason=base-conflict-not-local`'

expect "GitHub decides a conflict it can see"   "$RFLAT" '`mergeable=true` makes the conflict local only'
expect "an unseen commit is resolved unasked"   "$RFLAT" 'When HEAD has a commit GitHub has not seen, resolve without asking.'

# Local state that would mislead the probe itself.
# A fetch refspec that tracks only the branch leaves origin/main stale.
W=$(textual narrow-refspec)
git -C "$W" config remote.origin.fetch '+refs/heads/feat/x:refs/remotes/origin/feat/x'
expect "a narrow fetch refspec still reads conflict" "$(block "$W" main)" "BASE=conflict target=origin/main paths=1"

# A replacement ref that grafts the target onto HEAD.
W=$(textual replace-graft)
git -C "$W" fetch -q origin
git -C "$W" replace --graft refs/remotes/origin/main HEAD
expect "a replacement graft still reads conflict" "$(block "$W" main)" "BASE=conflict target=origin/main paths=1"

# A local branch whose name shadows the remote-tracking one.
W=$(textual shadow-branch)
git -C "$W" branch origin/main HEAD
expect "a branch named origin/main still reads conflict" "$(block "$W" main)" "BASE=conflict target=origin/main paths=1"

# diff.orderFile naming a missing file made the old unmerged-path probe fail.
W=$(textual order-file)
git -C "$W" config diff.orderFile "$TMP/missing-order-file"
expect "a missing diff.orderFile still reads conflict" "$(block "$W" main)" "BASE=conflict target=origin/main paths=1"
same   "the merge names the target as git's subject does" "$(head -1 "$W/.git/MERGE_MSG")" "Merge remote-tracking branch 'refs/remotes/origin/main' into feat/x"
git -C "$W" merge --abort

# A conflict-marker-size attribute hides git's markers from diff --check.
W=$(textual marker-size)
printf 'f.txt conflict-marker-size=32\n' > "$W/.git/info/attributes"
block "$W" main >/dev/null
printf '<<<<<<< HEAD\na branch\n=======\na base\n>>>>>>> origin/main\n' > "$W/f.txt"
git -C "$W" add f.txt
OUT=$(check "$W" f.txt)
refute "a 7-character marker fails the check under a larger marker size" "$OUT" "rc=0"
expect "and the line is named"                 "$OUT" "f.txt: <<<<<<< HEAD"

# A binary diff policy turns off diff --check; the scan still reads the markers
# the merge wrote at the attribute's size.
W=$(textual marker-binary)
printf 'f.txt conflict-marker-size=32 -diff\n' > "$W/.git/info/attributes"
block "$W" main >/dev/null
git -C "$W" add f.txt
OUT=$(check "$W" f.txt)
refute "a 32-character marker under -diff fails the check" "$OUT" "rc=0"
expect "and its line is named"                 "$OUT" "f.txt: <<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<< HEAD"

# Color forced on does not hide the markers from the scan.
W=$(textual marker-color)
printf 'f.txt conflict-marker-size=32 -diff\n' > "$W/.git/info/attributes"
git -C "$W" config color.ui always
block "$W" main >/dev/null
git -C "$W" add f.txt
refute "color.ui=always does not pass a leftover marker" "$(check "$W" f.txt)" "rc=0"

# A diff policy that calls text binary does not make the content probe say binary.
W=$(textual binary-policy)
printf 'f.txt diff=bin\n' > "$W/.git/info/attributes"
git -C "$W" config diff.bin.binary true
block "$W" main >/dev/null
for n in 1 2 3; do
  same "stage $n of a text conflict reads as text" "$(git -C "$W" cat-file blob ":$n:f.txt" | head -c 8000 | tr -d -c '\000' | wc -c | tr -d ' ')" "0"
done
git -C "$W" merge --abort

# Membership is read from the blobs, so the diff algorithm cannot turn a
# delimiter HEAD holds into a marker.
W=$(new_pair diff-algorithm)
printf '========\nc\na\n' > "$W/f.txt"; git -C "$W" commit -q -am side
base "$W" f.txt 'target'
printf 'f.txt -diff\n' > "$W/.git/info/attributes"
block "$W" main >/dev/null
printf 'c\n========\na\nc\n' > "$W/f.txt"
git -C "$W" add f.txt
for alg in myers patience histogram; do
  git -C "$W" config diff.algorithm "$alg"
  same "a delimiter HEAD holds passes under $alg" "$(check "$W" f.txt)" "rc=0"
done

# Started in a subdirectory with diff.relative, the block and the check still
# read paths outside it.
W=$(textual relative)
mkdir "$W/sub"; printf 'x\n' > "$W/sub/k"; git -C "$W" add sub/k; git -C "$W" commit -q -m sub
git -C "$W" config diff.relative true
OUT=$(block "$W/sub" main)
expect "from a subdirectory the conflict outside it is found" "$OUT" "BASE=conflict target=origin/main paths=1"
same   "and named from the top level"          "$(printf '%s\n' "$OUT" | grep -v '^BASE=')" "f.txt"
git -C "$W" add f.txt
refute "a leftover marker outside the subdirectory fails the check" "$(check "$W/sub" f.txt)" "rc=0"
git -C "$W" merge --abort

expect "the overlap lists use plumbing diff-tree" "$(tr '\n' ' ' < "$ROOT/procedures/parallel.md" | tr -s ' ')" 'git diff-tree -r --no-renames --ignore-submodules=none --name-only'

# A diff.orderFile naming a missing file neither rejects a valid resolution
# nor hides a leftover marker.
W=$(textual order-file-check)
git -C "$W" config diff.orderFile "$TMP/missing-order-file"
block "$W" main >/dev/null
printf 'a branch\na base\n' > "$W/f.txt"; git -C "$W" add f.txt
same   "a valid resolution passes under a missing diff.orderFile" "$(check "$W" f.txt)" "rc=0"
printf '<<<<<<< HEAD\na branch\n=======\na base\n>>>>>>> x\n' > "$W/f.txt"; git -C "$W" add f.txt
refute "and a leftover marker still fails"     "$(check "$W" f.txt)" "rc=0"
RS=$(sed -n '/git diff -O\/dev\/null --no-relative --no-color --text --no-textconv --no-ext-diff <mb> HEAD/p' "$SRC")
expect "the side reads override the order file" "$RS" "git diff -O/dev/null --no-relative"
refute "no porcelain diff in step 5 omits it"  "$(sed -n '/revloop:block id=base-check/,/The next trigger.s review reads/p' "$SRC" | grep -E '(^|[^-])git diff ' | grep -v -- '-O/dev/null')" "git diff"

# A setext underline that a side holds is no leftover marker.
W=$(new_pair setext)
printf 'Title\n========\na branch\n' > "$W/f.txt"; git -C "$W" commit -q -am setext
base "$W" f.txt 'a base'
block "$W" main >/dev/null
printf 'Title\n========\na branch\na base\n' > "$W/f.txt"
git -C "$W" add f.txt
same   "a side's setext underline passes"      "$(check "$W" f.txt)" "rc=0"

# parallel.md checks the worktree against GitHub's merge with replacement refs
# ignored: a replacement with the same parents and another tree is caught.
PFLAT=$(tr '\n' ' ' < "$ROOT/procedures/parallel.md" | tr -s ' ')
expect "the test-merge worktree ignores replacement refs" "$PFLAT" 'with `GIT_NO_REPLACE_OBJECTS=1` exported in the same call'
expect "its tree is checked against GitHub's merge"  "$PFLAT" '[ "$(git -C "<mt>" write-tree)" = "$(git rev-parse "<merge>^{tree}")" ]'
expect "a failed overlap read skips"           "$PFLAT" 'A non-zero exit skips the pull request as `base-unknown`.'
expect "a -diff path gets no whitespace check, by rule" "$RFLAT" 'a path an attribute marks `-diff` gets no whitespace check'
expect "binary is read from content"           "$RFLAT" "git cat-file blob :<n>:<path> | head -c 8000 | tr -d -c '\\000' | wc -c"
R=$TMP/replaced; git init -q -b main "$R"
printf 'a\n' > "$R/f"; git -C "$R" add f; git -C "$R" commit -q -m i
git -C "$R" checkout -q -b side; printf 's\n' > "$R/g"; git -C "$R" add g; git -C "$R" commit -q -m s
git -C "$R" checkout -q main; git -C "$R" merge -q --no-ff --no-edit side
M=$(git -C "$R" rev-parse HEAD)
printf 'forged\n' > "$R/f"; git -C "$R" commit -q -am forged
FT=$(git -C "$R" rev-parse 'HEAD^{tree}')
FAKE=$(git -C "$R" commit-tree "$FT" -p "$M^1" -p "$M^2" -m fake)
git -C "$R" replace "$M" "$FAKE"
git -C "$R" worktree add -q --detach "$TMP/replaced-plain" "$M"
tree_is_github() { GIT_NO_REPLACE_OBJECTS=1 bash -c '[ "$(git -C "$1" write-tree)" = "$(git -C "$2" rev-parse "$3^{tree}")" ]' _ "$@"; }
tree_is_github "$TMP/replaced-plain" "$R" "$M"; rc=$?
same   "a worktree made through the replacement fails the tree check" "rc=$rc" "rc=1"
( export GIT_NO_REPLACE_OBJECTS=1; git -C "$R" worktree add -q --detach "$TMP/replaced-real" "$M" ) &&
  tree_is_github "$TMP/replaced-real" "$R" "$M"; rc=$?
git -C "$R" config core.filemode false; git -C "$R" config diff.ignoreSubmodules all
tree_is_github "$TMP/replaced-real" "$R" "$M"; rc2=$?
same   "and file-mode and submodule settings do not change it" "rc=$rc2" "rc=0"
same   "one made with replacements ignored passes it" "rc=$rc" "rc=0"

W=$(new_pair detached)
commit "$W" f.txt 'a branch'
base "$W" f.txt 'a base'
git -C "$W" checkout -q --detach
expect "a detached HEAD is an error"         "$(block "$W" main)" "BASE=error reason=no-branch"
same   "and starts no merge"                 "$(merging "$W")" "no"

# --- git refuses to start the merge ------------------------------------------
W=$(new_pair refused)
commit "$W" g.txt 'g branch'
base "$W" f.txt 'a base'
printf 'local\n' >> "$W/f.txt"
OUT=$(block "$W" main)
expect "an edit the merge would overwrite is refused" "$OUT" "BASE=refused target=origin/main"
expect "git's reason is printed"             "$OUT" "would be overwritten"
same   "no merge is in progress"             "$(merging "$W")" "no"
same   "the edit is still there"             "$(git -C "$W" diff --name-only)" "f.txt"

# --- the target cannot be read -----------------------------------------------
W=$(new_pair bad-target)
base "$W" g.txt 'y base'
OLD=$(git -C "$W" rev-parse origin/main)
for t in '' '-x' 'a..b' 'a b' 'a;b' "a\$b"; do
  same "target '$t' is refused" "$(block "$W" "$t")" "BASE=error reason=bad-target"
done
same   "a refused target fetches nothing"    "$(git -C "$W" rev-parse origin/main)" "$OLD"

expect "a target origin lacks is a fetch error" "$(block "$W" nope)" "BASE=error reason=fetch"

W=$(new_pair slash)
git -C "$(dirname "$W")/up" push -q origin main:release/1.0
commit "$W" f.txt 'a branch'
git -C "$W" fetch -q origin
expect "a target with a slash is read"       "$(block "$W" release/1.0)" "BASE=current target=origin/release/1.0"

W=$(new_pair no-origin)
git -C "$W" remote set-url origin "$TMP/missing.git"
expect "a failed fetch is an error"          "$(block "$W" main)" "BASE=error reason=fetch"

summary "base-check"
