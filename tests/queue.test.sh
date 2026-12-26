#!/usr/bin/env bash
# Pins the rules of procedures/queue.md that keep an unattended queue safe, and
# its wiring in the procedures, commands and docs that name it. The fence it
# holds is run by tests/fence-delete-branch.test.sh.
# Literal backticks are the text under test, not expansions.
# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "queue:"

Q="$ROOT/procedures/queue.md"
if [ ! -f "$Q" ]; then
  FAIL=$((FAIL + 1)); printf '  FAIL procedures/queue.md is missing\n'
  summary "queue"; exit 1
fi
# The prose wraps at 100 columns and prettier pads tables; expect matches within a line.
flat() { tr '\n' ' ' < "$1" | tr -s ' '; }
FLAT=$(flat "$Q")
RFLAT=$(flat "$ROOT/procedures/remote-loop.md")
OFLAT=$(flat "$ROOT/procedures/pr-order.md")

# --- what it runs ---
expect "one session runs every loop"          "$FLAT" 'in this session, which is the one runner of every loop it runs'
expect "one loop at a time"                   "$FLAT" "A pull request's loop ends, its worktree removed, before the next one starts."
expect "it runs the procedure's own steps"    "$FLAT" 'Run steps 2 to 12 of [`remote-loop.md`](remote-loop.md) on it as the chosen pull request'
expect "autopilot is three flags"             "$FLAT" '`--autopilot` sets `--merge`, `--auto` and, when no `--rigor` was typed, `--rigor thorough`.'
expect "nothing asks which or in what order"  "$FLAT" '**This run asks nothing about which pull request to take or in what order.**'
expect "the stop points stay without --auto"  "$FLAT" 'apply to each pull request without `--auto`'

# --- the set and the order ---
expect "the set never grows"                  "$FLAT" 'The set never grows afterwards'
expect "stock is taken with the shared block" "$FLAT" 'Run the `open-prs` block of [`pr-order.md`](pr-order.md)'
expect "and taken again before each, from a fresh fetch" "$FLAT" '3. Take the next one. Run `git fetch` and the `open-prs` block again'
expect "dependencies come first"              "$FLAT" 'take the first whose `after=` names none of what is left'
expect "then the order given"                 "$FLAT" 'in the order `--pr` gave, or in ascending number'
for r in not-open other-base 'after #<m>' order-unknown; do
  expect "one is left out as $r"              "$(grep -E '^ *\| `' "$Q")" "| \`$r\`"
done
expect "and as whatever skip= says"           "$(grep -E '^ *\| Its' "$Q")" '| Its `skip=`'
expect "and as a cycle"                       "$FLAT" 'leave them all out as `cycle`'
expect "merging waits for the parent's merge" "$FLAT" '| Merging: `after=` names any open pull request |'
expect "a failure holds back what waits on it" "$FLAT" '| Not merging: `after=` names one that failed here, or waits on one that did |'
expect "the checkout's own changes stay"      "$FLAT" "This checkout's own work is no part of the set."
expect "a release needs a clean checkout"     "$FLAT" '`git status --porcelain -uall` prints nothing and `git rev-parse HEAD` equals its `oid=`'
expect "an empty set ends the run"            "$FLAT" 'When the set is empty, stop with `reason=nothing-to-review` and go to step 8.'

# --- the update before the review ---
expect "the target is merged in first"        "$FLAT" 'before the first review, so that the review and CI both cover'
expect "GitHub makes that merge"              "$FLAT" 'gh api -X PUT "repos/{owner}/{repo}/pulls/<pr>/update-branch" -f expected_head_sha=<oid>'
expect "at the head that was read"            "$FLAT" 'check that `git rev-parse "<new>^1"` prints the old `oid=`'
expect "a conflict is step 5's"               "$FLAT" 'go on with the old `oid=`, and step 5 of [`remote-loop.md`](remote-loop.md) resolves it'
expect "anything else ends it"                "$FLAT" '`reason=base-update-failed`'
expect "an updated head is verified"          "$FLAT" 'runs in full on its first arrival'
expect "step 3 says so too"                   "$RFLAT" 'neither does the first arrival on a head [`queue.md`](queue.md) had GitHub update'

# --- the deletion ---
expect "only autopilot deletes"               "$FLAT" 'Under `--autopilot`, run the fence below as soon as the merge fence prints `MERGE=ok`'
expect "before the branch is left"            "$FLAT" 'before step 12 leaves the branch or removes the worktree'
expect "no other way"                         "$FLAT" 'Never delete a branch another way'
F=$("$ROOT/tests/extract-fences.sh" delete-branch)
expect "the fence leases the deletion"        "$F" '--force-with-lease="refs/heads/$B:$SHA" ":refs/heads/$B"'
expect "and pushes once"                      "$(grep -oE 'git push' <<< "$F" | grep -c .)" "1"
refute "and forces nothing"                   "$(grep -E 'git push' <<< "$F" | grep -oE -- ' (--force|-f)( |$)| \+' | sed 's/^/FORCE/')" "FORCE"
expect "step 12 points at it"                 "$RFLAT" '`delete-branch` fence of [`queue.md`](queue.md)'

# --- going on, stopping, reporting ---
expect "a failure leaves the others their turn" "$FLAT" 'A failure of its own leaves the others their turn.'
for r in reviewer-rate-limited trigger-misread no-verdict api 'MERGE=failed'; do
  expect "the run stops on $r"                "$FLAT" "\`$r\`"
done
expect "a refused merge is the user's"        "$FLAT" 'never make it another way'
expect "the record survives a summary"        "$FLAT" "it is what survives a summary of this session's context"
expect "and the procedure is read again"      "$FLAT" 'also read this file and [`remote-loop.md`](remote-loop.md) again in full'
expect "the run ends with its own line"       "$FLAT" 'QUEUE=done merged=2 converged=0 failed=1 skipped=1'
expect "it lists what never ran"              "$FLAT" '## Unexercised paths'

# --- the wiring ---
expect "step 1 routes to queue.md"            "$RFLAT" 'after the table, follow [`queue.md`](queue.md)'
for r in queue-with-parallel bad-pr-list queue-needs-main-worktree; do
  expect "step 1 can abort with $r"           "$RFLAT" "\`reason=$r\`"
done
expect "step 1 does not choose for it"        "$RFLAT" 'Without `--parallel`, `--pr` or `--autopilot`, follow [`pr-order.md`](pr-order.md)'
expect "autopilot has no configuration key"   "$RFLAT" '`--merge`, `--auto`, `--autopilot`, `--rigor`, `--pr`, `--no-worktree`, `--parallel` and the choice of reviewer have no configuration key'
expect "pr-order leaves the choice to it"     "$OFLAT" 'With `--pr` or `--autopilot`, [`queue.md`](queue.md) uses the block alone'
expect "the level page knows the default"     "$(flat "$ROOT/procedures/rigor-levels.md")" '`--autopilot` sets `thorough` when no level is typed'
expect "Codex runs it"                        "$(flat "$ROOT/procedures/codex-host.md")" '`--pr` and `--autopilot` run as written'
expect "the schema grants no key"             "$(cat "$ROOT/schema/revloop.schema.json")" '--autopilot'
expect "the doc names the fifth fence"        "$(flat "$ROOT/docs/permissions.md")" 'There are five fences'

summary "queue"
