---
name: link
description: Link the current git repo to a QuietDo project with /quietdo:link <project URL or id>. Writes the .quietdo file that the session briefing and monitor read.
disable-model-invocation: true
argument-hint: <project URL or id>
---

# Link this repo to a QuietDo project

The argument is: $ARGUMENTS

- If no project was given, ask for the project's URL or id.
- Check the argument first. It must match `^[A-Za-z0-9:/._?#=&%-]+$`: only letters, digits and `: / . _ ? # = & % -`. If it contains anything else (a space, a quote, `$`, a backtick, `;`, `|`, `\`, a newline...), run nothing and tell the person it does not look like a QuietDo project URL or id.
- If it passes, run `qd link '<argument>'` from the repo, with the argument inside single quotes exactly as given, and show its output to the person. Do not put anything else into the command.
- On success it writes `.quietdo` at the repo root. The file is private and stays out of git: `qd link` adds it to the repo's `.gitignore` when nothing ignores it yet. Tell the person that each teammate runs the link in their own clone. If the output gives them a line to add or a `git rm --cached` command, pass it on; do not run or commit anything yourself.
- If it says none of the stored keys reaches that project, the project is in a workspace whose key is not set up yet: tell the person to run `qd keys add` in a terminal of their own, outside this chat, and paste that workspace's Claude Code key when it asks (the key is read hidden and never shown); then run the link again. Never ask for the key in chat, and never run `qd keys add` yourself.
- Linking takes effect at the next session start, or run `qd briefing` to check it now.
