# Configuration

Every field is optional. With no file, revloop detects what it can; the rest is built in or comes from
`--rigor`, and step 1 prints each value with its source. The [schema](../schema/revloop.schema.json)
is machine-readable, and the [examples](../examples/) are a quick start.

```json
{
  "$schema": "https://raw.githubusercontent.com/iwmaeda/revloop/main/schema/revloop.schema.json",
  "version": 1,
  "project": {
    "verify": ["npm run check:all", "npm test"],
    "verifyNotes": "check:all does not run the tests; CI splits them into two jobs"
  },
  "defaults": { "maxRounds": 12 }
}
```

`$schema` enables editor completion. `version` is `1`; an unknown version aborts.

## Where the file lives

| File                  | Whose                   | In git                                                                                                    |
| --------------------- | ----------------------- | --------------------------------------------------------------------------------------------------------- |
| `.revloop.json`       | The team's              | Committed                                                                                                 |
| `.revloop/config.txt` | Yours, in this checkout | Ignored by `.revloop/.gitignore`, which the first run writes unless git tracks anything under `.revloop/` |

Exactly one file is read. When `.revloop/config.txt` exists, `.revloop.json` is not read and nothing
is merged from it. Step 1 prints a `config:` line naming the file it read.

`.revloop/config.txt` holds JSON. Its name keeps it out of reach of a project's formatters and
linters, so a project needs no rule for it, and editors do not apply `$schema` to it.

`.revloop/config.json`, the earlier name, is still read when `.revloop/config.txt` does not exist.
Step 1 moves it to the new name unless git tracks anything under `.revloop/`.

`.revloop/config.txt` must be tracked or ignored by git; otherwise the run aborts with
`config-not-ignored`. An existing `.revloop/.gitignore` is left as it is, and each file is checked on
its own: a field note it does not hide goes into the report, and a grader's input it does not hide is
skipped, which leaves every finding `ungraded` and blocking. To create the ignore file before the
first run:

```console
mkdir -p .revloop && printf '*\n' > .revloop/.gitignore
```

All three names follow the same schema and the same rules. A reviewer definition only you use can live in
`.revloop/` too, passed with `--config`. Name it `.txt`, as `.revloop/reviewer.txt`, for the same
reason.

## What is detected

| Value            | Detected from                                                                                                                                           |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `baseBranch`     | `gh repo view --json defaultBranchRef`; the `local-*` commands read `origin/HEAD` first, and with `--no-publish` use only that, asking if it is missing |
| `verify`         | Build files: `package.json`, `Makefile`, `pyproject.toml`, `Cargo.toml`, `go.mod`                                                                       |
| `branchPrefixes` | The prefixes used in the repository's commit subjects                                                                                                   |
| `commit.*`       | The last 20 commits: style, language, existing trailers                                                                                                 |

