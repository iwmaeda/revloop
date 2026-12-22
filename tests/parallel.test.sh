#!/usr/bin/env bash
# Pins the rules of procedures/parallel.md that keep a parallel run safe, and
# runs the stock-taking jq programs it takes from procedures/pr-order.md against
# recorded REST payloads. tests/pr-order.test.sh runs the block around them.
# Needs a jq binary, pinned in mise.toml, for the second half.
# Literal backticks are the text under test, not expansions.
# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "parallel:"

P="$ROOT/procedures/parallel.md"
R="$ROOT/procedures/remote-loop.md"
O="$ROOT/procedures/pr-order.md"
if [ ! -f "$P" ]; then
  FAIL=$((FAIL + 1)); printf '  FAIL procedures/parallel.md is missing\n'
  summary "parallel"; exit 1
fi
# The prose wraps at 100 columns and expect matches within a line.
FLAT=$(tr '\n' ' ' < "$P" | tr -s ' ')
RFLAT0=$(tr '\n' ' ' < "$R" | tr -s ' ')

# --- who does what ---
expect "the parent runs no loop"                 "$FLAT" '**This session runs no loop.**'
expect "each child is a run of its own"          "$FLAT" 'Each child is a run of its own'
expect "children never get the merge"            "$FLAT" 'Never pass `--merge`, `--parallel` or `--no-worktree`'
expect "children run unattended"                 "$FLAT" 'the children run with `--auto`'
expect "the parent checks a child's claim"       "$FLAT" '`child-claim-mismatch`'
expect "merges go one at a time, oldest first"   "$FLAT" 'in ascending number, one at a time'
expect "a moved base is checked before a merge"  "$FLAT" 'gh api "repos/{owner}/{repo}/compare/<base>...<head>"'
expect "GitHub's own merge is verified"         "$FLAT" 'git fetch -q origin "refs/pull/<pr>/merge"'
expect "a stale merge ref skips"                "$FLAT" '`merge-ref-stale`'
expect "an overlap with the moved base skips"    "$FLAT" '`base-overlap`'
expect "a red merge result skips"                "$FLAT" '`merge-result-red`'
expect "a failed merge stops the merging"        "$FLAT" 'On `MERGE=failed`, stop merging and never re-fire the PUT'
expect "every worktree is removed on any ending" "$FLAT" 'on every ending from step 5 on'
expect "a running child is stopped first"        "$FLAT" "stop that child's background task first"
refute "the procedure never deletes by force"    "$FLAT" 'git branch -D'
refute "nor removes a worktree by force"         "$FLAT" 'worktree remove --force'
expect "it never removes another run's worktree" "$FLAT" 'Never remove one here.'
expect "an untracked config file stops it"       "$FLAT" '`reason=config-untracked`'
expect "the marks are read after the CI wait"    "$FLAT" "its \`wait-ci\` fence, its step 9 active-marks read with the pull request's \`opened=\`, its mergeability read, and its \`merge\` fence"
expect "the merge stop shows each child's report" "$FLAT" "show its child's report"
expect "a child's ledger is swept before removal" "$FLAT" 'revloop/worktrees.txt`, run the `worktree-teardown` fence'
expect "a child gets --config as an absolute path" "$FLAT" 'add it as an absolute path into this checkout'
expect "a merge worktree goes in the child's ledger" "$FLAT" "run with \`<wt>\` as the working directory so that \`<wt>\`'s own ledger records it"
expect "the checkout's ledger is never swept"    "$FLAT" 'Never run the `worktree-teardown` fence from this checkout'
expect "children rotate field notes only by rename" "$FLAT" 'rotate it only by the rename rule 3 of the Field notes paragraph'
expect "the rule says a rename, never a truncate" "$RFLAT0" 'never by copying or truncating it'
expect "a push passes -u only with no upstream"   "$RFLAT0" 'Pass `-u` only when the branch has no upstream.'
expect "and reads the upstream back after it"    "$RFLAT0" 'After a `-u` push, read the upstream again.'
expect "the unset retries a config lock once"    "$RFLAT0" 'on `could not lock config file`, retry it once'
expect "local-loop keeps the same push rule" "$(tr '\n' ' ' < "$ROOT/procedures/local-loop.md" | tr -s ' ')" '`-u` only when the branch has no upstream and the upstream read back after it'
refute "nor is a sweep from the checkout asked"  "$FLAT" 'Then run the `worktree-teardown` fence from this checkout'

