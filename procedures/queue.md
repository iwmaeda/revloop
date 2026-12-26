# Running the pull-request loop on several pull requests in turn

This file is a procedure, followed by a run of a `remote-*` command or skill started with `--pr` or
`--autopilot`, after step 1 of [`remote-loop.md`](remote-loop.md). It takes the pull requests one at
a time and runs steps 2 to 12 of that file on each, in this session, which is the one runner of every
loop it runs. A pull request's loop ends, its worktree removed, before the next one starts.

| Flags                  | The set                            | Merges         | Deletes the merged branch |
| ---------------------- | ---------------------------------- | -------------- | ------------------------- |
| `--pr <list>`          | The numbers listed                 | With `--merge` | No                        |
| `--autopilot`          | Every open one this run could take | Yes            | Yes                       |
| `--autopilot --pr <…>` | The numbers listed                 | Yes            | Yes                       |

`--autopilot` sets `--merge`, `--auto` and, when no `--rigor` was typed, `--rigor thorough`. Every
rule on those flags applies to it. "Merging" below means a run with `--merge` or `--autopilot`.
`<pr>` is a pull request's number.

**This run asks nothing about which pull request to take or in what order.** The flag named them.
The stop points of [`remote-loop.md`](remote-loop.md) apply to each pull request without `--auto`.

## Steps

1. Fix the set. Run the `open-prs` block of [`pr-order.md`](pr-order.md) and leave out each pull
   request a row below holds for, the first that does. The set never grows afterwards: a pull request
   opened later is a later run's.

   | Left out as  | When                                                                                |
   | ------------ | ----------------------------------------------------------------------------------- |
   | `not-open`   | `--pr` lists it and no `PR=` row has it                                             |
   | Its `skip=`  | `skip=` is not `-`, unless this checkout can release it, below                      |
   | `other-base` | Without `--pr`: `base=` is neither the resolved base branch nor a `ref=` in the set |

   One that reads `checked-out` because the `HEAD` row names it stays in the set when
   `git status --porcelain -uall` prints nothing and `git rev-parse HEAD` equals its `oid=`. Release
   its branch with `git switch <base>` after step 2, and note it. If the switch fails, leave it out as
   `checked-out`.

   This checkout's own work is no part of the set. Leave its changes untouched, and say so when it is
   on a branch with no pull request.

2. Print the plan and go on. List the set in the order step 3 would take it, each with its `after=`
   evidence, and say where that differs from the order `--pr` gave. List every pull request left out
   with its reason, and the branches this run would delete. When the set is empty, stop with
   `reason=nothing-to-review` and go to step 8.

3. Take the next one. Run `git fetch` and the `open-prs` block again: a merge or a push since the
   last read changes `oid=`, `base=` and `after=`, and a commit git does not have yet reads
   `after=?`. Go through what is left of the set in the order `--pr` gave, or in ascending number,
   and take the first whose `after=` names none of what is left. When every one names another, leave
   them all out as `cycle`.

   Then leave it out, and take the next, when a row holds:

   | Left out as     | When                                                                       |
   | --------------- | -------------------------------------------------------------------------- |
   | `not-open`      | It is no longer open                                                       |
   | Its `skip=`     | `skip=` is no longer `-`                                                   |
   | `after #<m>`    | Merging: `after=` names any open pull request                              |
   | `after #<m>`    | Not merging: `after=` names one that failed here, or waits on one that did |
   | `order-unknown` | Merging: it reads `after=?`                                                |

   Without merging, one that waits on an open pull request outside the set is taken, and the report
   names what it waits on.

