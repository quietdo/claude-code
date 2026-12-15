#!/usr/bin/env bash

QD_CONFIG_DIR="${HOME}/.config/quietdo"
QD_CODE=""
QD_BODY=""

qd_root() {
  git rev-parse --show-toplevel 2>/dev/null
}

qd_link_value() {
  local root
  root=$(qd_root) || return 1
  [ -r "$root/.quietdo" ] || return 1
  sed -n "s/^$1=//p" "$root/.quietdo" | head -n 1 | tr -d '\r'
}

qd_valid_id() {
  case "$1" in
    "" | *[!A-Za-z0-9_-]*) return 1 ;;
  esac
}

# One key store: stored/, one file per workspace id, the key on its first line and the
# workspace's name on the second. Written only by qd_store_key.
QD_STORED_DIR="$QD_CONFIG_DIR/stored"

qd_key_for() {
  qd_valid_id "$1" || return 1
  local file="$QD_STORED_DIR/$1"
  [ -r "$file" ] || return 1
  head -n 1 "$file" | tr -d '\r\n'
}

qd_key_files() {
  local file
  for file in "$QD_STORED_DIR"/*; do
    [ -f "$file" ] && [ -r "$file" ] && printf '%s\n' "$file"
  done
  return 0
}

# qd_store_key WORKSPACE KEY NAME: writes atomically, directory 0700 and file 0600.
qd_store_key() {
  local ws="$1" dir="$QD_STORED_DIR" tmp
  qd_valid_id "$ws" || return 1
  ( umask 077 && mkdir -p "$dir" ) || return 1
  chmod 700 "$QD_CONFIG_DIR" "$dir" 2>/dev/null
  tmp=$(umask 077 && mktemp "$dir/.$ws.XXXXXX") || return 1
  if ! { printf '%s\n%s\n' "$2" "$3" > "$tmp" && chmod 600 "$tmp" && mv -f "$tmp" "$dir/$ws"; }; then
    rm -f "$tmp"
    return 1
  fi
}

# https anywhere; plain http only to this machine, so a key never crosses a network in clear.
qd_safe_url() {
  [[ "$1" =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?(/[^[:space:]@]*)?$ ]] && return 0
  [[ "$1" =~ ^http://(localhost|127\.0\.0\.1)(:[0-9]+)?(/[^[:space:]@]*)?$ ]]
}

QD_DEFAULT_API_URL="https://api.quietdo.com/api"

# The URL the plugin settings last synced, or production when none was ever set, so
# qd works from a plain terminal before any Claude Code session.
qd_api_url() {
  local url="$QD_DEFAULT_API_URL"
  [ -r "$QD_CONFIG_DIR/api_url" ] && url=$(head -n 1 "$QD_CONFIG_DIR/api_url" | tr -d '\r\n')
  qd_safe_url "$url" || { echo "qd: refused an API URL that is not https:// (plain http is allowed only for localhost)." >&2; return 1; }
  printf '%s' "$url"
}

# Whether the monitor runs when Claude Code starts, as session-start.sh last synced it: monitors
# and the Bash tool do not receive plugin settings. Never set means on; a value that is not
# understood means off.
qd_autostart() {
  local file="$QD_CONFIG_DIR/autostart"
  [ -e "$file" ] || { printf 'on'; return 0; }
  case "$(head -n 1 "$file" 2>/dev/null)" in on) printf 'on' ;; *) printf 'off' ;; esac
}

# Per-session files, named after the Claude Code process (CLAUDE_PID, which survives /clear):
# <pid> holds on or off, <pid>.monitor the pid of that session's monitor.sh.
qd_session_file() {
  case "${CLAUDE_PID:-}" in "" | *[!0-9]*) return 1 ;; esac
  printf '%s/sessions/%s' "$QD_CONFIG_DIR" "$CLAUDE_PID"
}

# on or off for this session: what start, stop or the session's start last set, else autostart.
qd_monitor_mode() {
  local file
  if file=$(qd_session_file) && [ -r "$file" ]; then
    case "$(head -n 1 "$file" 2>/dev/null)" in on) printf 'on' ;; *) printf 'off' ;; esac
  else
    qd_autostart
  fi
}

qd_monitor_alive() {
  local file pid
  file=$(qd_session_file) || return 1
  pid=$(head -n 1 "$file.monitor" 2>/dev/null)
  case "$pid" in "" | *[!0-9]*) return 1 ;; esac
  kill -0 "$pid" 2>/dev/null
}

qd_prune_sessions() {
  local file pid
  for file in "$QD_CONFIG_DIR"/sessions/*; do
    [ -f "$file" ] || continue
    pid="${file##*/}"
    pid="${pid%%.*}"
    kill -0 "$pid" 2>/dev/null || rm -f "$file"
  done
  return 0
}

# Prints the briefing in QD_BODY, if any. The monitor line is the plugin's own instruction,
# so it goes before the board data block, never inside it.
qd_print_briefing() {
  [ -n "$QD_BODY" ] || return 0
  if [ "$(qd_monitor_mode)" = on ]; then
    echo "QuietDo monitor is on in this session: work the board, starting the tasks in Do without waiting to be asked, following the quietdo skill."
  else
    echo "QuietDo monitor is off in this session: do not take work from the board by yourself. Tell the person what is waiting and that /quietdo:start turns the monitor on. Do what they ask at the terminal, and finish the task this session is already working on."
  fi
  printf '%s\n' "$QD_BODY"
}

qd_escape() {
  printf '%s' "$1" | sed -e 's/[\\"]/\\&/g'
}

