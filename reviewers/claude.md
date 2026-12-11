# claude

| Field         | Value            |
| ------------- | ---------------- |
| `triggerKind` | `comment`        |
| `trigger`     | `@claude review` |
| `botLogin`    | `claude[bot]`    |
| verdict on    | unknown          |
| `status`      | `unverified`     |
| `lastChecked` | 2026-08          |

Definition: [`claude.json`](claude.json). Driven by `/revloop:remote-claude-loop`,
and on Codex by `$revloop-remote-claude-loop`.

## Measured

- One trigger drew no response. The Claude GitHub App may not have been installed on that
  repository.

## Not measured

- Everything else. No round has been driven with this preset.
