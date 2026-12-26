# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

Each release says whether a shell fence changed. Permission rules match a fence by its exact text,
so a changed fence asks every user for one re-approval. See
[`docs/permissions.md`](docs/permissions.md).

## [Unreleased]

## [0.23.0] - 2026-12-26

Fences: none changed.

### Added

- `misreadPatterns` in a `github-comment` reviewer definition: what the reviewer says when it takes
  the trigger for something other than a review request.

### Changed

- The focus a trigger may carry from round 2 is written `@codex review for <scope>`. It no longer
  recounts the last round or gives an instruction, which Codex can take for a coding task.

### Fixed

- `remote-codex-loop` goes on when Codex answers a trigger with
  `Starting coding tasks from PR comments is currently unavailable`. The round posts `@codex review`
  alone once, at once and under the same round number, and leaves no 👀 on the reply. It used to wait
  out `--timeout` and abort with `no-verdict`. A second such reply aborts with `trigger-misread`.

## [0.22.0] - 2026-12-22

Fences: `delete-branch` was added, which asks for one first approval under `--autopilot`. The other
four did not change.

### Added

- A `remote-*` run works out which open pull request must merge first and takes it when the checkout
  holds no work. When dependencies do not decide, or the checkout's branch waits on another open pull
  request, it asks, also under `--auto`. A run that cannot ask ends with `pr-order-unclear`. See
  `procedures/pr-order.md`.
- `--pr <list>` on the `remote-*` commands runs the loop on the listed pull requests, one after
  another. One that must merge first comes first. See `procedures/queue.md`.
- `--autopilot` on the `remote-*` commands takes every open pull request of yours in merge order:
  it reviews each at `--rigor thorough`, merges it and deletes its remote branch, without stopping. A
  failure holds back only the pull requests that wait on the failed one.
- `--parallel <n>` asks which pull requests to run, with checkboxes. With `--auto` it asks only when
  a shared file or `n` would leave one out.

### Changed

- On a clean base branch, a `remote-*` run takes an open pull request of yours and asks its reviewer
  for a review. With none it can take, it ends with `nothing-to-review`.
- `--parallel` leaves out a pull request that waits on another open one.
- `Bash(git rev-list:*)` and `Bash(git ls-remote:*)` join the git subcommands to grant one by one.

### Fixed

- Development: the test helpers no longer miss a match in long text when `grep` exits before the
  text is written.

## [0.21.0] - 2026-12-21

Fences: none changed.

### Added

- A run works in a git worktree of its own, at `.revloop/worktrees/revloop-wt-<slug>`, and removes it
  on every ending. The change the run owns moves into the worktree; a run that commits nothing puts
  it back, and uncommitted work left after a commit is kept as a stash entry. A staged path the
  change does not own aborts the run. No fence removes a work worktree. `--no-worktree`, on every
  command, keeps the run in the checkout.
- `project.setup`: commands run once in a new work worktree before verify.
- The report of every loop run ends with one `RUN=` line: the result, the pull request, HEAD and the
  round count.
- `--parallel <n>` on the `remote-*` commands runs the loop on up to `n` open pull requests at once,
  one `claude -p` child run per work worktree. With `--merge`, the session that started the run
  merges the converged ones one at a time, checking the base branch before each. Not available on
  Codex. See `procedures/parallel.md`.
- The `remote-*` commands resolve a conflict with the pull request's target branch. Before each push
  and at convergence, a run merges the target in when it conflicts, verifies the result and pushes
  it, and the next round reviews it. Without `--auto` the run shows the resolution and stops before
  committing it. A conflict that appears during the CI wait stops a `--merge` run before the merge.
  `--parallel` takes a conflicting pull request, and its child resolves the conflict.

### Changed

- Inside a linked worktree, `.revloop/config.txt`, `.revloop/config.json` and the field notes are
  read from the main worktree's `.revloop/`.
- After a merge from a work worktree, the checkout pulls the base branch and a branch the run cut is
  deleted.
- Field notes rotate at 500 lines by a rename to a unique name, never a copy or a truncation, and
  only the newest two retired files are kept.
- A push passes `-u` only when the branch has no upstream, and reads the upstream back after it. An
  upstream unset that loses the `.git/config` lock is retried once.
