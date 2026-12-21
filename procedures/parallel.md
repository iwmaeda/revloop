# Running the pull-request loop on several pull requests at once

This file is a procedure, followed by a run of a `remote-*` command or skill started with
`--parallel <n>`, after step 1 of [`remote-loop.md`](remote-loop.md). It picks the open pull requests
that can be reviewed side by side, gives each a work worktree, starts one child run per worktree,
and, with `--merge`, merges the ones that converged, one at a time, in this session.

**This session runs no loop.** It never commits, pushes, posts a trigger or a reply, or waits on a
verdict. Each child is a run of its own: the same command, started in its pull request's worktree,
whose session is that run's one runner under the preamble of [`remote-loop.md`](remote-loop.md). This
session's writes are the worktrees, the merges and the removals.

The flags are the run's, parsed and checked by step 1. `--merge` and `--auto` act here; `--rigor`,
`--max-rounds`, `--timeout` and `--config` pass to every child. `n` caps how many pull requests one run takes.
`<pr>` below is a pull request's number.

## Steps

1. Check what this run starts from.

   - If `.revloop.json` exists and `git ls-files -- .revloop.json` prints nothing, abort with
     `reason=config-untracked`: a worktree holds only tracked files, so no child would read it.
     Moving it to `.revloop/config.txt`, which every worktree reads from this checkout, clears it.
   - Every worktree under `.revloop/worktrees/` belongs to a run, running or interrupted. Never
     remove one here. Step 3 excludes its branch as `checked-out`; name each in the report.

2. Take stock. Every call here reads; none writes.

   ```bash
   git fetch
   gh api graphql -f query='query{viewer{login}}' --jq .data.viewer.login
   gh repo view --json nameWithOwner -q .nameWithOwner
   gh api --paginate "repos/{owner}/{repo}/pulls?state=open&per_page=100" \
     --jq '.[]|"\(.number) draft=\(.draft) repo=\(.head.repo.full_name // "-") base=\(.base.ref) author=\(.user.login) oid=\(.head.sha) ref=\(.head.ref)"'
   git worktree list --porcelain             # a "branch refs/heads/<ref>" line is checked out
   ```

   Then, for each pull request the first rows of step 3 leave in, in ascending number:

   ```bash
   gh api "repos/{owner}/{repo}/pulls/<pr>" --jq '"mergeable=\(.mergeable) state=\(.mergeable_state) oid=\(.head.sha) opened=\(.created_at)"'
   gh api --paginate "repos/{owner}/{repo}/pulls/<pr>/files?per_page=100" --jq '.[]|.filename,(.previous_filename // empty)'
   git rev-parse --verify --quiet "refs/heads/<ref>"            # a local branch, if any
   git merge-base --is-ancestor "refs/heads/<ref>" "<oid>"      # 0: it is at or behind the head
   ```

   A non-zero exit from `gh` is a failed read, never an empty one: abort with `reason=api`.
   `mergeable` can read `null` while GitHub computes it; read it once more after a few seconds.

3. Choose. Walk the pull requests in ascending number and take each that no row excludes, until `n`
   are taken. Print every pull request with its outcome.

   | Excluded as      | When                                                                   |
   | ---------------- | ---------------------------------------------------------------------- |
   | `fork-head`      | `repo=` is not this repository                                         |
   | `draft`          | `draft=true`                                                           |
   | `stacked`        | `base=` is not the resolved base branch                                |
   | `not-yours`      | `author=` is not the viewer                                            |
   | `checked-out`    | A worktree has `ref` checked out, this checkout included               |
   | `local-diverged` | A local `ref` exists, differs from `oid=` and is not an ancestor of it |
   | `overlaps #<m>`  | A file it changes is one a pull request already taken changes          |
   | `next-run`       | `n` are already taken                                                  |

   A pull request that conflicts with its base, `mergeable=false` or `state=dirty`, is taken: its
   child merges the base in and resolves the conflict, as step 5 of [`remote-loop.md`](remote-loop.md)
   says. Print it as `conflicts (the child resolves)`, and one still `mergeable=null` on the second
   read as `mergeability unknown`.

   Step 5 brings a local `ref` that is behind `oid=` up to it. For a pull request excluded as
   `checked-out` by this checkout, say that switching the checkout to the base branch lets the next
   run take it. The checkout's own uncommitted changes belong to no pull request here: leave them
   untouched.

   If nothing is taken, report and finish.

4. Show the plan and stop for confirmation, unless `--auto`. Print the table, each child's command
   line in full, and that the children run with `--auto`: they commit, push, reply and resolve a
   conflict with the base without stopping. This stop is the approval for that.