4. When merging, bring its branch up to its target before the first review, so that the review and CI
   both cover the base branch the earlier merges left.

   1. When `base=` is the branch of a pull request this run merged, point it at that one's own
      `base=`. A failure, or any other branch printed, ends it with `reason=base-update-failed`:

      ```bash
      gh api -X PATCH "repos/{owner}/{repo}/pulls/<pr>" -f base=<base> --jq .base.ref
      ```

   2. Ask whether the head holds its target as it is now. `behind=0` goes to step 5, and a failed
      read ends it with `reason=api`.

      ```bash
      gh api "repos/{owner}/{repo}/compare/<base>...<oid>" --jq '"behind=\(.behind_by)"'
      ```

   3. Otherwise have GitHub merge the target into the branch, which needs no local merge and ignores
      local configuration:

      ```bash
      gh api -X PUT "repos/{owner}/{repo}/pulls/<pr>/update-branch" -f expected_head_sha=<oid> --jq .message
      gh api "repos/{owner}/{repo}/pulls/<pr>" --jq '"oid=\(.head.sha) mergeable=\(.mergeable) state=\(.mergeable_state)"'
      ```

      The PUT can answer before the head moves. Repeat the second line every few seconds, for up to a
      minute, until `oid=` changes. Then run `git fetch` and check that `git rev-parse "<new>^1"`
      prints the old `oid=`; if not, somebody else pushed, and the pull request ends with
      `reason=pr-head-advanced`. The new `oid=` replaces the old one from here on.

      When the PUT fails or the head stays, `mergeable=false` or `state=dirty` is a conflict: go on
      with the old `oid=`, and step 5 of [`remote-loop.md`](remote-loop.md) resolves it. Read
      `mergeable=null` once more. Anything else ends the pull request with
      `reason=base-update-failed`; print what `gh` printed.

   No verify has read a head this step made: step 3 of [`remote-loop.md`](remote-loop.md) runs in full
   on its first arrival.

5. Run steps 2 to 12 of [`remote-loop.md`](remote-loop.md) on it as the chosen pull request, starting
   with step 1's `pulls/<n>` read for its number. Rounds, `--max-rounds` and `--timeout` count for
   each pull request alone. Print its report when it ends, closed by its `RUN=` line. One that ended
   in step 4 gets the line with `rounds=0`.

   Under `--autopilot`, run the fence below as soon as the merge fence prints `MERGE=ok`, from where
   the run works and before step 12 leaves the branch or removes the worktree. Paste it without
   changing a byte.

   <!-- revloop:fence id=delete-branch -->

   ```bash
   set -uo pipefail
   set -f
   keep() { echo "BRANCH=kept reason=$*"; exit 0; }
   B=$(git branch --show-current 2>/dev/null) || B=
   [ -n "$B" ] || keep no-branch
   case $B in -*|*..*|*[!A-Za-z0-9._/-]*) keep odd-ref;; esac
   SHA=$(git rev-parse HEAD 2>/dev/null) || keep no-head
   D=$(timeout 25 gh repo view --json defaultBranchRef --jq .defaultBranchRef.name 2>/dev/null) || D=
   [ -n "$D" ] || keep api stage=setup
   [ "$B" != "$D" ] || keep default-branch
   PR=
   for _ in 1 2 3; do
     M=$(timeout 25 gh api "repos/{owner}/{repo}/pulls?state=closed&head={owner}:$B&per_page=100" \
       --jq '.[]|select(.merged_at != null and .head.repo.full_name == .base.repo.full_name)|"\(.head.ref) \(.head.sha) \(.number) \(.base.ref)"' 2>/dev/null) || keep api stage=merged
     read -r PR T < <(printf '%s\n' "$M" | awk -v b="$B" -v s="$SHA" '$1 == b && $2 == s { print $3, $4; exit }')
     [ -z "$PR" ] || break
     sleep 5
   done
   [ -n "$PR" ] || keep not-merged
   O=$(timeout 60 gh api --paginate "repos/{owner}/{repo}/pulls?state=open&per_page=100" \
     --jq '.[]|"\(.number) \(.base.ref) \(.head.ref) \(.head.repo.full_name == .base.repo.full_name)"' 2>/dev/null) || keep api stage=open
   n=$(printf '%s\n' "$O" | awk -v b="$B" '$3 == b && $4 == "true" { print $1; exit }')
   [ -z "$n" ] || keep "open-pr pr=$n"
   for n in $(printf '%s\n' "$O" | awk -v b="$B" '$2 == b { print $1 }'); do
     r=$(timeout 25 gh api -X PATCH "repos/{owner}/{repo}/pulls/$n" -f base="$T" --jq .base.ref 2>/dev/null) || r=
     [ "$r" = "$T" ] || keep "retarget pr=$n"
     echo "RETARGET=ok pr=$n base=$T"
   done
   at() { timeout 25 git ls-remote origin "refs/heads/$B" 2>/dev/null | awk -v r="refs/heads/$B" '$2 == r { print $1 }'; }
   L=$(at) || keep api stage=origin
   [ -n "$L" ] || { echo "BRANCH=gone pr=$PR branch=$B"; exit 0; }
   [ "$L" = "$SHA" ] || keep "moved pr=$PR"
   P=$(timeout 120 git push origin --force-with-lease="refs/heads/$B:$SHA" ":refs/heads/$B" </dev/null 2>&1)
   L=$(at) || keep "api stage=confirm pr=$PR"
   [ -n "$L" ] || { echo "BRANCH=deleted pr=$PR branch=$B"; exit 0; }
   printf '%s\n' "$P" | head -5
   keep "push-refused pr=$PR"
   ```

   The fence deletes only the branch checked out here, and only when a merged pull request of this
   repository had it as its head at exactly `HEAD`. First it points every open pull request that
   targets the branch at the merged one's target. The lease makes origin refuse the deletion when
   somebody pushed in between, so it deletes no commit the merge did not take.

   - `BRANCH=deleted`: gone from origin, read back.
   - `BRANCH=gone`: GitHub had deleted it, as its setting to delete merged branches does.
   - `BRANCH=kept`: still there, or not known to be gone. Say so in the report with the reason, and go
     on: the merge stands. `open-pr` is another pull request on the same branch, `moved` a push after
     the merge, `retarget` one that could not be pointed elsewhere, and `push-refused` a rule on origin.
   - `RETARGET=ok`: name that pull request and its new target in the report.
   - No `BRANCH=` line: the fence did not finish. Run it once more.

   Never delete a branch another way, and never one of a pull request this run did not merge.

