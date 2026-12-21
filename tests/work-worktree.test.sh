#!/usr/bin/env bash
# Step 2's work-worktree block creates a worktree under .revloop/worktrees/,
# recording nothing in the ledger, or creates nothing. The teardown fence never
# removes a work worktree; run inside one, it sweeps what step 3 recorded there.
# Step 12's removal block stashes what is left over and removes the worktree
# without --force, or leaves it. Step 2's carry is run with its commands, and
# its drop line as written. Fixtures are throwaway repositories.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

echo "work-worktree:"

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
FENCE="$TMP/worktree-teardown.sh"
"$ROOT/tests/extract-fences.sh" worktree-teardown > "$FENCE"

# A block is a ```bash fence after a `revloop:block id=<id>` marker, as
# extract-fences.sh reads a fence after its own marker.
extract_block() { # extract_block <id> -> the block's text, unindented
  awk -v id="$1" '
    index($0, "revloop:block id=" id " ") { armed = 1; next }
    armed && !opened { l = $0; sub(/^[ \t]*/, "", l); if (l == "```bash") { match($0, /^[ \t]*/); ind = RLENGTH; opened = 1 }; next }
    opened { l = $0; sub(/^[ \t]*/, "", l); if (l == "```") exit; print substr($0, ind + 1) }
    END { if (!opened) { print "extract_block: not found: " id > "/dev/stderr"; exit 1 } }
  ' "$SRC"
}

CREATE=$(extract_block work-worktree) || exit 1
REMOVE=$(extract_block work-worktree-remove) || exit 1
expect "the create block is found"  "$CREATE" "git worktree add"
expect "the removal block is found" "$REMOVE" "git worktree remove"
refute "the removal never forces"   "$(printf '%s\n' "$REMOVE" | sed 's/#.*//')" "--force"

