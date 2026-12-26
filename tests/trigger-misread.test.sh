#!/usr/bin/env bash
# Pins how procedures/remote-loop.md recovers a trigger the reviewer took for
# something other than a review request, and the focus it may put in one. The
# patterns are run in tests/jq-program.test.sh and the fence's side in
# tests/fence-verdict.test.sh.
# Literal backticks are the text under test, not expansions.
# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "trigger-misread:"

P="$ROOT/procedures/remote-loop.md"
flat() { tr '\n' ' ' | tr -s ' '; }
# step <n> -> the text of one numbered step of "## Steps"
step() { awk -v n="$1" '/^## /{p=0} $0 ~ "^"n"\\. "{p=1} $0 ~ "^"(n+1)"\\. "{p=0} p' "$P"; }
S7=$(step 7 | flat); S9=$(step 9 | flat); S11=$(step 11 | flat)
if [ -z "$S7" ] || [ -z "$S9" ] || [ -z "$S11" ]; then
  FAIL=$((FAIL + 1)); printf '  FAIL a step could not be lifted out of remote-loop.md\n'
  summary "trigger-misread"; exit 1
fi

# --- step 9: the first matching row decides, so the order is the rule ---
row() { step 9 | grep -nE '^ *\| ' | grep -F -- "$1" | head -1 | cut -d: -f1; }
before() { # before <label> <row text> <later row text>
  local a b
  a=$(row "$2"); b=$(row "$3")
  if [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ]; then
    PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"
  else
    FAIL=$((FAIL + 1)); printf '  FAIL %s (%s, %s)\n' "$1" "${a:-absent}" "${b:-absent}"
  fi
}
before "a misread is posted again before it aborts"  '(`misread-repost`)' '(`trigger-misread`)'
before "a clean phrase is read first"                'matching `cleanPatterns`' '(`misread-repost`)'
before "a foreign login is read first"               '`login=` not the configured reviewer' '(`misread-repost`)'
before "the re-post outranks a standing eyes mark"   '(`misread-repost`)' 'the active-marks read lists'
before "the abort does too"                          '(`trigger-misread`)' 'the active-marks read lists'
before "and neither is left to the skip row"         '(`trigger-misread`)' 'with any other bot body'
expect "the body is matched in full"        "$S9" '`cleanPatterns`, `rateLimitPatterns` and `misreadPatterns` against that'
expect "the skip row excludes a misread"    "$S9" 'the body matches none of `cleanPatterns`, `rateLimitPatterns` and `misreadPatterns`'
expect "no mark is added"                   "$S9" 'Add no 👀'

# --- step 7: what is posted ---
expect "the invariant names the state"      "$S7" 'Reviewer misread the trigger, `misread-repost`'
expect "the table counts six"               "$S7" 'Six states end that premise'
expect "the re-post is the trigger alone"   "$S7" 'The body is the reviewer'"'"'s trigger text alone, with no focus'
expect "it keeps the round"                 "$S7" '`head=`, `oid=` and `round=` unchanged and `attempt=2` added'
expect "three conditions hold for it"       "$S7" 'only (b), (c) and (e)'
expect "the cap does not refuse it"         "$S7" 'the cap does not refuse it'
refute "the cap bars every second trigger"  "$S7" 'At the cap there is no second trigger of any kind.'

# --- the focus reads as a review's scope ---
FOCUS=$(step 7 | grep -E '^ *@codex review .' || true)
expect "the example takes the documented form" "$FOCUS" '@codex review for '
refute "no example gives an instruction"       "$(grep -iE '\b(list|check|find|fix|report)\b' <<< "$FOCUS" | sed 's/^/ORDER /')" "ORDER "
refute "nor an account of the last round"      "$FOCUS" 'previous round'

summary "trigger-misread"