- Development: `.revloop/` is excluded from prettier and markdownlint, and `.revloop.json` sets
  `setup`.

## [0.20.0] - 2026-12-12

Fences: none changed.

### Added

- One Codex skill per remote command: `$revloop-remote-codex-loop`, `$revloop-remote-gemini-loop`,
  `$revloop-remote-claude-loop` and `$revloop-remote-custom-loop`, each taking its command's flags.
  `procedures/codex-host.md` holds what all four adapt on Codex.

### Changed

- The procedure names what started a run as a command or a skill, not only a command.
- `docs/permissions.md` shows how to hand Codex's approvals to auto-review, so a run on Codex need
  not ask you at each GitHub call or Git write. It no longer lists `untrusted`, which Codex rejects.

### Removed

- **Breaking:** the Codex router skill `$revloop`. Remove `~/.agents/skills/revloop` and copy the
  `revloop-*` skills in its place; see `docs/install.md`.

## [0.19.1] - 2026-11-02

Fences: `wait-verdict` changed (one re-approval).

### Fixed

- The wait fence ignores Codex's failure notice, an issue comment that opens with
  `Codex Review: Something went wrong`. A run used to mark it with a 👀 and read the answer that
  followed, then stop with `reason=unclassified-comment` at step 11's gate. A notice with no later
  answer now reads as `pending`, which reaches step 7's one re-post.
- `reviewers/codex.json` reads a clean comment that opens with an HTML comment, such as
  `<!-- codex-review-receipt:v1 -->`.

## [0.19.0] - 2026-10-31

Fences: none changed.

### Changed

- `.revloop/field-notes.md` is now `.revloop/field-notes.txt`, and `.revloop/config.json` is now
  `.revloop/config.txt`, which still holds JSON. Prettier does not read the nested
  `.revloop/.gitignore`, so the old names failed a project's local format and Markdown checks unless
  the project added a rule for them. No project rule is needed now, and any rule added for this can
  be removed.
- Step 1 moves both old names on the first run, before verify. Notes are appended when both names
  exist. When both configuration names exist, neither is moved and `.revloop/config.txt` is read. The
  move prompts once in a checkout, and a refused or failed move is reported without an abort.
- `.revloop/config.json` is still read when `.revloop/config.txt` does not exist, so a file git tracks
  keeps working where it is.
- Editors do not apply `$schema` to `.revloop/config.txt`.
- Update every host together. A version older than this one does not read `.revloop/config.txt` and
  falls back to `.revloop.json` or the defaults without saying so. It also writes a new
  `.revloop/field-notes.md`, which the next run of this version appends.
- Development: `mise run <task>` is the entry point for every project command, in CI and in
  `.revloop.json`. The npm scripts stay as the implementation. `mise tasks ls` lists the tasks.

### Removed

- Development: Dependabot.

## [0.18.1] - 2026-10-25

Fences: none changed.

### Added

- Windows (PowerShell) steps for installing the Codex skill, in their own section beside Linux, in
  both READMEs and `docs/install.md`.

### Changed

- Both READMEs were condensed. What they no longer repeat is in `docs/`.
- Development: `fast-uri` and `markdown-it` move to patched versions for `npm audit`.

## [0.18.0] - 2026-10-20

Fences: none changed.

### Fixed

- `/revloop:local-ecc-loop` no longer aborts with `unparsed-review-output` in a checkout whose
  settings allow no `gh` call. The `ecc-review-pr` `command` ends with `--allowedTools` granting its
  subprocess `gh pr view` and `gh pr diff`. Because the string changed, an "always allow" given for
  the old one is asked for once more.
- A reviewer definition's `command` may be up to 600 characters, up from 400.

## [0.17.0] - 2026-10-11

Fences: `wait-verdict` changed (one re-approval).

### Changed

- The procedures, commands, reviewer cards and user documentation were condensed, and this changelog
  was rewritten as short lists. Behaviour is unchanged; the earlier text is in the git history.
  `docs/known-environment-quirks.md` is gone, and its two remaining tips are in `docs/install.md`.
- `/revloop:local-ecc-loop` tells its reviewer that the run is non-interactive: never ask, never
  retry a refused call, stop if the pull request cannot be read, and otherwise finish and say what
  could not be run. The `ecc-review-pr` `command` gained `--append-system-prompt`, so an "always
  allow" given for the old string is asked for once more.
