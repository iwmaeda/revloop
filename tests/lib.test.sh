#!/usr/bin/env bash
# expect and refute read a match in a text longer than a pipe holds. Through a
# pipe, grep's early exit kills the writer and pipefail reports a miss.
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "lib:"

LONG="first$(printf '\nfiller line %s' $(seq 1 20000))"
# Run in a subshell, so an expected FAIL counts nothing here.
said() { ( "$@" ) | head -1 | awk '{ print $1 }'; }

expect "the text outgrows a pipe"            "$([ "${#LONG}" -gt 200000 ] && echo YES)" YES
expect "expect finds an early match in it"   "$(said expect x "$LONG" first)"  ok
expect "and a late one"                      "$(said expect x "$LONG" 'line 20000')" ok
expect "and still misses what is not there"  "$(said expect x "$LONG" absent)" FAIL
expect "refute sees an early match in it"    "$(said refute x "$LONG" first)"  FAIL
expect "and still passes what is not there"  "$(said refute x "$LONG" absent)" ok

summary "lib"
