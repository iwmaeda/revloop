#!/usr/bin/env bash
# Checks .agents/skills/*: one Codex skill per remote command, with the same
# reviewer, flags and reviewer notes as that command, the same clone
# resolution in each, and no Claude Code-only syntax. Also reads
# commands/remote-*.md and .codex-plugin/plugin.json.
# Literal $NAMES and backticks are the text under test, not expansions.
# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "skills:"

SKILLS=("$ROOT"/.agents/skills/*/SKILL.md)
REMOTE=("$ROOT"/commands/remote-*.md)

# An unexpanded glob is one path that does not exist; every sweep would read nothing and pass.
if [ ! -f "${SKILLS[0]}" ]; then
  FAIL=$((FAIL + 1)); printf '  FAIL .agents/skills/*/SKILL.md matched no file\n'
  summary "skills"
  exit 1
fi
if [ ! -f "${REMOTE[0]}" ]; then
  FAIL=$((FAIL + 1)); printf '  FAIL commands/remote-*.md matched no file\n'
  summary "skills"
  exit 1
fi

fm() { awk 'NR==1 { if ($0 != "---") exit; next } /^---$/ { exit } { print }' "$1"; }

# section <file> <heading> -> the lines under "## <heading>", up to the next "## ".
section() { awk -v h="## $2" '$0==h{p=1;next} /^## /{p=0} p' "$1"; }

# A command's text as its skill states it. Prettier pads table cells, so runs of
# spaces and dashes are collapsed; the arguments line names the host's syntax.
as_skill() {
  sed -E 's#\$\{CLAUDE_PLUGIN_ROOT\}/##g; s#/revloop:remote-#$revloop-remote-#g; s#his command#his skill#g' \
    | grep -v '^Arguments: ' | sed -E 's/ +/ /g; s/-{3,}/---/g'
}
squeeze() { grep -v '^Arguments: ' | sed -E 's/ +/ /g; s/-{3,}/---/g'; }

# --- one skill per remote command, and none for a local one ---
want=$(for c in "${REMOTE[@]}"; do printf 'revloop-%s\n' "$(basename "$c" .md)"; done | sort)
have=$(for s in "${SKILLS[@]}"; do basename "$(dirname "$s")"; done | sort)
# expect matches a substring per line, so the two lists are compared whole.
if [ "$have" = "$want" ]; then
  PASS=$((PASS + 1)); printf '  ok   the skills are exactly the remote commands\n'
else
  FAIL=$((FAIL + 1)); printf '  FAIL the skills and the remote commands differ\n'
  diff <(printf '%s\n' "$want") <(printf '%s\n' "$have") | sed 's/^/       /'
fi
refute "no skill drives the local loop" "$have" "-local-"

for s in "${SKILLS[@]}"; do
  dir=$(dirname "$s")
  name=$(basename "$dir")
  cmd="$ROOT/commands/${name#revloop-}.md"
  head=$(fm "$s")
  expect "$name declares its own name"       "$head" "name: $name"
  expect "$name declares a description"      "$head" "description:"
  refute "$name grants no allowed-tools"     "$head" "allowed-tools:"
  yaml="$dir/agents/openai.yaml"
  if [ -f "$yaml" ]; then
    expect "$name is not implicitly invocable" "$(cat "$yaml")" "allow_implicit_invocation: false"
    expect "$name's default prompt names it"   "$(cat "$yaml")" "\$$name"
  else
    FAIL=$((FAIL + 1)); printf '  FAIL %s has no agents/openai.yaml\n' "$name"
  fi
  [ -f "$cmd" ] || continue

  cdesc=$(fm "$cmd" | grep '^description:')
  expect "$name has its command's description" "$head" "$cdesc"

  for h in "The reviewer" "Flags" "What differs for this reviewer"; do
    a=$(section "$cmd" "$h" | as_skill)
    b=$(section "$s" "$h" | squeeze)
    if [ -n "$a" ] && [ "$a" = "$b" ]; then
      PASS=$((PASS + 1)); printf '  ok   %s states its command'"'"'s "%s"\n' "$name" "$h"
    else
      FAIL=$((FAIL + 1)); printf '  FAIL %s differs from its command under "## %s"\n' "$name" "$h"
      diff <(printf '%s\n' "$a") <(printf '%s\n' "$b") | sed 's/^/       /'
    fi
  done

  body=$(cat "$s")
  refute "$name holds no \${CLAUDE_PLUGIN_ROOT}" "$body" 'CLAUDE_PLUGIN_ROOT'
  refute "$name holds no \$ARGUMENTS"           "$body" '$ARGUMENTS'
  refute "$name names no remote command"        "$body" '/revloop:remote-'
  expect "$name names procedures/codex-host.md"  "$body" 'procedures/codex-host.md'
  expect "$name names procedures/remote-loop.md" "$body" 'procedures/remote-loop.md'
  # A definition it ships exists in the clone.
  while read -r def; do
    [ -n "$def" ] || continue
    if [ -f "$ROOT/$def" ]; then
      PASS=$((PASS + 1)); printf '  ok   %s resolves\n' "$def"
    else
      FAIL=$((FAIL + 1)); printf '  FAIL %s names %s, which does not exist\n' "$name" "$def"
    fi
  done < <(grep -oE '^\| *Definition +\| `reviewers/[a-z-]+\.json`' "$s" | grep -oE 'reviewers/[a-z-]+\.json')
done

# --- the clone is found the same way by every skill, never in the working tree ---
RUN=$(section "${SKILLS[0]}" "Run the procedure")
expect "the procedure is found through REVLOOP_PROCEDURE" "$RUN" '`$REVLOOP_PROCEDURE`'
expect "then beside the skill"                            "$RUN" '`../../../procedures/remote-loop.md`'
expect "then in ~/.revloop"                               "$RUN" '`$HOME/.revloop/procedures/remote-loop.md`'
expect "the working tree is never searched"               "$RUN" 'Never search the working tree'
expect "an unresolved procedure aborts"                   "$RUN" 'reason=procedure-unresolved'
for s in "${SKILLS[@]}"; do
  name=$(basename "$(dirname "$s")")
  if [ "$(section "$s" "Run the procedure")" = "$RUN" ]; then
    PASS=$((PASS + 1)); printf '  ok   %s runs the procedure like the others\n' "$name"
  else
    FAIL=$((FAIL + 1)); printf '  FAIL %s differs under "## Run the procedure"\n' "$name"
  fi
done

# --- the plugin's default prompt names a skill that exists ---
prompt=$(grep -oE '\$revloop[a-z-]*' "$ROOT/.codex-plugin/plugin.json" | sort -u)
expect "the plugin's default prompt names a skill" "$prompt" '$revloop'
for p in $prompt; do
  if [ -f "$ROOT/.agents/skills/${p#\$}/SKILL.md" ]; then
    PASS=$((PASS + 1)); printf '  ok   %s is a skill\n' "$p"
  else
    FAIL=$((FAIL + 1)); printf '  FAIL .codex-plugin/plugin.json names %s, which is no skill\n' "$p"
  fi
done

summary "skills"