- When a subprocess reviewer ends by asking a question, the `unparsed-review-output` report says
  what it asked for.
- A pull-request loop no longer aborts at once on every reviewer comment it cannot classify. A
  firing of the wait fence skips a bot comment whose fetch shows a 👀 reaction from your account.
  What the loop does with such a comment and what adding that 👀 can cost is ruled by step 9's skip bullet
  and marked-`cid=` bullet, step 7's condition (d), step 11's gate and step 12, which this entry
  does not restate and which count a 👀 from any account, not only yours.
- Development: `package.json` overrides `katex` to `^0.18.2` and `smol-toml` to `^1.9.0` for two
  advisories in dev-only packages.

### Fixed

- The wait fence ignores Codex's status card, an issue comment that opens with
  `<!-- codex-pull-request-review-summary -->`. A run used to read the card as the verdict and
  abort before the review arrived.
- `/revloop:local-ecc-loop` tells its reviewer to read the pull request with `gh pr view --json`
  and `gh pr diff`. On `gh` 2.4.0 a plain `gh pr view` fails, and a round that used it could not
  name the pull request and aborted with `unparsed-review-output`.
- The `ecc-review-pr` card lists the report shapes the reviewer emits: labels as `##` headings or
  bold lines, confidence percentages on some rounds only, and progress lines before the report.

## [0.16.0] - 2026-10-05

Fences: none changed.

### Changed

- Both procedures state that one session runs a loop: the session the command was invoked in. A
  session it starts, such as a subagent or a fork, does not run the procedure.
- Only the edit for a finding may be handed to another agent, which must start without the
  conversation. If `HEAD` moved while it worked, the runner stops it and resumes from step 1.

## [0.15.0] - 2026-10-04

Fences: none changed.

### Changed

- The remote loop reads a review, its findings and the replies under them in four calls per round,
  whatever the number of findings.
- The pull-request body update prints one line (`pr=`, `body_chars=`) in both loops.
- Development: `npm run lint:md` runs `markdownlint-cli` and lints dot-directories. Its ignore list
  is `.markdownlintignore`, which must match the list in `.markdownlint-cli2.jsonc`.

### Fixed

- Step 7's backstop compares the marker's full `oid=` with HEAD, as step 3 does. It falls back to
  `head=` only for a marker without `oid=`.

## [0.14.1] - 2026-09-30

Fences: none changed.

### Changed

- Development: `markdownlint-cli2` moves to 0.23.3 for two advisories in dev-only packages, and
  `tests/severity-ladder.test.sh` excludes `node_modules`.

## [0.14.0] - 2026-09-30

Fences: none changed.

### Changed

- **Breaking:** `/revloop:local-ecc-loop` reviews at `--effort medium` instead of the effort level
  in your Claude Code settings. To review at another level, copy `reviewers/ecc-review-pr.json`,
  change that token, and run the copy with `/revloop:local-custom-loop`.
- The `ecc-review-pr` review command is a new string, so a permission rule saved for the whole old
  string prompts once. A Claude Code version without `--effort` fails the round with
  `review-command-failed`.

## [0.13.0] - 2026-09-29

Fences: none changed.

### Added

- `.revloop/config.json` is read in place of `.revloop.json` when it exists, so a personal
  configuration stays out of git. Step 1 prints which file was read.
- Abort `config-not-ignored`: `.revloop/config.json` exists and git neither tracks nor ignores it.
- The Codex router finds a clone at `~/.revloop` without `REVLOOP_PROCEDURE`. Link a clone kept
  elsewhere with `ln -s <clone> ~/.revloop`.

### Changed

- The Codex install copies the skill to `~/.agents/skills/` instead of into the project.
- **Breaking:** nothing searches the working tree for the procedure any more. A command file run
  without the plugin (for example copied into `.claude/commands/`) aborts with
  `procedure-unresolved`.

## [0.12.0] - 2026-09-28

Fences: none changed.

### Added

- The first write into `.revloop/` is `.revloop/.gitignore` containing `*`, so field notes and the
  grading input stay out of `git status` with no rule in a shared `.gitignore`. An existing
  `.revloop/.gitignore` is left alone.
