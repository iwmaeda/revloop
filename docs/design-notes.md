# Design notes

Why the loops work the way they do. The rules themselves are in [`procedures/`](../procedures/).

## The baseline timestamp

The wait takes the newest trigger as its baseline and accepts a verdict that arrives after it.

| Baseline | Consequence                                                                                                                          | Class                             |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------- |
| Too new  | A verdict that already arrived is dropped: the round times out, or finishes clean over a dropped comment that should have stopped it | Liveness; safety for that comment |
| Too old  | A previous round's "no issues" is accepted as this round's                                                                           | Safety                            |

Findings that arrive as a review are also bound to a commit. A terminal comment is bound only by
time, so the baseline never moves backwards: walking back to an older trigger when no verdict is
found would trade a timeout for a false clean result. Moving it forward is allowed, which is why a
round may re-post its trigger once, and why a later run may re-take a rate-limited trigger.

A review drawn by a hand-typed trigger is read only when it is by the configured reviewer and
GitHub's `commit_id` for it equals HEAD. Such a round never converges or merges; the loop then opens
an ordinary round. If no review by the configured reviewer stands at HEAD or at an ancestor of it,
the run aborts instead, and a later run opens that round.

## Why the loop marks its own triggers

The wait has to recognise a trigger, and matching by name also matches ordinary comments such as
`@someone review this before merging`. So revloop appends a marker to the trigger it posts, and
matches that:

```text
<!-- revloop:trigger v=1 reviewer=codex bot=chatgpt-codex-connector head=1a2b3c4d oid=<full commit sha> round=3 -->
```

- `bot=` filters out every other bot before classification, so a deploy-preview or coverage comment
  cannot end the wait.
- `oid=`, `round=` and `attempt=` keep the run's state on the pull request, so an interrupted run
  resumes without local state. `head=` is the short form of `oid=`, for display.
- Reviewer identity reaches the wait through this comment and never through a configuration file.
- A hand-typed `@codex review` still anchors a baseline, but it carries no `head=` and no `bot=`, so
  the bot filter admits any bot and a verdict behind it is not bound to a commit.

## Permission rules and fence bytes

A Claude Code permission rule matches the start of a command string. Three decisions follow.

- `gh api` calls use `repos/{owner}/{repo}/`, which `gh` expands from the current remote, so the
  rules can be scoped to one repository.
- `-X POST`, `-X PUT`, `-X PATCH` and `--paginate` have their own rules, because the flag comes
  before the path.
- The fences take no arguments. A script that embedded a pull-request number or a path would differ
  on every run and be prompted for every time. The fences resolve the repository, the branch and the
  pull request themselves, and the teardown fence finds the worktrees to remove in
  `revloop/worktrees.txt` under the checkout's git directory.

The fences are inline in the procedure instead of shipped as script files. Behind a path, a plugin
update could change what runs under a grant given once. Inline, an edit changes the command string
and asks every user to approve it again. For the same reason no configuration value reaches a fence,
and the list of interim comments the wait ignores lives inside the fence. A comment that list does
not name is ruled by step 9's skip bullet instead, which can add a reaction from your account to it,
and a firing of the fence whose fetch shows one drops that comment. What the loop does with it and
what adding that 👀 can cost is ruled by that bullet, the marked-`cid=` bullet, step 7's condition (d),
step 11's gate and step 12, which count a 👀 from any account where the fence drops only yours.

## Two procedures, seven commands

The remote loop waits for a verdict that arrives later, from a GitHub App. The local loop reads the
output of a command on your machine. About half of the remote procedure handles the wait, so the
local loop is a separate procedure, and it cites the shared preparation steps by number.

The reviewer is chosen by the command you type. It decides which bot the wait listens to, which
severity rungs block and whether a merge is available, so each command offers only the flags that
apply to its reviewer. Every `remote-*` command runs one procedure and every `local-*` command runs
the other.

## The rigor level