The `source` column of the step 1 table is `flag`, `config`, `detected`, `rigor`, `builtin` or
`answer`. `rigor` marks a round cap supplied by [the rigor level](#the-rigor-level), and `answer` a
pull request you chose when [the run asked](#which-pull-request-a-run-takes).

## When configuration is missing or wrong

| Situation                                           | Behaviour                                                           |
| --------------------------------------------------- | ------------------------------------------------------------------- |
| Neither file                                        | Detect what can be detected; the rest is built in or from `--rigor` |
| Both files                                          | Read `.revloop/config.txt` only                                     |
| `.revloop/config.txt` untracked and not ignored     | Abort (`config-not-ignored`)                                        |
| `.revloop.json` untracked and shown by git          | Read it. Step 1 suggests moving it to `.revloop/config.txt`         |
| Malformed JSON, or an unknown `version`             | Abort                                                               |
| Unknown key                                         | Ignored at runtime                                                  |
| `--config` names no readable file                   | Abort (`config-not-found`)                                          |
| `--config` names a file the reviewer schema rejects | Abort (`config-invalid`)                                            |
| No verify command found or configured               | Ask before continuing. With `--merge`, abort                        |

## `project`

| Key                | Meaning                                                    |
| ------------------ | ---------------------------------------------------------- |
| `baseBranch`       | Pull-request base. `null` means detect                     |
| `verify`           | Commands run before pushing. Write them as CI invokes them |
| `verifyNotes`      | What CI runs that `verify` does not                        |
| `setup`            | Commands run once in a new work worktree, before verify    |
| `branchPrefixes`   | Allowed topic-branch prefixes                              |
| `pr.titleLanguage` | Language for the pull-request title                        |

An umbrella check command often does not cover everything CI runs. Name the gap in `verifyNotes` so
the loop closes it before pushing; a red CI costs a review round.

A work worktree starts without installed dependencies, build output or a trusted toolchain. Put what
`verify` needs there in `setup`, for example `["mise trust", "mise run install"]` or `["npm ci"]`.
Step 1 prints the commands before they run. See [Work worktrees](#work-worktrees).

### `project.commit`

| Key               | Meaning                                                             |
| ----------------- | ------------------------------------------------------------------- |
| `style`           | Commit-subject convention, e.g. `conventional`                      |
| `subjectLanguage` | Language for the subject line                                       |
| `bodyLanguage`    | Language for the body                                               |
| `scopes`          | Allowed scopes, e.g. `["api", "web", "infra"]`                      |
| `verifiedLabel`   | Label introducing the list of commands that ran, e.g. `"Verified:"` |
| `trailers`        | Trailers to append. `{model}` expands to the running model's name   |
| `onePerRound`     | One commit per round instead of a split                             |

`{model}` is the model running the loop. A subprocess reviewer's model is set with `{reviewModel}`; see
[Choosing the review model](#choosing-the-review-model).

## `defaults`

A flag overrides its default. The order is the flag, then this block, then the built-in, which for
the round caps is the `--rigor` level's.

| Key              | Meaning                                                                            | Built-in             |
| ---------------- | ---------------------------------------------------------------------------------- | -------------------- |
| `maxRounds`      | Round cap for the `remote-*` commands                                              | From the rigor level |
| `localMaxRounds` | Round cap for the `local-*` commands                                               | From the rigor level |
| `timeout`        | Cumulative cap on waiting for one trigger's verdict, e.g. `"45m"`; `remote-*` only | `30m`                |

A round that re-posts its trigger waits about twice `timeout`, each attempt rounded up to whole 8-minute chunks.

## What is deliberately not configurable

`--merge`, `--auto`, `--autopilot`, `--rigor`, `--config`, `--no-worktree`, `--parallel` and `--pr`
are flags only. This file comes from the repository you are working in, including one you just
cloned, so it cannot turn on merging, remove a confirmation, lower the review bar or choose the
reviewer. `--model` has no key because its value is interpolated into a command line, and
`--no-publish` has none because a key that only turns publishing off grants nothing and nobody has
asked for one. The reviewer is chosen by the command you type.

Also fixed in the `remote-*` commands: the merge method (a merge commit), the CI check before a
merge, which endpoints the wait reads, the interim-comment patterns inside the wait fence, the round
number (counted from the trigger markers on the pull request) and the retry budget (one re-post per
round).

## Work worktrees

A run works in a git worktree of its own, at `.revloop/worktrees/revloop-wt-<slug>` inside the
checkout, and removes it on every ending. `--no-worktree` keeps the run in the checkout.

| Situation                                     | Behaviour                                                         |
| --------------------------------------------- | ----------------------------------------------------------------- |
| Uncommitted changes in the checkout           | The ones the change owns move into the worktree, unstaged         |
| A staged path the change does not own         | Abort (`staged-unowned`); unstage or commit it first              |
| Started on a topic branch                     | The checkout switches to the base branch to free the branch       |
| Creating the worktree fails                   | The change goes back to the checkout, then the run aborts         |
| Applying the change in the worktree fails     | The worktree and the stash entry stay, and the report names both  |
| The run makes no commit and does not merge    | The checkout goes back to where it was, with the change           |
| The run leaves uncommitted work after commits | It is kept as a stash entry named `revloop:<branch> leftover`     |
| The leftover cannot be stashed or removed     | The worktree stays, and the report names it                       |
| A merge                                       | A clean checkout pulls the base branch; a branch the run cut goes |
| Started inside a linked worktree              | The run stays there                                               |
| git tracks a file under `.revloop/`           | Abort (`worktree-root-unavailable`); use `--no-worktree`          |

No fence removes a work worktree, so an interrupted run's worktree stays with its change. Running
the same command inside it resumes that run there; `git worktree remove <path>` removes it.

Inside a linked worktree, `.revloop/config.txt`, `.revloop/config.json` and the field notes are read
from the main worktree's `.revloop/`. `.revloop.json` is read from the working tree.

A formatter or linter that reads only the top-level `.gitignore`, such as prettier or markdownlint
with `--dot`, reaches `.revloop/worktrees/` while a run is under way. Add `.revloop/` to its ignore
file.

## Which pull request a run takes

A `remote-*` run reads the open pull requests first and works out which must merge before which. It
takes one, and asks only when that does not decide. The specification is
[`procedures/pr-order.md`](../procedures/pr-order.md).

One pull request waits on another when:

- it targets the other's branch;
- the commits it adds over its own target include the other's head; or
- its body says `Depends on #12`, `Blocked by #12`, `Stacked on #12` or `Merge after #12`, on one
  line, with several numbers separated by commas or `and`.

| Situation                                                                     | Behaviour                                            |
| ----------------------------------------------------------------------------- | ---------------------------------------------------- |
| The checkout has work (a topic branch, unpushed commits, uncommitted changes) | It takes the checkout                                |
| The checkout has work, and it waits on an open pull request                   | It asks: the other one first, or the checkout anyway |
| No work, and one of your pull requests waits on nothing                       | It takes that one, without asking                    |
| No work, and several wait on nothing, or none does                            | It asks                                              |
| No work, and nothing it could take                                            | It ends (`nothing-to-review`)                        |

- It could take your own open pull requests, except drafts, forks, a branch checked out in a
  worktree, a local branch that has diverged, and a pull request from the base branch itself.
- `--auto` does not suppress the question. Where nobody can answer, as in `claude -p`, the run ends
  with `pr-order-unclear` and prints the order.
- To fix the choice yourself, name it with `--pr <n>`, or switch to the branch and run the command
  there.
- Pull requests that do not wait on each other are independent, whatever their age or CI state, so
  the run asks which comes first.
- Taking a pull request leaves the checkout's branch and changes alone. With `--no-worktree` the
  checkout switches to the branch, and only when it is clean.

The `local-*` commands do not choose: they work on the checkout.

## Running several pull requests

| Flags                    | Takes                                | Merges         | Stops to confirm | Remote branch |
| ------------------------ | ------------------------------------ | -------------- | ---------------- | ------------- |
| `--pr 12,15`             | Those, one after another             | With `--merge` | Unless `--auto`  | Stays         |
| `--autopilot`            | All of yours, one after another      | Yes            | No               | Deleted       |
| `--autopilot --pr 12,15` | Those, one after another             | Yes            | No               | Deleted       |
| `--parallel <n>`         | Up to `n` you pick, at the same time | With `--merge` | Unless `--auto`  | Stays         |

`--parallel` cannot be combined with `--pr` or `--autopilot`.

### One after another

`--pr <list>` and `--autopilot` run the whole loop on one pull request, then on the next, in the
session you started. Both also run on Codex. The specification is
[`procedures/queue.md`](../procedures/queue.md).

```console
/revloop:remote-codex-loop --pr 12,15
/revloop:remote-codex-loop --autopilot
```

- One that must merge first comes first, by the rules of
  [Which pull request a run takes](#which-pull-request-a-run-takes). Otherwise the order is the one
  you typed, or the oldest first. The run prints the order and asks nothing about it.
- The set is fixed at the start. It leaves out what a single run could not take, such as a draft or
  another account's pull request, and says why. `--autopilot` alone also leaves out one that targets
  neither the base branch nor another in the set.
- `--autopilot` is `--merge --auto --rigor thorough` for each. `--rigor exhaustive` is accepted too;
  `minimal` and `standard` abort (`unreviewed-accept-merge`).
- A run that merges has GitHub merge the target into each branch that is behind, before its review.
  This changes the head, so a pull request reviewed earlier is reviewed again.
- When one merges, a pull request stacked on it is pointed at the base branch.
- `--autopilot` deletes a branch only when origin still has it at the merged commit. It never deletes
  the default branch or one another open pull request uses. Without `--autopilot` a merged branch
  stays, unless the repository's own setting deletes it.
- When one fails, the run goes on with those that do not wait on it. It stops on a cause the next one
  would meet too, such as the reviewer's quota. Run the same command again to take up what is left.
- A checkout on the branch of a pull request in the set is switched to the base branch when it is
  clean and pushed, and switched back at the end unless that one merged.

### At the same time

`--parallel <n>` on a `remote-*` command reviews up to `n` open pull requests at once, `n` from 2
to 5. It needs the `claude` CLI and is not available on Codex. The specification is
[`procedures/parallel.md`](../procedures/parallel.md).

- It considers the pull requests a single run could take, on the base branch, that wait on no other
  open one, and prints every other with the reason it was skipped. A pull request that conflicts
  with the base branch is considered, and its child resolves the conflict.
- It then asks which to run, with checkboxes. Your answer starts the children. Of two that change
  the same file only the older runs, and never more than `n`.
- With `--auto` it asks only when a shared file or `n` would leave one out. Otherwise it starts all
  of them.
- Each pull request gets a work worktree and a child run of the same command, started with
  `claude -p … --auto --permission-mode auto` and the run's `--rigor`, `--max-rounds`, `--timeout`
  and `--config`. A child never merges.
- With `--merge`, the session that started the run merges, after every child has finished, one pull
  request at a time, oldest first. When an earlier merge has moved the base branch, a pull request
  whose files overlap what the base gained is skipped. Otherwise the merge result is built locally
  and must pass `setup` and `verify` before the pull request is merged at its reviewed commit.
- Every worktree is removed at the end. Uncommitted work a child left is kept as a stash entry.
- Your checkout's uncommitted changes are left alone and are not part of any pull request.

## The rigor level

`--rigor <level>` sets how strictly a run must finish. The default is `standard`. The full
specification is [`procedures/rigor-levels.md`](../procedures/rigor-levels.md).

| Level                    | Blocking           | Acceptable       | Round cap (remote / local) |
| ------------------------ | ------------------ | ---------------- | -------------------------- |
| `minimal`                | `critical`         | `high` and below | 3 / 2                      |
| `standard` **(default)** | `critical`, `high` | `medium`, `low`  | 5 / 3                      |
| `thorough`               | every finding      | none             | 10 / 5                     |
| `exhaustive`             | every finding      | none             | 15 / 8                     |

Severity is measured on one ladder, `critical > high > medium > low`. A reviewer's own rungs are
mapped onto it by `severityMap`, which is required whenever `severityLevels` is present. Step 1 prints
which of the reviewer's rungs block and which are acceptable before the first round.

| Situation                                                                                                                            | Behaviour                                                           |
| ------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------- |
| `<level>` is not one of the four                                                                                                     | Abort (`unknown-rigor-level`)                                       |
| `severityMap` is partial, names a rung outside `severityLevels`, is out of order, or maps a ladder of two or more rungs to one value | Abort (`bad-severity-map`), at `minimal` and `standard` only        |
| No `severityLevels`, at `minimal` or `standard`                                                                                      | Findings are graded; see below                                      |
| No `severityLevels`, at `thorough` or `exhaustive`                                                                                   | Nothing is graded                                                   |
| `minimal` or `standard` with `--merge --auto`                                                                                        | Abort (`unreviewed-accept-merge`)                                   |
| `minimal` or `standard` with `--merge`, after accepting a finding                                                                    | Stop for confirmation before the CI wait, listing what was accepted |

The level also sets:

- the round cap, when neither `--max-rounds` nor a `defaults` key supplies one;
- the sweeps a round owes after a fix: `minimal` names the class and checks for findings already
  fixed, `standard` adds the corpus sweep, `thorough` runs every sweep that applies, and `exhaustive`
  also enumerates the input space;
- the sufficiency test: before finishing, the run records whether the change is sufficiently reviewed
  for the level, as a `Sufficiency:` block in the report and, unless `--no-publish`, in the
  pull-request body.

An accepted finding is still read, answered and listed in the report. The level decides when the loop
may stop, never what it reads.

## Grading a reviewer that emits no severity

When the level is `minimal` or `standard` and the reviewer declares no `severityLevels`, a separate
subprocess estimates each finding's rung. Among the built-ins this applies to `claude`, `code-review`
and `ecc-review-pr`. It costs one more permission prompt per round; `--rigor thorough` avoids it.

- The grader runs on the review model: on the local commands the value of `--model`, or `sonnet`
  when it is omitted; on the remote commands always `sonnet`.
- It is not told the acceptance floor, does not see the loop's session, and fixes nothing.
- Step 1 prints `severity source` as `grader (<model>)`, and the grader's full command.
- Every rung it assigns is marked `graded` in replies, commits and reports.
- A finding it returns no rung for is treated as blocking and listed as `ungraded`.
- The run aborts when the grader fails (`grading-command-failed`) or its output cannot be parsed
  (`unparsed-grading-output`).

The specification is [`procedures/severity-grading.md`](../procedures/severity-grading.md).

## Reviewer definitions

Reviewers are not configured in this file. Each is a JSON document validated against
[`schema/reviewer.schema.json`](../schema/reviewer.schema.json). The five built-ins are in
[`reviewers/`](../reviewers/); pass your own with `--config <path>` on `remote-custom-loop` or
`local-custom-loop`. The file name is the reviewer's name and must match `^[a-z0-9][a-z0-9-]*$`.

| `kind`                     | Required              | Also takes                                                                 |
| -------------------------- | --------------------- | -------------------------------------------------------------------------- |
| `github-comment` (default) | `botLogin`, `trigger` | `markerTolerated`, `cleanPatterns`, `rateLimitPatterns`, `misreadPatterns` |
| `local-command`            | `invoke`, `command`   | `requiresPr`, `rateLimitPatterns`                                          |

Both kinds take `displayName`, `severityLevels`, `severityMap`, `expectedLatency` and `status`. A key
that belongs to the other kind is rejected.

| Key                 | Meaning                                                                                                                                                                    |
| ------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `invoke`            | `subprocess` runs `command` in a shell and reads its stdout. `skill` invokes it in this session                                                                            |
| `command`           | The command line, or the skill name. Printed in step 1; a command line is never pre-approved, and a skill stops for confirmation instead, which `--auto` does not suppress |
| `requiresPr`        | True when the command reads an open pull request and cannot run without one                                                                                                |
| `rateLimitPatterns` | What the reviewer says when it is out of quota. A match aborts the round and this run does not retry it; a later run does                                                  |
| `misreadPatterns`   | What the reviewer says when it takes the trigger for something other than a review request. The round posts the trigger once more, with no focus; a second match aborts    |

- Prefer `subprocess`. The reviewer then runs in its own context, and it is the only way to choose
  its model.
- With `requiresPr: true` the local loop publishes before every round. Otherwise it publishes once,
  after convergence. Under `--no-publish` it never publishes.
- There is no `effort` key. Put any depth argument inside `command`.
- In `rateLimitPatterns`, match the fixed part of the message, never a reset time or a count.
- Anchor each `misreadPatterns` entry at the start of the message, as in `cleanPatterns`.

To write one, see [Adding a reviewer](adding-a-reviewer.md).

## Choosing the review model

The local commands expand `{reviewModel}` in a reviewer's `command`:

```json
"command": "claude --model {reviewModel} -p \"/code-review medium\""
```

The placeholder expands to the value of `--model` if you typed it, and to `sonnet` otherwise. The
command spells its own flag. There is no configuration key for it.
A repository that wants a fixed model writes it literally in `command`.

| Situation                                                                                   | Behaviour                                                        |
| ------------------------------------------------------------------------------------------- | ---------------------------------------------------------------- |
| `command` has the placeholder                                                               | Expanded before the command is shown or run                      |
| No placeholder, no `--model`                                                                | The model is not pinned, and step 1 says so                      |
| No placeholder, `--model` given                                                             | Abort (`no-model-boundary`)                                      |
| `invoke: skill`, `--model` given                                                            | Abort (`no-model-boundary`): a skill runs on the session's model |
| A name outside `[A-Za-z0-9][A-Za-z0-9._:-]*`, such as one with `/`, `@`, a space or a quote | Abort (`unsafe-model-name`)                                      |
| `command` begins with the placeholder                                                       | Rejected by the schema                                           |

Reviewing on a different model from the one doing the fixing also makes the review more independent;
see [design notes](design-notes.md#what-a-local-run-does-not-establish).