- Nothing is written into `.revloop/` where git would show it. A field note that cannot be written
  goes into the report, and a grading input that cannot leaves the round ungraded, which blocks.

### Changed

- If you grant git subcommands one by one, add `Bash(git check-ignore:*)`. `Bash(git:*)` already
  covers it.

## [0.11.0] - 2026-09-13

Fences: none changed.

### Added

- `foreign-baseline-adopt`: when a hand-typed trigger holds the baseline and the configured
  reviewer has since reviewed the checked-out HEAD, the remote loop reads that review, answers its
  findings and then posts an ordinary trigger. Such a run used to abort on every invocation.
- An adopted round does not count against `--max-rounds`, cannot converge the loop and never
  merges. Its replies carry the scope `adopted-<review_id>`.
- `foreign-baseline-retake`: when that review is on an ancestor of HEAD, the run posts a new
  trigger without reading it and names the discarded review in the report.
- Step 1 prints a line naming `defaults.maxRounds` when the round cap comes from the rigor level.

### Changed

- At `--max-rounds` a run posts no trigger but still waits one chunk for a verdict standing at
  HEAD and acts on it. `reason=max-rounds` fires only when there is nothing to read, and its report
  names the cap, its `source`, the marker count and the remedy.

## [0.10.0] - 2026-09-12

Fences: none changed.

### Added

- A rate-limited round can be recovered by running the command again. The run that meets the quota
  notice aborts with `reviewer-rate-limited`. A later run opens a new round at the same HEAD
  (`rate-limit-retake`), which counts against `--max-rounds`.
- Abort `pr-head-advanced`: the pull request's head moved while the run waited, so a clean verdict
  is not reported as a convergence.
- Step 1 runs `git fetch` and prints where the run stands: tree state, ahead/behind the upstream,
  the open pull request, and local HEAD against the pull request's head (`pr_head=`).
- The trigger marker carries `oid=`, the full commit id, and head comparisons use full ids.

### Changed

- A re-run on a clean, pushed branch whose HEAD equals the pull request's head skips verify, commit
  and push and goes to the standing review. Step 7 returns to step 3 when no marker names the
  current HEAD.
- Replies carry a `revloop:reply` marker with the round. Step 11 reads existing replies first, so a
  resumed round posts no duplicates.

### Fixed

- `rateLimitPatterns` are matched against the full comment body. A long or multi-line notice used
  to miss and abort as an unknown bot body.
- A clean `comment` or `reaction` verdict passes through the same convergence gate as a review,
  including the rigor sufficiency test.

## [0.9.0] - 2026-09-07

Fences: `worktree-teardown` added (one first approval).

### Added

- A run may create a git worktree to build or test another commit, which asks for permission every
  time, also under `--auto`. Step 3 creates it detached under the session scratchpad with a name
  beginning `revloop-wt-` and records its path in `revloop/worktrees.txt` inside the checkout's git
  directory.
- The `worktree-teardown` fence removes the recorded worktrees before the report, on every exit of
  both loops. A worktree named `revloop-wt-*` that the record does not list is reported as
  `WORKTREE=other` and left in place.
- The sweep prints `WORKTREE=swept`, `WORKTREE=partial` when a worktree could not be removed, or
  `WORKTREE=error` with a `reason=` when it refuses to run.

### Changed

- **Breaking:** if you grant git subcommands one by one in place of `Bash(git:*)`, add
  `Bash(git worktree:*)`. The teardown cannot run without it.

## [0.8.0] - 2026-09-04

Fences: none changed.

### Added

- `--rigor <level>` sets which findings block, the round cap and the sweeps owed after a fix. It
  has no configuration key and is specified in `procedures/rigor-levels.md`.
- Levels: `minimal` blocks `critical` (cap 3 remote, 2 local), `standard` also blocks `high`
  (5, 3), `thorough` and `exhaustive` block every finding (10, 5 and 15, 8).
- The report, and the pull-request body on a publishing run, carry a `Sufficiency:` block that says
  whether the change meets its level.

### Changed

- **Breaking:** the default level is `standard`, so `medium` and `low` findings may be left unfixed
  and the default round cap falls from 10 remote and 5 local to 5 and 3. Pass `--rigor thorough`
  for the earlier behaviour, or set `--max-rounds`, `defaults.maxRounds` or
  `defaults.localMaxRounds` to keep only the cap.