`--rigor` sets the acceptance floor, the round cap, the sweeps a round owes after a fix, and a
sufficiency test before the run finishes. The specification is
[`procedures/rigor-levels.md`](../procedures/rigor-levels.md); the operator's summary is in
[Configuration](configuration.md#the-rigor-level).

- The floor decides when the loop may stop. It never decides what is read: every finding is
  fetched, classified, answered and listed in the report.
- The sufficiency test can keep a run going. It cannot end one early.
- The floor is measured on one ladder, `critical > high > medium > low`, and a reviewer's
  `severityMap` maps its own rungs onto it. `severityLevels` records what the reviewer emits; the map
  is a judgement, so step 1 prints the resulting floor before the first round.
- The loop never ranks findings itself, because it is the party that has to fix them. When a
  reviewer emits no severity, at `minimal` and `standard` a separate subprocess grades the findings.
  The grader is not told the floor and does not see the session, and every rung it assigns is marked
  `graded`. Nothing
  establishes that its rungs are accurate, so a graded convergence is a weaker result than one on the
  reviewer's own rungs.
- `--rigor`, `--merge` and `--auto` have no configuration key, because the configuration file comes
  from the repository under review. A level with an acceptable band refuses `--merge --auto`: the
  merge would follow accepted findings that nobody read.

## What a local run does not establish

A local reviewer on the same model that wrote the code is not an independent check. Running it as a
subprocess keeps it from reading the session's reasoning, and the default review model of a
subprocess with `{reviewModel}`, `sonnet`, is usually a different model from the one doing the
fixing. A skill reviewer runs on the session's model. It is still weaker than a separate reviewer.

A clean local run is a pre-flight. It reduces the defects present when the remote review starts; it
does not mean the change has been reviewed. That is why the local commands never merge.

## Where the local loop publishes

The local loop pushes the branch and opens a pull request unless `--no-publish` is given. When it
publishes depends on the reviewer's `requiresPr`.

| `requiresPr` | Publishes               | Why                                                                                                 |
| ------------ | ----------------------- | --------------------------------------------------------------------------------------------------- |
| `true`       | Before every round      | The reviewer cannot run without a pull request, which must exist and match HEAD                     |
| `false`      | Once, after convergence | A reviewer that resolves its own target may resolve a different one once the branch has an upstream |

On a fork, without an `origin`, or with a remote that is not GitHub, the run aborts and names
`--no-publish`.

## Field notes

When a round takes an unexercised path, aborts, or sees unexpected latency, the procedure appends one
line to `.revloop/field-notes.txt`. The notes are for people: the loop never reads them as input,
never stages them, and caps the file at 500 lines.

`.revloop/` ignores itself. Unless git tracks anything under `.revloop/` or an existing
`.revloop/.gitignore` does not hide the file, in which case nothing is written there, the first
write into it is `.revloop/.gitignore` containing `*`, so the
notes, the grader's input and `.revloop/config.txt` stay out of `git status` without a rule in your
own `.gitignore`.

Every file revloop writes in `.revloop/` other than `.gitignore` ends in `.txt`, including the
configuration, which holds JSON. A tool that reads only the top-level `.gitignore`, such as
prettier, does not see that rule, and whether JSON passes a formatter depends on the project's
settings. The directory stays in the checkout because Claude Code's allow rules do not pre-approve a write under `.git`.

Step 1 moves `.revloop/field-notes.md` and `.revloop/config.json` to these names. When git tracks
anything under `.revloop/`, it moves neither: a `.revloop/config.json` git tracks stays where it is
and is read.

The worktree ledger is not in that directory. It lives under the checkout's git directory, where no
git command reports it.

## Work worktrees

A run takes tens of minutes, most of it waiting. It works in a worktree of its own so that the
checkout it started from stays free for other work, though not for another loop, and so that the
fences, which resolve the pull request from the current branch, never read another loop's branch.

- The worktree lives under `.revloop/worktrees/`, inside the checkout. Claude Code keeps a `cd` only
  within the session's working directories, and `.revloop/.gitignore` already hides the directory
  from git.
- The change moves into the worktree instead of being copied, so a merge pulled into the checkout
  meets no duplicate edit. A run that commits nothing puts it back.
- The removal never forces. What is left over is stashed first; when that or the removal fails, the
  worktree stays.
- A work worktree is in no ledger, so the teardown fence, which forces, never removes one. Another
  run's fence, or a later run's, would otherwise take an interrupted run's uncommitted change with
  it. Worktrees for measuring are recorded in the work worktree's own ledger and swept inside it.
- The carry refuses a staged path the change does not own: a pathspec stash still records the whole
  index, so the path would travel into the worktree and the next commit.
- A run started inside a linked worktree stays there. Such a run is already isolated, and nesting a
  worktree in it would leave the ledger in a git directory the removal deletes.

## Choosing a pull request

A `remote-*` run orders the open pull requests before it starts, and takes the one that must merge
first when there is exactly one.

- Only dependencies order them: a target branch, contained commits, or a declaration in the body.
  A guess from age, size or CI could spend review rounds, or a merge, on the wrong branch.
- `--auto` does not suppress the question: no flag has said which pull request to work on.
- Work in the checkout outranks the order, because starting a run on a branch is a choice. The run
  never moves off it unasked.
- A base branch at the head of a pull request, as in a release from `develop` to `main`, is no stack
  parent: everything that targets it would otherwise wait on the release.
- A commit git cannot read makes the order unknown, never empty.
- A body can only place its own pull request later. It cannot move another one.

## Pull requests in turn

`--pr` and `--autopilot` run one loop after another in the session that was started, instead of a
child run each as `--parallel` does. The stop points can then still ask, the fences and grants are
the session's own, and Codex can run them. The cost is one long context, so the run records each
result in a file and reads the procedures again after a summary.

- A merge moves the base branch under every pull request still waiting. A run that merges therefore
  updates each branch before its review, so that no merge rests on a review or a CI run of an older
  base. GitHub makes that merge, so no local setting shapes it.
- A flag that names the pull requests answers the question of which to take, so none is asked. Only
  dependencies move one ahead of another.
- `--autopilot` defaults to `thorough` because nobody reads an accepted finding before the merge.
- A pull request stacked on a merged branch is pointed elsewhere before the branch is deleted: only a
  deletion GitHub makes itself is documented to do that.

## Parallel runs

`--parallel <n>` splits a run in two roles. The session that started it asks which pull requests
to run, makes their worktrees, merges and removes; it runs no loop. Each pull request's loop is a child run
of the same command, started with `claude -p` in that pull request's worktree.

- A child is a run of its own, not a session the parent hands steps to, so the one-runner rule holds
  as written. It reads the procedure from the plugin and its working directory is its worktree, so
  the fences run byte-identical.
- A child starts with `--permission-mode auto`, because a `claude -p` session inherits neither the
  parent's grants nor its permission mode, and it cannot answer a prompt.
- Pull requests that change the same file never run side by side: their fixes and their merges
  would meet.
- Merges are serial and in the parent. After one merges, the next one's CI ran against an older
  base. Disjoint files and GitHub's own test merge, run through `verify`, stand in for a fresh CI
  run and review; a conflict that `verify` cannot see still reaches the base branch.

## Conflicts with the target branch

A `remote-*` run checks the pull request's target branch before each push and again at the
convergence gate. When the target conflicts with the branch, the run merges it in, resolves the
conflict, runs verify and pushes the merge, and the next round reviews it. Without `--auto` the run
shows the resolution and stops before committing it.

- Merge, never rebase: a rebase needs a force push, which the loop never makes.
- A target that moved but merges cleanly is left alone. A merge commit opens a review round, which
  counts against `--max-rounds`.
- The check is a trial merge in the run's working tree, undone when it is clean. It fetches the
  target by an explicit refspec, ignores replacement refs, and pins the strategy and the merge
  settings to git's defaults. A `merge` attribute cannot be pinned, so GitHub's mergeability
  decides whenever it describes HEAD, in either direction.
- `--parallel` verifies GitHub's own test merge before merging, never a merge built locally.
- The check at the gate keeps a run from converging on a pull request that cannot merge. A conflict
  that appears during the CI wait stops the run before the merge fence, and the next run resolves
  it.
- The local commands do not check: their after-convergence publish would push a merge no review
  read.
- Under `--parallel`, a conflicting pull request is taken, and its child resolves the conflict.

## Tests

`tests/extract-fences.sh` extracts the fences from the procedures and runs them against recorded API
responses through a `gh` stub, so the tests exercise the shipped text. `## Unexercised paths` in each
procedure lists what has not been observed against a live reviewer.

Only stable REST and GraphQL surfaces of `gh` are used, and the loop never branches on the `gh`
version.