create() { # create <dir> <branch> <new|existing> <slug> -> the block's output, run in <dir>
  local b
  b=${CREATE//<branch>/$2}; b=${b//<new-or-existing>/$3}; b=${b//<slug>/$4}
  ( cd "$1" && bash -c "$b" 2>&1 )
}

remove() { # remove <checkout> <wt> <branch> -> the block's output, run from anywhere
  local b
  b=${REMOVE//<checkout>/$1}; b=${b//<wt>/$2}; b=${b//<branch>/$3}
  ( cd "$TMP" && bash -c "$b" 2>&1 )
}

new_repo() { # new_repo <name> -> path, with one commit, on main, .revloop/ ignored
  local d="$TMP/$1"
  git init -q -b main "$d"
  printf 'node_modules/\n' > "$d/.gitignore"
  printf 'one\n' > "$d/a.txt"
  git -C "$d" add .gitignore a.txt
  git -C "$d" -c user.email=t@example.com -c user.name=t commit -q -m init
  mkdir -p "$d/.revloop"
  printf '%s\n' '# Created by revloop: everything in this directory is local to this checkout.' '*' > "$d/.revloop/.gitignore"
  printf '%s' "$d"
}

ledger() { cat "$(git -C "$1" rev-parse --absolute-git-dir)/revloop/worktrees.txt" 2>/dev/null; }

# --- a new branch ------------------------------------------------------------
A=$(new_repo ordinary)
OUT=$(create "$A" feat/x new x)
W="$A/.revloop/worktrees/revloop-wt-x"
expect "a new branch prints its worktree"      "$OUT" "WORKTREE_DIR=$W"
expect "git lists the worktree"                "$(git -C "$A" worktree list)" "$W"
same   "it is on the new branch"               "$(git -C "$W" branch --show-current)" "feat/x"
same   "the branch starts at HEAD"             "$(git -C "$W" rev-parse HEAD)" "$(git -C "$A" rev-parse HEAD)"
same   "the ledger is left alone"              "$(ledger "$A")" ""
same   "the checkout's status stays clean"     "$(git -C "$A" status --porcelain -uall)" ""

# --- an existing branch ------------------------------------------------------
git -C "$A" branch fix/y
OUT=$(create "$A" fix/y existing y)
expect "an existing branch prints its worktree" "$OUT" "WORKTREE_DIR=$A/.revloop/worktrees/revloop-wt-y"
same   "it is on that branch"  "$(git -C "$A/.revloop/worktrees/revloop-wt-y" branch --show-current)" "fix/y"

# --- a branch checked out elsewhere is refused by git ------------------------
OUT=$(create "$A" main existing busy)
refute "a checked-out branch prints no worktree" "$OUT" "WORKTREE_DIR="
refute "and git lists none"                      "$(git -C "$A" worktree list)" "revloop-wt-busy"

# --- every guard creates nothing ---------------------------------------------
REFUSED="revloop: no work worktree may be created here; nothing was created"
refused() { # refused <label> <dir> <branch> <F> <slug>
  local out before
  before=$(git -C "$2" worktree list --porcelain | grep -c '^worktree ')
  out=$(create "$2" "$3" "$4" "$5")
  expect "$1 is refused" "$out" "$REFUSED"
  same "$1 creates nothing" "$(git -C "$2" worktree list --porcelain | grep -c '^worktree ')" "$before"
}
refused "a branch that starts with a dash"  "$A" -x new g1
refused "a branch holding two dots"         "$A" a..b new g2
refused "a branch holding a space"          "$A" 'a b' new g3
refused "an empty branch"                   "$A" '' new g4
refused "a slug holding a slash"            "$A" feat/z new 'a/b'
refused "an empty slug"                     "$A" feat/z new ''
refused "an unknown form"                   "$A" feat/z maybe g5
mkdir -p "$A/.revloop/worktrees/revloop-wt-taken"
refused "a path that exists"                "$A" feat/z new taken

B=$(new_repo no-revloop-dir); rm -rf "$B/.revloop"
refused "a checkout with no .revloop/"      "$B" feat/z new g6
same    "and the block makes none"          "$(test -e "$B/.revloop" && echo PRESENT)" ""

C=$(new_repo not-ignored); rm "$C/.revloop/.gitignore"
refused "a .revloop/ git does not ignore"   "$C" feat/z new g7

E=$(new_repo tracked); printf 'x\n' > "$E/.revloop/kept"
git -C "$E" add -f .revloop/kept
git -C "$E" -c user.email=t@example.com -c user.name=t commit -q -m track
refused "a .revloop/ git tracks a file in"  "$E" feat/z new g8

F=$(new_repo linked); mv "$F/.revloop" "$TMP/elsewhere"; ln -s "$TMP/elsewhere" "$F/.revloop"
refused "a .revloop/ that is a link"        "$F" feat/z new g9

# --- the carry ---------------------------------------------------------------
DROP=$(grep -F "awk -v id='<id>'" "$SRC" | sed 's/^[[:space:]]*//')
expect "step 2's drop line is found" "$DROP" "git stash drop \"\$k\""
drop() { # drop <dir> <id>: step 2's drop line, as written
  ( cd "$1" && bash -c "${DROP//<id>/$2}" )
}

H=$(new_repo carry)
printf 'two\n' >> "$H/a.txt"; printf 'new\n' > "$H/b.txt"; printf 'mine\n' > "$H/other.txt"
git -C "$H" stash push -q --all -m "revloop:feat/c" -- a.txt b.txt
same   "the owned paths leave the checkout" "$(git -C "$H" status --porcelain -uall -- a.txt b.txt)" ""
ENTRY=$(git -C "$H" stash list -1 --format='%H %gs')
ID=${ENTRY%% *}
expect "the entry reads back with this run's message" "$ENTRY" "revloop:feat/c"
same   "a path the change does not own stays"         "$(git -C "$H" status --porcelain -uall)" "?? other.txt"
git -C "$H" stash push -q --include-untracked -m unrelated -- other.txt
same   "an unrelated entry now sits on top" "$(git -C "$H" stash list -1 --format=%gs)" "On main: unrelated"
OUT=$(create "$H" feat/c new c)
WC="$H/.revloop/worktrees/revloop-wt-c"
git -C "$WC" stash apply -q "$ID"
drop "$H" "$ID"
same "the worktree holds the change" "$(git -C "$WC" status --porcelain -uall | sort | tr '\n' ' ')" " M a.txt ?? b.txt "
same "the drop takes the carried entry by its id" "$(git -C "$H" stash list --format=%gs)" "On main: unrelated"
git -C "$H" stash pop -q
same "the unrelated entry is intact" "$(git -C "$H" status --porcelain -uall)" "?? other.txt"

# A pathspec stash records the whole index, so a staged path the change does
# not own would travel: why step 2 aborts with staged-unowned.
S=$(new_repo staged-unowned)
printf 'x\n' >> "$S/a.txt"; printf 'staged\n' > "$S/s.txt"; git -C "$S" add s.txt
git -C "$S" stash push -q --include-untracked -m probe -- a.txt
expect "a pathspec stash carries a staged unowned path" "$(git -C "$S" diff --name-only HEAD 'stash@{0}')" "s.txt"

# Staged deletions and renames: git 2.34's pathspec stash fails on them, so
# step 2 unstages the owned paths first. Unstaged, they carry.
X=$(new_repo staged-moves)
printf 'gone\n' > "$X/d.txt"; printf 'old\n' > "$X/o.txt"; git -C "$X" add d.txt o.txt
git -C "$X" -c user.email=t@example.com -c user.name=t commit -q -m more
git -C "$X" rm -q d.txt; git -C "$X" mv o.txt n.txt; printf 'fresh\n' > "$X/f.txt"; git -C "$X" add f.txt
git -C "$X" restore --staged -- d.txt o.txt n.txt f.txt
git -C "$X" stash push -q --all -m "revloop:feat/m" -- d.txt o.txt n.txt f.txt; RC=$?
same "unstaged, the moves stash cleanly"  "$RC" "0"
same "and leave the checkout clean"       "$(git -C "$X" status --porcelain -uall)" ""
XID=$(git -C "$X" stash list -1 --format=%H)
OUT=$(create "$X" feat/m new m)
WX="$X/.revloop/worktrees/revloop-wt-m"
git -C "$WX" stash apply -q "$XID"
same "the worktree holds the deletion, the rename and the new file" \
  "$(git -C "$WX" status --porcelain -uall | sort | tr '\n' ' ')" " D d.txt  D o.txt ?? f.txt ?? n.txt "

# An addition staged with git add -f is ignored once unstaged: --include-untracked
# leaves it behind with exit 0 and a clean status, which is why step 2 uses --all.
I=$(new_repo forced)
mkdir -p "$I/node_modules"; printf 'forced\n' > "$I/node_modules/kept.js"
git -C "$I" add -f node_modules/kept.js; git -C "$I" restore --staged -- node_modules/kept.js
git -C "$I" stash push -q --include-untracked -m probe -- node_modules/kept.js; RC=$?
same "--include-untracked exits 0 on an ignored addition" "$RC" "0"
same "but makes no entry"                                 "$(git -C "$I" stash list | wc -l | tr -d ' ')" "0"
same "and the plain status does not show it"              "$(git -C "$I" status --porcelain -uall -- node_modules/kept.js)" ""
git -C "$I" stash push -q --all -m "revloop:feat/i" -- node_modules/kept.js
same "--all with the pathspec carries it"                 "$(git -C "$I" stash list -1 --format=%gs)" "On main: revloop:feat/i"
same "and --ignored shows it left the checkout"           "$(git -C "$I" status --porcelain -uall --ignored -- node_modules/kept.js)" ""
OUT=$(create "$I" feat/i new i)
git -C "$I/.revloop/worktrees/revloop-wt-i" stash apply -q "$(git -C "$I" stash list -1 --format=%H)"
same "and the worktree holds it"                          "$(cat "$I/.revloop/worktrees/revloop-wt-i/node_modules/kept.js")" "forced"
WI="$I/.revloop/worktrees/revloop-wt-i"
same "check-ignore names it as ignored once unstaged"     "$(git -C "$I" check-ignore --no-index -- node_modules/kept.js)" "node_modules/kept.js"
same "applied, it is invisible to the plain status"       "$(git -C "$WI" status --porcelain -uall)" ""
git -C "$WI" add node_modules/kept.js 2>/dev/null; RC=$?
same "and a plain git add refuses it"                     "$RC" "1"
git -C "$WI" add -f -- node_modules/kept.js
same "staged again with -f, the status shows it"          "$(git -C "$WI" status --porcelain -uall)" "A  node_modules/kept.js"
git -C "$WI" stash push -q --include-untracked -m "revloop:feat/i leftover"
same "and step 12's leftover push keeps it"               "$(git -C "$I" stash show --name-only 'stash@{0}')" "node_modules/kept.js"

# A deletion of a tracked file that matches an ignore rule: check-ignore names
# it too, so step 2 notes only additions (A) as ignored, and step 4 leaves a
# staged deletion alone, since git add fails on a path in neither index nor tree.
D=$(new_repo ignored-deletion)
mkdir -p "$D/node_modules"; printf 'old\n' > "$D/node_modules/gone.js"
git -C "$D" add -f node_modules/gone.js
git -C "$D" -c user.email=t@example.com -c user.name=t commit -q -m track
git -C "$D" rm -q node_modules/gone.js
mkdir -p "$D/node_modules"; printf 'new\n' > "$D/node_modules/added.js"; git -C "$D" add -f node_modules/added.js
same "check-ignore names the deletion as well" "$(git -C "$D" check-ignore --no-index -- node_modules/gone.js)" "node_modules/gone.js"
NOTED=$(for p in node_modules/gone.js node_modules/added.js; do
  [ "$(git -C "$D" status --porcelain -uall -- "$p" | cut -c1)" = A ] && git -C "$D" check-ignore --no-index -- "$p"; done)
same "only the addition is noted"              "$NOTED" "node_modules/added.js"
git -C "$D" add node_modules/gone.js 2>/dev/null; RC=$?
same "git add fails on a staged deletion"      "$RC" "128"

# A rename onto an ignored name: porcelain shows R, and its destination is new in
# the index, so step 2 notes it with the additions; the source never is.
N=$(new_repo ignored-rename)
mkdir -p "$N/node_modules"; git -C "$N" mv -f a.txt node_modules/renamed.js
same "porcelain shows the rename as R" "$(git -C "$N" status --porcelain -uall)" "R  a.txt -> node_modules/renamed.js"
NOTED=$(git -C "$N" status --porcelain -uall | while IFS= read -r l; do
  case "$l" in A\ *) p=${l#???};; [RC]\ *) p=${l#* -> };; *) continue;; esac
  git -C "$N" check-ignore --no-index -- "$p"; done)
same "the destination is noted, the source not" "$NOTED" "node_modules/renamed.js"
git -C "$N" restore --staged -- a.txt node_modules/renamed.js
git -C "$N" stash push -q --all -m "revloop:feat/n" -- a.txt node_modules/renamed.js
OUT=$(create "$N" feat/n new n)
WN="$N/.revloop/worktrees/revloop-wt-n"
git -C "$WN" stash apply -q "$(git -C "$N" stash list -1 --format=%H)"
same "applied, the destination is invisible"    "$(git -C "$WN" status --porcelain -uall)" " D a.txt"
git -C "$WN" add -f -- node_modules/renamed.js
same "staged again, it shows as an addition"    "$(git -C "$WN" status --porcelain -uall | sort | tr '\n' ' ')" " D a.txt A  node_modules/renamed.js "

# --- the fence and a work worktree -------------------------------------------
# The block records nothing, so the checkout's fence names a dirty work
# worktree another's and leaves it with its change.
FOUT=$( cd "$X" && bash "$FENCE" 2>&1 )
expect "the checkout's fence names a work worktree another's" "$FOUT" "WORKTREE=other path=$WX"
same   "and leaves it on disk"            "$(test -d "$WX" && echo PRESENT)" "PRESENT"
same   "with its change"                  "$(git -C "$WX" status --porcelain -uall | wc -l | tr -d ' ')" "4"

# A worktree step 3's block made from inside the work worktree is recorded in
# the work worktree's own ledger; the fence run there sweeps it.
mkdir -p "$TMP/scratch"; MW="$TMP/scratch/revloop-wt-measure"
git -C "$WX" worktree add -q --detach "$MW" HEAD
WXD=$(git -C "$WX" rev-parse --absolute-git-dir)
mkdir -p "$WXD/revloop"; git -C "$MW" rev-parse --show-toplevel >> "$WXD/revloop/worktrees.txt"
FOUT=$( cd "$WX" && bash "$FENCE" 2>&1 )
expect "the fence inside the work worktree sweeps its measuring worktree" "$FOUT" "WORKTREE=removed path=$MW"
expect "naming the work worktree itself another's" "$FOUT" "WORKTREE=other path=$WX"
same   "and ends swept"                   "$(printf '%s\n' "$FOUT" | tail -1)" "WORKTREE=swept removed=1 other=1 ledger=ok"
same   "the work worktree stays"          "$(test -d "$WX" && echo PRESENT)" "PRESENT"

# --- the removal -------------------------------------------------------------
# What is left over is stashed and an ignored file does not block.
mkdir -p "$WC/node_modules"; printf 'x\n' > "$WC/node_modules/m.js"
OUT=$(remove "$H" "$WC" feat/c)
refute "a dirty worktree is removed"       "$(git -C "$H" worktree list)" "revloop-wt-c"
same   "and its directory is gone"         "$(test -e "$WC" && echo PRESENT)" ""
expect "its leftovers are a named entry"   "$(git -C "$H" stash list)" "revloop:feat/c leftover"
expect "and the block reads its id back"   "$OUT" "revloop:feat/c leftover"
LID=$(git -C "$H" stash list -1 --format=%H)
FOUT=$( cd "$H" && bash "$FENCE" 2>&1 )
same   "the checkout's fence then has nothing to do" "$(printf '%s\n' "$FOUT" | tail -1)" "WORKTREE=swept removed=0 other=0 ledger=ok"

# The run made no commit, so step 12 restores: the branch goes, the change comes back.
same   "the branch is still at the start point" "$(git -C "$H" rev-parse feat/c)" "$(git -C "$H" rev-parse main)"
git -C "$H" branch -q -d feat/c
git -C "$H" stash apply -q "$LID"; drop "$H" "$LID"
same   "the change is back in the checkout" "$(git -C "$H" status --porcelain -uall | sort | tr '\n' ' ')" " M a.txt ?? b.txt ?? other.txt "
same   "and no entry is left"               "$(git -C "$H" stash list)" ""

# A clean worktree with only an ignored file is removed too.
OUT=$(create "$A" feat/i new i)
WI="$A/.revloop/worktrees/revloop-wt-i"
mkdir -p "$WI/node_modules"; printf 'x\n' > "$WI/node_modules/m.js"
OUT=$(remove "$A" "$WI" feat/i)
refute "an ignored file does not block removal" "$(git -C "$A" worktree list)" "revloop-wt-i"
refute "and no entry is made for it"            "$(git -C "$A" stash list)" "feat/i leftover"

# Leftovers that cannot be stashed: the removal refuses and the worktree stays.
OUT=$(create "$A" feat/u new u)
WU="$A/.revloop/worktrees/revloop-wt-u"
printf 'theirs\n' > "$WU/a.txt"; git -C "$WU" -c user.email=t@example.com -c user.name=t commit -q -am theirs
printf 'ours\n' > "$A/a.txt"; git -C "$A" -c user.email=t@example.com -c user.name=t commit -q -am ours
git -C "$WU" -c user.email=t@example.com -c user.name=t merge -q main >/dev/null 2>&1
expect "a conflicted merge leaves an unmerged path" "$(git -C "$WU" status --porcelain)" "UU a.txt"
OUT=$(remove "$A" "$WU" feat/u)
same   "a worktree whose leftovers cannot be stashed stays" "$(test -d "$WU" && echo PRESENT)" "PRESENT"
expect "with its conflict"                  "$(git -C "$WU" status --porcelain)" "UU a.txt"
refute "and no leftover entry claims it"    "$(git -C "$A" stash list)" "feat/u leftover"

# --- a pull request's branch, as parallel.md step 5 takes it ----------------
# Only on the remote: `existing` makes a local branch that tracks it.
O="$TMP/origin.git"; git init -q --bare -b main "$O"
P=$(new_repo parent); git -C "$P" remote add origin "$O"; git -C "$P" push -q origin main
U="$TMP/author"; git clone -q "$O" "$U"
git -C "$U" switch -q -c feat/pr
printf 'pr\n' > "$U/pr.txt"; git -C "$U" add pr.txt
git -C "$U" -c user.email=t@example.com -c user.name=t commit -q -m pr
git -C "$U" push -q origin feat/pr
git -C "$P" fetch -q
same   "the parent has no local branch yet" "$(git -C "$P" rev-parse --verify --quiet refs/heads/feat/pr)" ""
OUT=$(create "$P" feat/pr existing pr-7)
WP="$P/.revloop/worktrees/revloop-wt-pr-7"
expect "a remote-only branch gets a worktree" "$OUT" "WORKTREE_DIR=$WP"
same   "at the pull request's head"           "$(git -C "$WP" rev-parse HEAD)" "$(git -C "$P" rev-parse origin/feat/pr)"
same   "tracking the branch, not the base"    "$(git -C "$WP" rev-parse --abbrev-ref '@{upstream}')" "origin/feat/pr"
remove "$P" "$WP" feat/pr >/dev/null

# Behind: `git fetch origin <ref>:<ref>` brings a branch no worktree holds up to the head.
printf 'more\n' >> "$U/pr.txt"; git -C "$U" -c user.email=t@example.com -c user.name=t commit -q -am more
git -C "$U" push -q origin feat/pr
git -C "$P" fetch -q
git -C "$P" merge-base --is-ancestor refs/heads/feat/pr origin/feat/pr; same "the local branch is behind" "$?" "0"
git -C "$P" fetch -q origin feat/pr:feat/pr
same   "the fetch brings it up to the head" "$(git -C "$P" rev-parse feat/pr)" "$(git -C "$P" rev-parse origin/feat/pr)"

# Siblings share .git/config. A branch that already tracks origin/<ref> pushes
# without -u and needs no config write, so a sibling holding the lock is harmless.
C="$TMP/config-lock"; git clone -q "$O" "$C"; git -C "$C" switch -q feat/pr
printf 'c\n' > "$C/c.txt"; git -C "$C" add c.txt
git -C "$C" -c user.email=t@example.com -c user.name=t commit -q -m c
: > "$C/.git/config.lock"
git -C "$C" push -q origin HEAD 2>/dev/null; same "a plain push succeeds while config is locked" "$?" "0"
same   "and keeps the upstream"             "$(git -C "$C" rev-parse --abbrev-ref '@{upstream}')" "origin/feat/pr"
expect "a -u push needs the config lock"    "$(git -C "$C" push -u origin HEAD 2>&1)" "could not lock config file"
rm -f "$C/.git/config.lock"

summary "work-worktree"