- **Breaking:** `--merge --auto` aborts with `unreviewed-accept-merge` at `minimal` and `standard`,
  the default included. Use `--rigor thorough --merge --auto`.
- At `minimal` and `standard` a grader subprocess runs every round against a reviewer without
  `severityLevels` (`claude`, `code-review`, `ecc-review-pr`), with one more permission prompt per
  round.
- A reviewer definition must declare `severityLevels` and `severityMap` together, which retires the
  abort `no-severity-map`. `bad-severity-map` is checked on every run at `minimal` and `standard`
  when the reviewer has a ladder.
- Running revloop from Codex is labelled a preview. Its router, `.agents/skills/revloop/SKILL.md`,
  now resolves the reviewer definition itself and requires a reviewer to be named.

### Removed

- **Breaking:** `--accept-at`. Use `--rigor minimal` for `high` or `P2`, `--rigor standard` for
  `medium` or `P3`, and `--rigor thorough` for `low`. The abort `unknown-accept-level` is now
  `unknown-rigor-level`.

## [0.7.0] - 2026-09-04

Fences: none changed.

### Added

- Reviewer definitions are files, `reviewers/<name>.json`, validated against
  `schema/reviewer.schema.json`. Start one of your own from `examples/reviewer.custom.json` or
  `examples/reviewer.local.json`.
- A `local-command` reviewer may declare `rateLimitPatterns`, and a match aborts with
  `reviewer-rate-limited` in place of `unparsed-review-output`. Both shipped local presets declare
  one, and step 1 prints a `rate-limit pattern` row.

### Changed

- **Breaking:** one command per reviewer replaces `/revloop:remote-loop`, `/revloop:local-loop` and
  `--reviewer`. Use `/revloop:remote-codex-loop`, `/revloop:remote-gemini-loop`,
  `/revloop:remote-claude-loop`, `/revloop:local-review-loop` (the `code-review` reviewer) or
  `/revloop:local-ecc-loop` (`ecc-review-pr`).
- **Breaking:** `.revloop.json` no longer defines reviewers: the `reviewers` map,
  `defaults.reviewer` and `defaults.localReviewer` are ignored. Move the reviewer object into its
  own file and pass it to `/revloop:remote-custom-loop` or `/revloop:local-custom-loop` with
  `--config <path>`.
- **Breaking:** `commands/remote-loop.md` and `commands/local-loop.md` moved to
  `procedures/remote-loop.md` and `procedures/local-loop.md`. Point `REVLOOP_PROCEDURE` and any
  link at the new paths.
- **Breaking:** `--review-model` is renamed `--model`. `--model` and `--no-publish` exist only on
  the `local-*` commands, `--merge` and `--timeout` only on the `remote-*` ones.

### Removed

- **Breaking:** `--grade-severity`. `--accept-at` alone now starts the grader
  (`procedures/severity-grading.md`) when the definition has no `severityLevels`, with one more
  permission prompt per round. The aborts `no-severity-ladder`, `grade-without-floor` and
  `grade-over-ladder` are gone.
- The `copilot` reviewer preset, `reviewers/copilot.md`.

## [0.6.0] - 2026-09-03

Fences: none changed.

### Added

- `--accept-at` also takes revloop's canonical ladder, `critical > high > medium > low`, carried
  onto the reviewer's own rungs by a new `severityMap` key. Step 1 prints which rungs block.
- Aborts `no-severity-map` and `bad-severity-map`: a canonical level was typed and the reviewer's
  ladder has no map, or a map that is partial, inverted or collapsed onto one rung.
- `--grade-severity` lets `--accept-at` work against a reviewer that emits no severity. A grader
  subprocess assigns the rungs, marked `graded`, with one more permission prompt per round. New
  aborts: `grade-over-ladder`, `grade-without-floor`, `grading-command-failed` and
  `unparsed-grading-output`.
- `--review-model <name>` sets the model a local review runs on, through a `{reviewModel}`
  placeholder in the reviewer's `command`. It aborts with `no-model-boundary` when the reviewer
  has no placeholder or uses `invoke: skill`.

### Changed

