# Shared helpers for the fence tests.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0; FAIL=0

# Extract a fence and shrink its wall-clock budget so tests finish in seconds.
# If a substitution stops matching, the fence changed shape: fail loudly.
extract_accelerated() {
  local id="$1" out="$2" src
  src="$("$ROOT/tests/extract-fences.sh" "$id")"
  case "$id" in
    wait-verdict)
      grep -q 'SECONDS + 480' <<< "$src" || { echo "accel: budget pattern missing in $id" >&2; exit 2; }
      src="${src//SECONDS + 480/SECONDS + ${ACCEL_BUDGET:-3}}"
      src="${src//waited=480/waited=accel}"
      ;;
    wait-ci)
      grep -q 'seq 1 20' <<< "$src" || { echo "accel: loop pattern missing in $id" >&2; exit 2; }
      src="${src//seq 1 20/seq 1 ${ACCEL_CI_ITERS:-2}}"
      ;;
    delete-branch)
      grep -q 'sleep 5' <<< "$src" || { echo "accel: retry pattern missing in $id" >&2; exit 2; }
      src="${src//sleep 5/sleep 0}"
      ;;
  esac
  grep -q 'sleep 30' <<< "$src" && src="${src//sleep 30/sleep 1}"
  printf '%s\n' "$src" > "$out"
}

run_fence() { # run_fence <script> <fixture-dir>
  # Run from a throwaway repository with a real branch. CI checks out a detached
  # HEAD, which would send every fence to its no-branch guard.
  local d
  d=$(mktemp -d)
  git init -q "$d"
  git -C "$d" -c user.email=t@example.com -c user.name=t commit -q --allow-empty -m init
  (cd "$d" && REVLOOP_FIXTURE="$2" PATH="$ROOT/tests/bin:$PATH" bash "$1" 2>/dev/null)
  rm -rf "$d"
}

# Same, with a detached HEAD, where `git branch --show-current` prints nothing.
# The fixture is irrelevant: a fence that reaches `gh` has already failed.
run_fence_detached() { # run_fence_detached <script> <fixture-dir>
  local d
  d=$(mktemp -d)
  git init -q "$d"
  git -C "$d" -c user.email=t@example.com -c user.name=t commit -q --allow-empty -m init
  git -C "$d" checkout -q --detach
  (cd "$d" && REVLOOP_FIXTURE="$2" PATH="$ROOT/tests/bin:$PATH" bash "$1" 2>/dev/null)
  rm -rf "$d"
}

# A here-string, never a pipe: `grep -q` exits at the first match, and under
# pipefail the writer's SIGPIPE would turn that match into a miss.
expect() { # expect <label> <actual> <expected-substring>
  if grep -qF -- "$3" <<< "$2"; then
    PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"
  else
    FAIL=$((FAIL + 1)); printf '  FAIL %s\n       want substring: %s\n       got: %s\n' "$1" "$3" "$2"
  fi
}

refute() { # refute <label> <actual> <forbidden-substring>
  if grep -qF -- "$3" <<< "$2"; then
    FAIL=$((FAIL + 1)); printf '  FAIL %s\n       forbidden substring present: %s\n       got: %s\n' "$1" "$3" "$2"
  else
    PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"
  fi
}

summary() {
  printf '%s: %d passed, %d failed\n' "$1" "$PASS" "$FAIL"
  [ "$FAIL" -eq 0 ]
}
