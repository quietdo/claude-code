---
name: stop
description: Stop the QuietDo board monitor in this session with /quietdo:stop, so Claude takes no more work from the board by itself.
disable-model-invocation: true
allowed-tools: Bash(qd stop *)
---

# Stop the QuietDo monitor

`qd stop` has just run. It turns the monitor off for this session only; other sessions keep theirs. It answered:

!`qd stop 2>&1`

Tell the person in one line what it answered. If the monitor is stopped, take nothing from the board by yourself from now on. A task already in progress in this session is finished as usual, unless the person asks you to leave it. Keep doing what they ask at the terminal.