- **Breaking:** `/revloop:review-loop` is now `/revloop:remote-loop` and
  `/revloop:review-loop-local` is now `/revloop:local-loop`, with no alias. Point
  `REVLOOP_PROCEDURE` at `commands/remote-loop.md`.
- **Breaking:** `/revloop:local-loop` pushes the branch and opens a pull request by default, so it
  needs `gh` and the rules `Bash(gh pr create:*)` and `Bash(gh pr list:*)`. On a fork, without
  `origin` or off GitHub it aborts with `fork-unsupported` or `publish-unavailable`; pass
  `--no-publish` to end the run at the commit.
- **Breaking:** `--accept-at` against `ecc-review-pr` aborts with `no-severity-ladder`, because the
  preset no longer declares `severityLevels` and `severityMap`. Add `--grade-severity`.
- **Breaking:** both shipped local presets review on `sonnet` unless `--review-model` names another
  model, and `ecc-review-pr` runs as `invoke: subprocess`. Their command lines changed, so a
  permission rule written for the old strings no longer matches.
- `ecc-review-pr` aborts with `unparsed-review-output` in a checkout that lacks the permission
  block from `README.md` in `.claude/settings.local.json`.
- A `subprocess` reviewer's `command` may not begin with `gh` or with `{reviewModel}`.

## [0.5.0] - 2026-09-02

Fences: none changed.

### Added

- `/revloop:review-loop-local` runs a review command on your machine, fixes its findings and ends
  at a commit. It never calls `gh` and grants `Bash(git:*)` only, so the review command prompts
  once per round. `defaults.localReviewer` and `defaults.localMaxRounds` set its reviewer and cap.
- `--accept-at <level>` on both loops sets the highest severity that may be left unfixed. It is a
  flag only. Accepted findings are still read and recorded: in a reply on the pull request, or in
  the local commit's `Accepted:` block.
- Aborts for `--accept-at`: `no-severity-ladder` (the reviewer emits no severity),
  `unknown-accept-level`, and `unreviewed-accept-merge` (used with `--merge --auto`).
- Reviewers take a `kind`: `github-comment` (the default when absent) or `local-command`. A
  `local-command` reviewer requires `invoke` and `command` and may set `requiresPr`. The schema
  rejects the other kind's fields. A `subprocess` command may not begin with `git`.
- `local-command` presets `code-review` and `ecc-review-pr`, both `unverified`. `code-review`
  reports no severity, so `--accept-at` aborts against it.
- Local-loop aborts: `review-command-failed`, `unparsed-review-output`,
  `unconfirmed-empty-review` (a `requiresPr` reviewer returned zero findings), and
  `not-a-github-reviewer` / `not-a-local-reviewer` (the reviewer belongs to the other loop).

### Changed

- The report leads with unfixed findings at the top rung of the reviewer's `severityLevels`. It
  named `P1` literally before. With no ladder it leads with everything left unfixed.

### Fixed

- `--max-rounds` is checked when a round opens and aborts with `max-rounds`. No verdict reached its
  old row in the decision table. A clean result on the last allowed round still converges.
- A baseline lost to a newer hand-typed trigger reaches the `marker_head=none` abort, which a later
  run recovers from. It ended in `foreign-baseline` before.

## [0.4.0] - 2026-08-31

Fences: none changed.

### Added

- A trigger that draws no verdict is posted a second time, once per round. The re-post needs three
  wait chunks (24 minutes) spent on the loop's own trigger and an unchanged HEAD. Its marker
  carries `attempt=2`. The count and the threshold are fixed.
- Abort `timeout-before-retry`: `--timeout` ran out below the three-chunk floor, so nothing was
  re-posted. A re-posted round that still gets no verdict aborts with `no-verdict attempts=2`.
- Abort `foreign-baseline`: the wait returned another trigger's baseline twice in a row. The
  re-fire had no bound before. A later run takes the baseline back.
- Aborts `draft-review` (the reviewer left a `PENDING` review) and `unknown-review-state`. A
  `CHANGES_REQUESTED` review with no readable finding also aborts.

### Changed

- `--timeout` caps one trigger's wait. A re-posted round can wait about twice the flag: 64 minutes
  at the default `30m`.
- The round number skips markers that carry `attempt=`, so a re-post does not spend `--max-rounds`.

### Fixed

- A review whose body carries a severity badge counts as findings even with no inline comments. It
  was read as a clean round.
