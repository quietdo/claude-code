# QuietDo for Claude Code

Work your [QuietDo](https://www.quietdo.com) board from Claude Code: a briefing when a session
starts, a notice when the board changes, and questions asked through comments on the task.

The full guide is at <https://www.quietdo.com/claude-code>.

## Install

```bash
claude plugin marketplace add quietdo/claude-code
claude plugin install quietdo@quietdo
```

## Set up

1. In QuietDo, open **Settings › API keys** and create a key that acts as **Claude Code**.
2. In a terminal of your own, outside the Claude chat, run `qd keys add` and paste the key. The guide
   says where to find `qd`.
3. In each repo, run `/quietdo:link <project link>` in Claude Code.

## Commands

| Command | What it does |
|---|---|
| `/quietdo:link <project link>` | Links the repo to a project |
| `/quietdo:start` | Starts the board monitor in this session |
| `/quietdo:stop` | Stops it |

The scripts need `bash`, `curl`, `git` and `python3`.

Keys are stored in `~/.config/quietdo/`, readable only by you. Never paste one into a chat.

## License

[MIT](LICENSE)