# --- the exclusions ---
for r in 'after #<m>' order-unknown stacked 'overlaps #<m>' next-run; do
  expect "the table excludes as $r" "$(grep -E '^ *\| `' "$P")" "| \`$r\`"
done
expect "and as whatever skip= says"              "$(grep -E '^ *\| Its' "$P")" '| Its `skip=`'
for r in fork-head draft not-yours base-head odd-ref checked-out local-diverged; do
  expect "skip= can say $r" "$(grep -E '^ *\| `' "$O")" "| \`$r\`"
done
expect "stock is taken with the shared block"    "$FLAT" 'Run the `open-prs` block of [`pr-order.md`](pr-order.md)'
expect "only ready pull requests are walked"     "$FLAT" 'Walk `ready=` in ascending number'

# --- the choice ---
expect "without --auto it asks with checkboxes"  "$FLAT" 'Without `--auto`, ask with checkboxes'
expect "--auto asks when a choice is left"       "$FLAT" 'With `--auto`, ask the same question only when step 3 excluded one as `overlaps` or `next-run`'
expect "the answer is the approval"              "$FLAT" 'The answer is the approval for what the children do.'
expect "the caps hold over an answer"            "$FLAT" "walk the chosen ones through step 3's \`overlaps\` and \`next-run\` rows again"
expect "nothing unchosen is added"               "$FLAT" 'Never add one that was not chosen.'
# A conflict with the base is the child's to resolve, so it excludes nothing.
for r in conflicts mergeability-unknown; do
  refute "the table does not exclude as $r" "$(grep -E '^ *\| `' "$P")" "| \`$r\`"
done
expect "a conflicting pull request is taken"     "$FLAT" 'A pull request that conflicts with its base, `mergeable=false` or `state=dirty`, is taken'
expect "the plan says children resolve conflicts" "$FLAT" 'they commit, push, reply and resolve a conflict with the base without stopping'

# --- the wiring in remote-loop.md ---
RFLAT=$(tr '\n' ' ' < "$R" | tr -s ' ')
expect "step 1 routes to parallel.md"            "$RFLAT" 'after the table, follow [`parallel.md`](parallel.md)'
expect "and caps n"                              "$RFLAT" '`reason=bad-parallel` unless `n` is a whole number from 2 to 5'
expect "and needs a worktree"                    "$RFLAT" '`reason=parallel-needs-worktree`'
expect "the preamble names the parent's limit"   "$RFLAT" '**A run with `--parallel <n>` takes no step after step 1 itself.**'
expect "Codex refuses the flag" "$(cat "$ROOT/procedures/codex-host.md")" 'reason=parallel-unsupported-host'

# --- the stock-taking programs ---
if ! command -v jq >/dev/null 2>&1; then
  echo "  note jq not installed; the stock-taking programs are not exercised here."
  summary "parallel"; exit $?
fi
FX="$ROOT/tests/fixtures/parallel"
PULLS=$(grep "^J='" "$O" | sed -E "s/^J='(.*)'\$/\\1/")
FILES=$(grep -F -- "--jq '.[]|.filename" "$O" | sed -E "s/^.*--jq '(.*)'[[:space:]]*\$/\\1/")
expect "the pull-request program is lifted" "$PULLS" '.number'
expect "the files program is lifted"        "$FILES" '.filename'

o=$(jq -r "$PULLS" < "$FX/pulls.json")
expect "a row carries every field"    "$o" "12 1111111111111111111111111111111111111111 main o/r feat/a false me 2026-12-01T09:00:00Z ,, title=Add a"
expect "a draft says so"              "$o" "main o/r fix/b true me"
expect "a declared dependency is listed" "$o" ",12, title=Fix b"
expect "a deleted head repo reads -"  "$o" "feat/a - feat/c false someone"
expect "one row per pull request"     "$(printf '%s\n' "$o" | grep -c .)" "3"

o=$(jq -r "$FILES" < "$FX/files.json")
expect "a changed file is listed"            "$o" "docs/a.md"
expect "a rename lists the new name"         "$o" "docs/new-name.md"
expect "and the old one, which can overlap"  "$o" "docs/old-name.md"
expect "nothing else"                        "$(printf '%s\n' "$o" | grep -c .)" "3"

summary "parallel"