# qd_curl METHOD PATH [JSON] [KEY]
# KEY defaults to the linked workspace's. It stays a shell variable, never exported, so no
# child process inherits it. Sets QD_CODE and QD_BODY.
# QD_IF_NONE_MATCH adds a conditional header; QD_HEADER_FILE receives the response headers.
qd_curl() {
  local method="$1" path="$2" json="${3:-}" key="${4:-}" base out proto
  case "$path" in
    /*[!A-Za-z0-9/_?\&=.%~:+,-]*) echo "qd: refused a path with unsafe characters." >&2; return 1 ;;
    /*) ;;
    *) echo "qd: refused a path that does not start with /." >&2; return 1 ;;
  esac
  if [ -z "$key" ]; then
    key=$(qd_key_for "$(qd_link_value workspace)") || return 1
  fi
  base=$(qd_api_url) || return 1
  case "$base" in https://*) proto="=https" ;; *) proto="=http" ;; esac
  local args=(-sS --proto "$proto" --max-time 10 --connect-timeout 3 -X "$method" -K - -w '\n%{http_code}')
  [ -n "$json" ] && args+=(-H 'Content-Type: application/json' --data-raw "$json")
  [ -n "${QD_HEADER_FILE:-}" ] && args+=(-D "$QD_HEADER_FILE")
  out=$(
    {
      printf 'header = "Authorization: Bearer %s"\n' "$(qd_escape "$key")"
      [ -n "${QD_IF_NONE_MATCH:-}" ] && printf 'header = "If-None-Match: %s"\n' "$(qd_escape "$QD_IF_NONE_MATCH")"
      printf 'url = "%s"\n' "$(qd_escape "$base$path")"
    } | curl "${args[@]}" 2>/dev/null
  ) || return 1
  QD_CODE="${out##*$'\n'}"
  QD_BODY="${out%$'\n'*}"
}

qd_briefing_path() {
  local ws project
  ws=$(qd_link_value workspace)
  project=$(qd_link_value project)
  qd_valid_id "$ws" && qd_valid_id "$project" || return 1
  printf '/me/briefing?workspace_id=%s&project_id=%s' "$ws" "$project"
}

# The briefing ETag the monitor compares against, one file per linked project.
qd_state_file() {
  local project
  project=$(qd_link_value project)
  qd_valid_id "$project" || return 1
  printf '%s/state/%s' "$QD_CONFIG_DIR" "$project"
}

qd_etag_from() {
  sed -n 's/^[Ee][Tt][Aa][Gg]:[[:space:]]*//p' "$1" | tr -d '\r' | head -n 1
}

qd_write_state() {
  local file="$1" tmp
  ( umask 077 && mkdir -p "${file%/*}" ) || return 1
  chmod 700 "${file%/*}" 2>/dev/null
  tmp=$(umask 077 && mktemp "$file.XXXXXX") || return 1
  printf '%s\n' "$2" > "$tmp" && mv -f "$tmp" "$file" || { rm -f "$tmp"; return 1; }
}

# Marks a write by Claude in flight; the monitor neither announces nor stores while it
# is fresh, so it cannot see the write before qd_refresh_baseline does.
qd_busy_file() {
  local file
  file=$(qd_state_file) || return 1
  printf '%s.busy' "$file"
}

qd_busy() {
  local busy
  busy=$(qd_busy_file) || return 1
  [ -n "$(find "$busy" -mmin -1 2>/dev/null)" ]
}

qd_begin_write() {
  local busy
  busy=$(qd_busy_file) || return 0
  ( umask 077 && mkdir -p "${busy%/*}" && : > "$busy" ) 2>/dev/null
  return 0
}

qd_end_write() {
  local busy
  busy=$(qd_busy_file) || return 0
  rm -f "$busy"
}

# Prints the briefing's current ETag, empty when it cannot be read.
qd_briefing_etag() {
  local path headers
  path=$(qd_briefing_path) || return 0
  headers=$(mktemp) || return 0
  if QD_HEADER_FILE="$headers" qd_curl GET "$path" 2>/dev/null && [ "$QD_CODE" = 200 ]; then
    qd_etag_from "$headers"
  fi
  rm -f "$headers"
  return 0
}

# After Claude's own write, stores the briefing's new ETag as the monitor's baseline so the
# write is not announced back to it. $1 is the ETag read before the write: if it is not the
# stored baseline, something unseen (a collaborator's answer) was already pending, and the
# stored ETag is left alone so the monitor still announces it.
qd_refresh_baseline() {
  local file stored etag
  file=$(qd_state_file) || return 0
  stored=$(head -n 1 "$file" 2>/dev/null)
  [ -n "${1:-}" ] && [ "$1" = "$stored" ] || return 0
  etag=$(qd_briefing_etag)
  [ -n "$etag" ] && qd_write_state "$file" "$etag"
  return 0
}

# qd_json_field FIELD: prints a top-level string field of the JSON on stdin, empty if absent.
qd_json_field() {
  if command -v python3 >/dev/null 2>&1; then
    python3 -I -c 'import json,sys
try:
    v = json.load(sys.stdin).get(sys.argv[1])
except Exception:
    v = None
print(v if isinstance(v, str) else "")' "$1"
  else
    sed -n "s/^{\"[^{]*\"$1\":\"\([^\"]*\)\".*/\1/p" | head -n 1
  fi
}

qd_clean_name() {
  tr -d '\000-\037\177' | cut -c 1-80
}

qd_workspace_name() {
  qd_curl GET "/workspaces/$1" "" "$2" 2>/dev/null && [ "$QD_CODE" = 200 ] || return 0
  printf '%s' "$QD_BODY" | qd_json_field name | qd_clean_name
}