5. Make each worktree. For each pull request taken, from this checkout:

   - Bring a local `ref` that is behind up to `oid=` with `git fetch origin "<ref>:<ref>"`. Note
     whether a local `ref` existed before this step: a branch this run creates is its to delete.
   - Apply rule 2 of the Field notes paragraph of [`remote-loop.md`](remote-loop.md) to
     `.revloop/worktrees/`, then run that file's step 2 block with `B` the `ref`, `F=existing` and
     the slug `pr-<pr>`. If it fails, exclude the pull request as `worktree-refused`.
   - Run each `setup` command from step 1's table in the worktree. If one fails, exclude the pull
     request as `setup-failed`.
   - Check that `git -C "<wt>" rev-parse HEAD` prints `oid=`. If not, exclude the pull request as
     `head-mismatch`.

   Remove the worktree of a pull request excluded here as step 9 says.

6. Start the children. One background shell per worktree, all in this step, never two for one pull
   request:

   ```bash
   cd "<wt>" && claude -p "<command> --auto --rigor <level> --max-rounds <rounds> --timeout <dur>" --permission-mode auto
   ```

   - `<command>` is the name of the command that started this run, such as
     `/revloop:remote-codex-loop`. When this run has `--config <path>`, add it as an absolute path
     into this checkout: the file may be one no worktree holds.
   - The values are step 1's resolved ones. Never pass `--merge`, `--parallel` or `--no-worktree`.
   - Fire each with `run_in_background` and wait for each to finish. Do not poll it.
   - A child cannot ask: a stop it would make ends its run, and so does a call its permission mode
     refuses.

7. Read each child as it finishes. Its output is its last message. Take the last `RUN=` line by its
   keys; with none, the child's result is `child-no-result`. Then, for a `RUN=converged` child,
   check these facts here, and on any that fails record `child-claim-mismatch` and merge nothing of
   it:

   ```bash
   git -C "<wt>" rev-parse HEAD                      # must equal the child's head=
   git -C "<wt>" status --porcelain -uall -b         # the header alone, with no [ahead N]
   gh api "repos/{owner}/{repo}/pulls/<pr>" --jq '"state=\(.state) oid=\(.head.sha)"'   # open, at head=
   ```

   Also run step 7's `round-markers` read of [`remote-loop.md`](remote-loop.md) with the worktree as
   the working directory: its newest marker row must read `at_head=true by=oid`.

   These checks show where the child stopped, not how it read the verdict: the convergence gate and
   the sufficiency test ran in the child alone.

8. Merge, with `--merge` only, once every child has finished. Take the pull requests that passed
   step 7 in ascending number, one at a time.

   First stop once for confirmation, unless `--auto`. For each pull request, show its child's report:
   every accepted finding with its rung and where the rung came from, every top-rung finding it did
   not fix, and its `Sufficiency:` block. This stop is the accepted-findings stop and the stop before
   merging of [`remote-loop.md`](remote-loop.md) step 12, for all of them.

   For each pull request:

   1. Ask GitHub whether the head holds the base branch as it is now:

      ```bash
      gh api "repos/{owner}/{repo}/compare/<base>...<head>" --jq '"behind=\(.behind_by)"'
      ```

   2. `behind=0` goes to 3. A failed read skips the pull request as `base-unknown`. Otherwise the
      base has moved past the head: compare what each side changed since their merge base.

      ```bash
      export GIT_NO_REPLACE_OBJECTS=1                 # in the same call as the reads below
      git fetch -q origin "+refs/heads/<base>:refs/remotes/origin/<base>" &&
        mb=$(git merge-base refs/remotes/origin/<base> "<head>") &&
        git diff-tree -r --no-renames --ignore-submodules=none --name-only "$mb" refs/remotes/origin/<base> &&
        echo -- &&
        git diff-tree -r --no-renames --ignore-submodules=none --name-only "$mb" "<head>"
      ```

      The lists come from the plumbing `diff-tree`, which reads no diff presentation setting, and
      name both ends of a rename. A non-zero exit skips the pull request as `base-unknown`. If a
      file is on both lists, skip the pull request as `base-overlap`. Otherwise verify the
      merge GitHub built, never one built here: local configuration and attributes can change a
      local merge's tree. Read GitHub's test merge and the base branch's tip, and fetch the merge:

      ```bash
      gh api "repos/{owner}/{repo}/pulls/<pr>" --jq '"mergeable=\(.mergeable) merge=\(.merge_commit_sha)"'
      gh api "repos/{owner}/{repo}/git/ref/heads/<base>" --jq '"base_oid=\(.object.sha)"'
      export GIT_NO_REPLACE_OBJECTS=1                 # in the same call as the two lines below
      git fetch -q origin "refs/pull/<pr>/merge"
      git rev-parse FETCH_HEAD FETCH_HEAD^1 FETCH_HEAD^2
      ```

      `mergeable=false` skips the pull request as `base-conflict`; a later run of the command on it
      resolves the conflict. Go on only when the three ids are `merge=`, `base_oid=` and `<head>`,
      in that order. Otherwise read all of it once more a few seconds later, and skip as
      `merge-ref-stale` if it still differs. Then make a worktree `<mt>` at `merge=` with step 3's
      block of [`remote-loop.md`](remote-loop.md), run with `<wt>` as the working directory so that
      `<wt>`'s own ledger records it and with `GIT_NO_REPLACE_OBJECTS=1` exported in the same call.
      Check that `<mt>`'s index holds GitHub's tree before verifying it, and skip as
      `merge-ref-stale` if not. The check compares objects, so no diff, submodule or file-mode
      setting changes its answer:

      ```bash
      export GIT_NO_REPLACE_OBJECTS=1                 # in the same call as the lines below
      [ "$(git -C "<mt>" write-tree)" = "$(git rev-parse "<merge>^{tree}")" ] && echo tree=github
      ```

      The worktree's files are checked out through the repository's own filters and attributes,
      as every local verify run is.

      Then run the `setup` and verify commands in `<mt>`. Skip as `merge-result-red` if a command
      fails. Then `git worktree remove "<mt>"`; step 9's fence
      removes it if that refuses. Nothing from it is pushed.

   3. `cd "<wt>"`, then run, in this order and as [`remote-loop.md`](remote-loop.md) step 12 fires
      them, its `wait-ci` fence, its step 9 active-marks read with the pull request's `opened=`, its
      mergeability read, and its `merge` fence. Then `cd "<checkout>"`.

   A CI verdict other than `ALL_PASS` skips the pull request, and so does a marks row or a failed
   read, as `unclassified-comment`, and `mergeable=false` or `state=dirty`, as `base-conflict`. On
   `MERGE=ok`, go on to the next. On `MERGE=abort`, skip this one and go on. On `MERGE=failed`, stop
   merging and never re-fire the PUT. After the last, run `git pull --ff-only` in this checkout when
   it is on the base branch.

