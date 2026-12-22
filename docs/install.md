# Install

Permission rules are in [`permissions.md`](permissions.md).

## Requirements

| Tool  | Minimum          | Note                                                          |
| ----- | ---------------- | ------------------------------------------------------------- |
| `gh`  | 2.4.0 (verified) | Authenticated. Not needed for a local run with `--no-publish` |
| `git` | 2.22 (derived)   | The release that added `git branch --show-current`            |
| `jq`  | none             | `gh` embeds its own                                           |

The remote commands need a reviewer that already answers. Its GitHub App must be installed on the
repository and must reply to its trigger comment; revloop installs nothing on GitHub. To check, post
the trigger (for example `@codex review`) by hand on an open pull request and confirm that the bot
replies.

The local commands need their review command on your machine: Claude Code's built-in `/code-review`,
or the plugin that provides the one you use.

## Claude Code

```console
/plugin marketplace add iwmaeda/revloop
/plugin install revloop@revloop
```

The commands are namespaced as `/revloop:<command>`. They run only when you type them; the model
cannot start one.

## Codex (preview)

On Codex, revloop is a set of skills, one per remote command. Codex has no custom commands for it.

| Claude Code                   | Codex                         |
| ----------------------------- | ----------------------------- |
| `/revloop:remote-codex-loop`  | `$revloop-remote-codex-loop`  |
| `/revloop:remote-gemini-loop` | `$revloop-remote-gemini-loop` |
| `/revloop:remote-claude-loop` | `$revloop-remote-claude-loop` |
| `/revloop:remote-custom-loop` | `$revloop-remote-custom-loop` |

Invoke a skill by name, with its flags after the name, for example
`$revloop-remote-codex-loop --rigor thorough --merge`. Codex never starts one on its own.

Each skill reads `procedures/remote-loop.md`, and `procedures/codex-host.md` for what differs on
Codex, from the clone at `~/.revloop`. `REVLOOP_PROCEDURE` overrides that path, but only in a
session whose launcher passes the variable on. A team can commit the same copies under the project's
own `.agents/skills/`; each user still needs `~/.revloop` or `REVLOOP_PROCEDURE`.

Only the pull-request loop is available on Codex, and it has not been run end to end there. Codex has
no allowlist; see [Codex: approval policy and sandbox](permissions.md#codex-approval-policy-and-sandbox).

### Linux

```console
git clone https://github.com/iwmaeda/revloop.git ~/.revloop
mkdir -p ~/.agents/skills
rm -rf ~/.agents/skills/revloop
cp -r ~/.revloop/.agents/skills/revloop-* ~/.agents/skills/
```

`~/.agents/skills/revloop` is the single skill earlier releases installed; the `rm` line removes it.

To use an existing clone, replace the `git clone` line with:

```console
ln -s /path/to/your/clone ~/.revloop
```

### Windows (PowerShell)

```powershell
git clone https://github.com/iwmaeda/revloop.git "$HOME\.revloop"
New-Item -ItemType Directory -Force "$HOME\.agents\skills"
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue "$HOME\.agents\skills\revloop"
Copy-Item -Recurse -Force "$HOME\.revloop\.agents\skills\revloop-*" "$HOME\.agents\skills"
```

To use an existing clone, replace the `git clone` line with a junction, which needs no administrator
rights:

```powershell
New-Item -ItemType Junction -Path "$HOME\.revloop" -Target C:\path\to\your\clone
```

After pulling a new release into the clone, run the copy again: the copies in `~/.agents/skills` do
not follow the clone.

## Verify the install

On Claude Code:

```console
/revloop:remote-codex-loop
/revloop:local-review-loop
```

On Codex, start a new session, check that `/skills` lists the four `revloop-remote-*` skills, then:

```console
$revloop-remote-codex-loop
```

On a clean base branch with no open pull request of yours, each should print its resolved
configuration table and stop. With one open, a remote loop takes it and asks its reviewer for a
review, so check for that first: `gh pr list --author @me`. In the local table, read the
**review command** row before a real run: that string is what will be executed, and it is never
pre-approved (a skill reviewer stops for confirmation instead). If the remote loop prompts at every step, work through [`permissions.md`](permissions.md).

## What a run leaves in your repository

A run may create `.revloop/` at the top of the checkout, for field notes, the grader's input and the
run's work worktree. It
writes `.revloop/.gitignore` containing `*` first, so nothing there appears in `git status` and you
add nothing to your own `.gitignore`. If git already tracks anything under `.revloop/`, or an
existing `.revloop/.gitignore` does not hide the file, nothing is written there and the run reports
instead.

Every file revloop writes there other than `.gitignore` ends in `.txt`, so a project's Markdown
and JSON linters do not reach it and you add no rule to their configuration. The work worktree under
`.revloop/worktrees/` is a full checkout while a run is under way; see
[Work worktrees](configuration.md#work-worktrees).

A configuration only you use goes in the same directory, as `.revloop/config.txt`. See
[Where the file lives](configuration.md#where-the-file-lives).

## Troubleshooting

- Verify commands behave differently from CI: write `verify` exactly as CI invokes the commands,
  including any version-manager prefix such as `mise exec --`. revloop runs the strings as written.
- CI is reported as failed after a push: a workflow with `concurrency: cancel-in-progress` cancels
  the run, and revloop reads a cancelled run as a failure. Do not push while a run is waiting on CI.
