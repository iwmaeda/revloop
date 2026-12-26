# codex

| Field         | Value                                                    |
| ------------- | -------------------------------------------------------- |
| `triggerKind` | `comment`                                                |
| `trigger`     | `@codex review`                                          |
| `botLogin`    | `chatgpt-codex-connector[bot]`                           |
| verdict on    | Findings as a review; terminal signals as issue comments |
| `status`      | `verified`                                               |
| `lastChecked` | 2026-10                                                  |

Definition: [`codex.json`](codex.json). Driven by `/revloop:remote-codex-loop`,
and on Codex by `$revloop-remote-codex-loop`.

## Measured

- A verdict takes 2 to 10 minutes. A clean round takes about as long.
- A round returns 1 to 4 findings, so a pull request needs roughly as many rounds as it has defects
  when the trigger fires. Pull requests have taken from 1 to 30 rounds.
- Consecutive findings often land in the same file, and the missing input forms of one predicate
  arrive one per round.
- Each finding body starts with a `P1`, `P2` or `P3` badge. The mix varies by pull request and `P3`
  is rare, so do not triage by the badge.
- Findings arrive as a review. A review can carry its whole finding in the body, with no inline
  comment.
- Terminal signals arrive as issue comments: the clean phrase and the rate-limit reply.
- The clean phrase is `Codex Review: Didn't find any major issues.` followed by text that varies
  between rounds. Match it as a prefix.
- The clean comment can open with `<!-- codex-review-receipt:v1 -->` and a blank line, before the
  clean phrase.
- The rate-limit reply starts `You have reached your Codex usage limits` and arrives in about 10
  seconds.
- A failure notice starts `Codex Review: Something went wrong.` and tells the reader to comment
  `@codex review` again. One arrived 29 seconds after a trigger, and the same trigger drew a clean
  comment 62 seconds after it, with the status card edited to `Completed`. It carries no verdict,
  and the wait fence drops it.
- A status card arrives 13 to 19 seconds after the first trigger on a pull request: an issue comment
  whose first line is `<!-- codex-pull-request-review-summary -->`. It is created once per pull
  request and edited in place, from `Running` to `Completed`, a few seconds after each verdict. It
  shows the latest review only, and a rate-limited trigger does not edit it. It carries no verdict,
  and the wait fence drops it.
- The reviewer's 👍 lands on the pull request's description, not on the trigger comment, so the
  `reaction` verdict does not fire.
- `@codex review <focus>` is accepted and usually answered. A focus that recounts the last round and
  gives an instruction is sometimes taken for a coding task. `@codex review` alone has not been.
- The reply to a trigger taken for a coding task starts
  `Starting coding tasks from PR comments is currently unavailable.` and arrives in about 6 seconds.
  No review follows. `@codex review` alone at the same HEAD then draws one.
- In a repository with no Codex environment, a mention of `@codex` taken for a coding task draws
  `To use Codex here, [create an environment for this repo]`. A mention in the pull request's
  description is enough.
- The trigger is answered with the revloop marker appended.
- REST spells the login `chatgpt-codex-connector[bot]`, and GraphQL `chatgpt-codex-connector`.

## Not measured

- Whether the `severityMap` is right. It is a judgement: `P1` to `critical`, `P2` to `high` and `P3`
  to `low`, with nothing mapped to `medium`.
- Whether a 👍 ever lands on the trigger comment.
- What the status card shows in a state other than `Running` or `Completed`.
- Whether a trigger posted after a rate limit, at an unchanged HEAD, draws a review once the quota
  is back.
- Whether an answer always follows a failure notice, and what other wording a failure takes.
- How often `@codex review for <scope>`, the form Codex's documentation gives, is taken for a coding
  task.
- Whether a trigger with a focus draws the environment reply.
- What a misread trigger starts when coding tasks from comments are available.
