#!/usr/bin/env bash
# Polls the briefing's ETag and prints one line when it differs from the stored baseline.
# It lives as long as the session and polls only while the session's mode is on, because Claude
# Code starts a plugin monitor once per session: one that exits wakes Claude and cannot be
# started again. `qd start` and `qd stop` change the mode.
# A stored ETag (or the first poll) is the baseline; qd refreshes it after Claude's own writes.
command -v curl >/dev/null 2>&1 || exit 0
unset CLAUDE_PLUGIN_OPTION_API_KEY CLAUDE_PLUGIN_OPTION_MORE_API_KEYS
. "$(dirname "$0")/lib.sh"

headers=$(mktemp) || exit 0
baselined=""
tick="${QD_MONITOR_TICK:-5}"

session=$(qd_session_file) || session=""
cleanup() {
  rm -f "$headers"
  [ -n "$session" ] && [ "$(head -n 1 "$session.monitor" 2>/dev/null)" = "$$" ] || return 0
  rm -f "$session.monitor"
  # Killed from /tasks while the session goes on: the session has no monitor any more.
  if kill -0 "$CLAUDE_PID" 2>/dev/null; then qd_write_state "$session" off; else rm -f "$session"; fi
}
trap cleanup EXIT
if [ -n "$session" ]; then
  qd_write_state "$session.monitor" "$$"
  # The SessionStart hook runs alongside and writes the mode; do not act on an old setting.
  for _ in 1 2 3 4 5; do [ -e "$session" ] && break; sleep 1; done
fi

poll() {
  local file path stored new
  file=$(qd_state_file) || return 0
  path=$(qd_briefing_path) || return 0
  qd_busy && return 0
  stored=$(head -n 1 "$file" 2>/dev/null)
  [ -n "$stored" ] && baselined=1
  : > "$headers"
  QD_HEADER_FILE="$headers" QD_IF_NONE_MATCH="$stored" qd_curl GET "$path" 2>/dev/null || return 0
  [ "$QD_CODE" = 200 ] || return 0
  new=$(qd_etag_from "$headers")
  [ -n "$new" ] || return 0
  qd_busy && return 0
  [ "$(qd_monitor_mode)" = on ] || return 0
  [ "$(head -n 1 "$file" 2>/dev/null)" = "$stored" ] || return 0
  if [ -n "$baselined" ] && [ "$new" != "$stored" ] && [ -n "$QD_BODY" ]; then
    echo "QuietDo: something changed on this project's board (an answer, a new assignment). Run: qd briefing"
  fi
  qd_write_state "$file" "$new"
  baselined=1
}

next=0
while [ -z "$session" ] || kill -0 "$CLAUDE_PID" 2>/dev/null; do
  if [ "$(qd_monitor_mode)" = off ]; then
    next=0
  elif [ "$SECONDS" -ge "$next" ]; then
    poll
    next=$((SECONDS + ${QD_MONITOR_INTERVAL:-120}))
  fi
  sleep "$tick"
done