6. Record it. Append one line to `<scratch>/queue.txt`: the number, its `ref=` and `base=`, its `RUN=`
   line or the reason it was left out, and its `BRANCH=` line. Read the file before taking the next
   pull request and before the report: it is what survives a summary of this session's context. After
   such a summary, also read this file and [`remote-loop.md`](remote-loop.md) again in full before
   going on.

7. Go on with step 3, or stop. A pull request failed when its `RUN=` line does not read `converged`,
   or when merging and it does not read `merge=ok`. A failure of its own leaves the others their
   turn. Stop the run, and leave out the rest as `not-reached`, on a cause the next one would meet too:

   - `reviewer-rate-limited`, `trigger-misread`, `no-verdict` and `api`;
   - `MERGE=failed`, whose merge may or may not have happened;
   - a work worktree step 12 could not remove;
   - a merge or a branch deletion the host's permission system refused. It is the user's to make:
     never make it another way.

8. End. When step 1 released a branch, or `--no-worktree` moved this checkout, switch back to the
   branch it was on with `git switch <branch>`, unless that branch's pull request merged. If the switch
   fails, name the branch and what git printed.

   Then report one row per pull request: its number, branch, `RUN=` line, accepted findings, whether
   its branch was updated in step 4, its merge and its `BRANCH=` line; or why it was left out. Say
   what to do about each failure, and that the same command takes up what is left. End the run's
   output with one `QUEUE=` line:

   ```text
   QUEUE=done merged=2 converged=0 failed=1 skipped=1
   QUEUE=stopped reason=reviewer-rate-limited merged=1 converged=0 failed=1 skipped=2
   ```

   `converged=` counts those that converged and were not to be merged, and `skipped=` every one left
   out, the ones step 1 left out included.

## Unexercised paths

None of these has run against live data. A run that takes one says so in the report and appends a
field note under the rules of [`remote-loop.md`](remote-loop.md).

- **The whole procedure.** No run has taken a second pull request.
- **Step 1's release of this checkout's branch, and step 8's return to it.**
- **Step 4's update of a branch by GitHub**, its wait for the new head, and `base-update-failed`.
  Fails closed.
- **Step 4's retarget of a stacked pull request.**
- **The `delete-branch` fence's deletion and `RETARGET=ok`.** The fence fails closed: `BRANCH=kept`.
- **Step 6's record, read after a summary of the context.** Does not fail closed: a lost record can
  leave a pull request out of the report.
- **Step 7's stops, and a call the host refused.**