9. Remove every worktree step 5 made, on every ending from step 5 on. If this run must end while a
   child is still running, stop that child's background task first.

   For each, from this checkout:

   - When the child's ledger exists, at
     `$(git -C "<wt>" rev-parse --absolute-git-dir)/revloop/worktrees.txt`, run the
     `worktree-teardown` fence of [`remote-loop.md`](remote-loop.md) step 12 with the worktree as
     the working directory.
   - Run that step's removal block. If the leftover push fails or the removal refuses, keep the
     worktree and name it. A leftover entry stays and is reported, since there is nothing to restore.
   - Delete a branch step 5 created whose pull request merged, with `git branch -d`, never `-D`.

   Never run the `worktree-teardown` fence from this checkout: its ledger can list another run's
   worktrees. Step 8's worktrees are in their `<wt>`'s ledger, which the first bullet sweeps.

10. Report:

    - One row per pull request taken: its number, branch, the child's `RUN=` line, its rounds and
      accepted findings, the merge result or the skip reason, and what its removal printed.
    - Every pull request excluded, with its reason, and the `next-run` ones.
    - Every worktree step 1 found, every leftover entry kept, everything the fences printed, and any
      field note a child wrote.
    - Each unexercised path this run took.

    This report has no `RUN=` line of its own; each child's is in its row.

## Notes

- A child's `git fetch` can fail on a ref another child holds locked;
  [`remote-loop.md`](remote-loop.md) has it retry once. Children share `.git/config` too: step 5's
  worktrees track `origin/<ref>`, so a child's push writes no config, and steps 1 and 5 of that
  file retry a write that loses the lock.
- `n` children trigger the same reviewer at once and can exhaust its quota. Such a child ends with
  `reason=reviewer-rate-limited`; a later run takes the pull request again.
- Children append field notes to the main worktree's `.revloop/field-notes.txt`, one `>>` write a
  line, and rotate it only by the rename rule 3 of the Field notes paragraph of
  [`remote-loop.md`](remote-loop.md) gives.
- A merge built in step 8 tests the merge result with the verify commands only. It cannot see a
  conflict they do not cover.

## Unexercised paths

None of these has run against live data. A run that takes one says so in the report and appends a
field note under the rules of [`remote-loop.md`](remote-loop.md).

- **The whole procedure.** No run has taken stock, chosen, or started a child.
- **The children's permission mode.** A child refused a call ends with no `RUN=` line.
- **A child's fence fired in the background.** `claude -p` waits for background tasks only up to
  `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS`; a longer wait ends the child with no `RUN=` line.
- **Step 7's checks of a child's claim.** Never failed. They do not re-read the verdict.
- **A child that resolves a conflict with the base.** No conflicting pull request has been taken.
- **Step 8's merge built over a moved base.** Does not fail closed: verify may pass a broken merge.
- **Step 8's fetch of GitHub's test merge, and `merge-ref-stale`.** Fails closed.
- **Step 8's serial merges, and `MERGE=failed` between them.**
- **Step 9 after a child was stopped mid-run.**
- **Concurrent fetches in sibling worktrees.**
