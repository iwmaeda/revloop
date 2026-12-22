# Permissions

Claude Code matches each command string against an allowlist of prefixes. Codex uses an approval
policy and a sandbox. Why the rules have this shape is in
[design notes](design-notes.md#permission-rules-and-fence-bytes).

| Run                               | What it needs                                                                                                                        |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| Any `remote-*`                    | The whole list below                                                                                                                 |
| Any `local-*`                     | `Bash(git:*)`, `Bash(gh pr list:*)`, `Bash(gh pr create:*)`, `Bash(gh repo view:*)`, `Bash(gh api -X PATCH repos/{owner}/{repo}/:*)` |
| Any `local-*` with `--no-publish` | `Bash(git:*)` only                                                                                                                   |

A reviewer you configure may call GitHub itself. A reviewer invoked as a skill runs inside your
session with the session's grants. A `claude -p` subprocess inherits neither those grants nor the
session's permission mode, and denies every call that no rule allows. The shipped `ecc-review-pr`
preset reads a pull request, so its command grants the subprocess `Bash(gh pr view:*)` and
`Bash(gh pr diff:*)` with `--allowedTools`, and `local-ecc-loop` needs no rule beyond the `local-*`
row. A deny rule in your settings still wins over that grant.

## Claude Code: the rules to grant

Put these in `.claude/settings.local.json` (yours, git-ignored) or `.claude/settings.json` (shared).
A plugin cannot grant itself permissions, so this is a copy-and-paste list.

```json
{
  "permissions": {
    "allow": [
      "Bash(gh api repos/{owner}/{repo}/:*)",
      "Bash(gh api -X POST repos/{owner}/{repo}/:*)",
      "Bash(gh api -X PUT repos/{owner}/{repo}/:*)",
      "Bash(gh api -X PATCH repos/{owner}/{repo}/:*)",
      "Bash(gh api --paginate repos/{owner}/{repo}/:*)",
      "Bash(gh api graphql:*)",
      "Bash(gh pr:*)",
      "Bash(gh pr create:*)",
      "Bash(gh pr list:*)",
      "Bash(gh repo view:*)",
      "Bash(git:*)"
    ]
  }
}
```

- `gh api` expands `{owner}` and `{repo}` from the current remote, so the scoped rules reach only
  the repository you are in. Prefer them to `Bash(gh api *)`, which reaches every repository your
  token can.
- Each flag variant is its own rule, because a rule matches a prefix and the flag comes before the
  path.
- `gh pr create` and `gh pr list` are listed separately because the local commands hold those two
  and leave out `Bash(gh pr:*)`, which would also cover `gh pr merge`.

### What `Bash(git:*)` still allows

`Bash(git:*)` matches every git subcommand, including `git push --force` and `git reset --hard`. The
procedures never force-push and they abort on a fork unless `--no-publish`, but the permission system does not enforce
either.

The `delete-branch` fence pushes a deletion with `--force-with-lease`, pinned to the merged commit:
it is refused when the branch has moved. The one plain `--force` a procedure runs is `git worktree
remove --force`, in the `worktree-teardown` fence. It removes only worktrees that the run recorded
in `revloop/worktrees.txt` under the checkout's git directory and whose directory name begins with
`revloop-wt-`. Any other worktree of that name is reported as `WORKTREE=other` and left alone. A
work worktree is in no ledger: step 12 removes it without `--force`, after stashing what is left
over.

To grant subcommands individually instead, use `Bash(git status:*)`, `Bash(git diff:*)`,
`Bash(git log:*)`, `Bash(git add:*)`, `Bash(git commit:*)`, `Bash(git checkout:*)`,
`Bash(git branch:*)`, `Bash(git push:*)`, `Bash(git rev-parse:*)`, `Bash(git merge:*)`,
`Bash(git merge-base:*)`, `Bash(git fetch:*)`, `Bash(git switch:*)`, `Bash(git ls-files:*)`,
`Bash(git pull:*)`, `Bash(git worktree:*)`, `Bash(git stash:*)`, `Bash(git restore:*)`,
`Bash(git rm:*)`, `Bash(git cat-file:*)`, `Bash(git write-tree:*)`, `Bash(git diff-tree:*)`,
`Bash(git rev-list:*)`, `Bash(git ls-remote:*)` and `Bash(git check-ignore:*)`.

## What is not pre-approved

The rules above cover the fences and the procedures' own `git` and `gh` calls. These strings are kept
out of `allowed-tools`, so Claude Code prompts for them unless you have granted the string yourself.
Step 1 prints the verify commands, a subprocess reviewer's `command` and, on a graded run, the
grader's command line before anything runs.

| String                            | Prompts                              | Comes from                           |
| --------------------------------- | ------------------------------------ | ------------------------------------ |
| A fence                           | Once, at its first approval          | The procedure. Its text never varies |
| A verify command                  | Every round                          | The configuration file, or detected  |
| A subprocess reviewer's `command` | Every round                          | The reviewer definition              |
| The grader, on a graded run       | Every round                          | The procedure. Only the model varies |
| The open-pull-request read        | Once for each base branch            | The procedure. It carries the base   |
| A worktree creation, in step 3    | Every time, including under `--auto` | The procedure. It carries a path     |
| A work worktree, in step 2        | Every run, including under `--auto`  | The procedure. It carries a branch   |
| A setup command                   | Every work worktree                  | The configuration file               |
| A child run, under `--parallel`   | Each pull request                    | The procedure. It carries a path     |
| A move of an old name, in step 1  | Once in a checkout                   | The procedure. `mv`, `cat` and `rm`  |

- A reviewer with `invoke: "skill"` has no command string to match, so there is no prompt. Step 1
  stops and shows the resolved command instead, and `--auto` does not skip that stop. Configure the
  reviewer as a subprocess if you want the prompt.
- A run is graded when the level is `minimal` or `standard` and the reviewer declares no
  `severityLevels`. Among the built-ins that is `claude`, `code-review` and `ecc-review-pr`.
  `--rigor thorough` avoids the grader.
- Findings reach the grader through `.revloop/grading-input.txt` on standard input, never on its
  command line.
- A subprocess reviewer's `command` may not begin with `git`, `gh` or `{reviewModel}`. The match is on
  the string, so `gitlint` and `gh-review` are refused too: configure such a reviewer as a skill, or
  rename it. A skill's name is not matched against a permission rule and is not restricted this way.
  See [`SECURITY.md`](../SECURITY.md#repository-supplied-configuration-is-untrusted).
- The model name, the value of `--model` or the built-in `sonnet`, is the only value interpolated
  into a command line. It must match `^[A-Za-z0-9][A-Za-z0-9._:-]*$`.

Under `--parallel`, each child is a `claude -p` session started with `--permission-mode auto`. It
inherits none of your session's grants and cannot answer a prompt, so a call auto mode refuses ends
that child's run. Where auto mode is not available, grant the rules above and every fence in your
settings before using `--parallel`.

`--autopilot` merges and deletes branches with no stop of its own. Your host's permission system still
applies: where it refuses a merge or a deletion, the run stops and leaves it to you. To run it
unattended, allow the fences and the block of each work worktree first.

There are five fences: `wait-verdict`, `worktree-teardown`, `wait-ci`, `merge` and, under
`--autopilot` only, `delete-branch`. Editing one costs every user a re-approval; the protocol is in
[`CONTRIBUTING.md`](../CONTRIBUTING.md#editing-or-adding-a-shell-fence). A prompt for a fence you
already allowed is a bug: report it with the prompt text and the rule you granted.

## Codex: approval policy and sandbox

Codex runs commands in a sandbox and asks for approval when one needs more than the sandbox allows.
In the default workspace sandbox, `gh` calls need network access, and `git fetch`, `git commit`,
`git merge` and `git push` need to write to `.git`, which stays read-only even when network access
is granted. So most steps of a run ask. `--auto` skips revloop's own confirmation stops; it does not
grant access or answer the host's approvals.

### Auto-review

Auto-review sends each approval request to a reviewer model instead of to you. The sandbox stays as
it is; only who answers changes. It is Codex's counterpart to Claude Code's auto mode. To use it for
revloop runs only, put this in `~/.codex/revloop.config.toml` and start Codex with
`codex -p revloop`:

```toml
approval_policy = "on-request"
approvals_reviewer = "auto_review"
```

| Scope         | How                                                                |
| ------------- | ------------------------------------------------------------------ |
| One session   | `/permissions`, then **Approve for me**                            |
| One launch    | `codex --approve-for-me`, which covers the first conversation only |
| Every session | The two lines above in `~/.codex/config.toml`                      |

- The reviewer's decision is a judgment, not a guarantee.
- A denial goes back to the run. Codex ends the turn after three denials in a row, or ten in the
  last fifty reviews of the turn. `/approve` lets one denied action run once more, and the reviewer
  sees it again.
- Auto-review needs an interactive approval policy. Under `approval_policy = "never"` nothing is
  reviewed, and every command that needs more than the sandbox fails.

### Network access for the sandbox

Optional. With network access, `gh` calls run inside the sandbox, so they are neither approved nor
reviewed. `git fetch`, `git commit`, `git merge` and `git push` still ask, for `.git`. Where local Codex
configuration controls the sandbox, add this to the same file:

```toml
sandbox_mode = "workspace-write"

[sandbox_workspace_write]
network_access = true
```

This grants network access to every command in the workspace sandbox, not just to GitHub. Managed
environment or administrator restrictions can override local settings; check the active host's
policy.

### Flags and trust

The same settings can be supplied as flags for a single CLI run where supported:

| Setting                                  | Flag                     | Values                                               |
| ---------------------------------------- | ------------------------ | ---------------------------------------------------- |
| `approval_policy`                        | `-a, --ask-for-approval` | `on-request`, `never`                                |
| `approvals_reviewer`                     | `--approve-for-me`       | `user`, `auto_review`                                |
| `sandbox_mode`                           | `-s, --sandbox`          | `read-only`, `workspace-write`, `danger-full-access` |
| `sandbox_workspace_write.network_access` | `-c <key>=<value>`       | `true`, `false`                                      |

Trusting a repository allows its project configuration to be used where supported; it does not
guarantee a single approval or override managed policy:

```toml
[projects."/absolute/path/to/your/repo"]
trust_level = "trusted"
```

### Command-prefix rules

When you approve a command and choose not to be asked again, Codex saves a prefix rule in
`~/.codex/rules/default.rules`, and a matching command then runs outside the sandbox without asking.
A rule matches whole arguments from the start of the command. A rule for
`gh api repos/{owner}/{repo}/pulls/70` covers that pull request only, and a rule for `gh api`
covers every repository and method your token can reach. A script with redirection, `$(...)`, a
variable or several lines, such as a fence, is matched as a whole. Prefer auto-review to a broad
rule.

### What not to do

- Do not use `--dangerously-bypass-approvals-and-sandbox` or `danger-full-access`: both remove far
  more than network access.
- Do not make `.git` writable in the sandbox, through `writable_roots` or a permission profile. A
  command in the sandbox could then write a hook or `.git/config` that git later runs outside it.
  To widen the writable set for other paths, use `--add-dir <DIR>`.

These settings were checked against Codex CLI 0.177.1. Check `codex --help` and the host's current
policy for the build you run.
