#!/usr/bin/env bash
# QuietDo PreCompact hook. Its stdout is read as instructions for the compaction summary, so
# it asks the summary to keep what resuming a QuietDo task needs. Silent outside a linked repo.
. "$(dirname "$0")/lib.sh"
[ -n "$(qd_link_value project)" ] || exit 0
cat <<'TEXT'
QuietDo: in the summary, keep for every QuietDo task in progress its task id and project id, the branch, uncommitted files, what is done and the next step, and any question asked on the board that is still waiting for an answer. After compaction, the first action is to post that state as a checkpoint comment on the task (qd POST /projects/<project_id>/tasks/<id>/comments) unless one was posted since the last milestone, then read its latest comments with qd comments <project_id> <id> before continuing.
TEXT
exit 0