- A resumed session takes the round number and `SINCE` from the newest marker on the pull request.
  A failed marker read stops the round before any trigger is posted.
- `MERGE=failed` means the merge could not be confirmed. Read the pull request before merging
  again.

## [0.3.0] - 2026-08-25

Fences: `wait-verdict` changed (one re-approval).

### Changed

- The round number counts revloop's own trigger markers, so a pull request adopted after hand-typed
  rounds starts at round 1. The report and the round's first reply name both numbers when they
  differ.

### Fixed

- The wait picks the newest trigger by time (`createdAt`, then `databaseId`). An older hand-typed
  trigger such as `@codex review` used to win the baseline, so the round failed with
  `marker_head=none` and another bot's review could be read as the verdict.
- The `untriggered-verdict` diagnostic reports the newest signal in `bot=`.

## [0.2.0] - 2026-08-25

Fences: none changed.

### Added

- Step 3 reads the pending change, untracked files included, and runs step 10's sweeps before the
  push. Its whitespace check covers untracked files and fails on a file it cannot read.
- Step 10 names three sweeps for a finding's class: corpus, input-space and definition.
- Step 7's focus asks the reviewer for every sibling of a finding in one comment. The focus text
  may not contain the literal `revloop:trigger`.

### Changed

- **Breaking:** the granted rule list gained `Bash(gh api -X PATCH repos/{owner}/{repo}/:*)`. If
  you copied the list from `docs/permissions.md`, copy it again. Its granular git list also gained
  `git switch`, `git fetch` and `git ls-files`.

### Fixed

- Step 6 updates the pull request body through `gh api -X PATCH`. `gh pr edit --body-file` fails
  on `gh` 2.4.0 and leaves the body unchanged.

## [0.1.0] - 2026-08-23

Fences: initial release.

### Added

- `/revloop:review-loop` (`commands/review-loop.md`) carries a change through branch, verify,
  commits, push, pull request, reviewer trigger and fixes until the reviewer returns no findings.
  Flags: `--reviewer`, `--merge`, `--auto`, `--max-rounds` (default 10), `--timeout` (default
  `30m`).
- `.revloop.json` configuration with a JSON Schema and four examples. The base branch, verify
  commands, branch prefixes and commit conventions are auto-detected.
- `--merge` and `--auto` are flags only. The schema rejects `defaults.merge` and `defaults.auto`.
- Reviewer presets `codex`, `gemini` and `claude`. `copilot` is `unsupported` and aborts with
  `no-comment-trigger`.
- Fences `wait-verdict`, `wait-ci` and `merge`. Each exits `no-branch` on a detached HEAD.
- The command grants four `gh api` rules scoped to `repos/{owner}/{repo}/`: plain, `-X POST`,
  `-X PUT` and `--paginate`. `docs/permissions.md` lists them and covers the Codex approval policy
  and sandbox, which must allow network access.
- Codex router skill under `.agents/skills/revloop/`.
- Requirements: `gh` 2.4.0, `git` 2.22, and the reviewer's GitHub integration installed on the
  repository. Forks and squash or rebase merges are unsupported.
- Development: tool versions are pinned in `mise.toml`. Run `mise install` before
  `npm run check:all`, or the `shellcheck` and `jq` checks are skipped.

[0.23.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.23.0
[0.22.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.22.0
[0.21.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.21.0
[0.20.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.20.0
[0.19.1]: https://github.com/iwmaeda/revloop/releases/tag/v0.19.1
[0.19.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.19.0
[0.18.1]: https://github.com/iwmaeda/revloop/releases/tag/v0.18.1
[0.18.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.18.0
[0.17.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.17.0
[0.16.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.16.0
[0.15.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.15.0
[0.14.1]: https://github.com/iwmaeda/revloop/releases/tag/v0.14.1
[0.14.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.14.0
[0.13.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.13.0
[0.12.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.12.0
[0.11.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.11.0
[0.10.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.10.0
[0.9.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.9.0
[0.8.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.8.0
[0.7.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.7.0
[0.6.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.6.0
[0.5.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.5.0
[0.4.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.4.0
[0.3.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.3.0
[0.2.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.2.0
[0.1.0]: https://github.com/iwmaeda/revloop/releases/tag/v0.1.0
