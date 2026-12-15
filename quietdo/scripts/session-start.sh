#!/usr/bin/env bash
# QuietDo SessionStart hook; "continue" as its argument means the same Claude Code process goes on
# (/clear, compaction). Silent, and exit 0, whenever it cannot do its job.
command -v curl >/dev/null 2>&1 || exit 0
# Keys are no longer plugin settings; an older install may still pass them, so no child inherits them.
unset CLAUDE_PLUGIN_OPTION_API_KEY CLAUDE_PLUGIN_OPTION_MORE_API_KEYS
. "$(dirname "$0")/lib.sh"

sync_api_url() {
  local api_url="${CLAUDE_PLUGIN_OPTION_API_URL:-}"
  api_url="${api_url%/}"
  [ -n "$api_url" ] || return 0
  qd_safe_url "$api_url" || { echo "QuietDo: refused api_url, it must be https:// (plain http only for localhost)." >&2; return 0; }
  ( umask 077 && mkdir -p "$QD_CONFIG_DIR" ) || return 0
  chmod 700 "$QD_CONFIG_DIR" 2>/dev/null
  ( umask 077 && printf '%s\n' "$api_url" > "$QD_CONFIG_DIR/api_url" )
}

sync_autostart() {
  local file="$QD_CONFIG_DIR/autostart"
  case "${CLAUDE_PLUGIN_OPTION_AUTOSTART:-}" in
    "") rm -f "$file" ;;
    true) qd_write_state "$file" on ;;
    *) qd_write_state "$file" off ;;
  esac
}

# A session starts as autostart says; /clear and compaction keep what start or stop chose.
sync_session() {
  local file
  qd_prune_sessions
  file=$(qd_session_file) || return 0
  [ "$1" = continue ] && [ -e "$file" ] && return 0
  qd_write_state "$file" "$(qd_autostart)"
}

# Up to 0.3.0 the keys from the plugin settings were copied into keys/, one file per workspace.
# Each one moves into stored/ unless that workspace already has a stored key, then the old
# file goes, so an upgrade keeps working without the key being entered again.
migrate_old_keys() {
  local old="$QD_CONFIG_DIR/keys" file ws key name
  [ -d "$old" ] || return 0
  for file in "$old"/*; do
    [ -f "$file" ] || continue
    ws="${file##*/}"
    if qd_valid_id "$ws" && [ ! -f "$QD_STORED_DIR/$ws" ]; then
      key=$(head -n 1 "$file" | tr -d '\r\n')
      if [[ "$key" =~ ^qd_[A-Za-z0-9_-]{20,}$ ]]; then
        name=$(qd_workspace_name "$ws" "$key")
        qd_store_key "$ws" "$key" "$name" || { key=""; continue; }
      fi
      key=""
    fi
    rm -f "$file"
  done
  rmdir "$old" 2>/dev/null
  return 0
}

sync_api_url
sync_autostart
sync_session "${1:-}"
migrate_old_keys
ws=$(qd_link_value workspace)
[ -n "$(qd_link_value project)" ] || exit 0
if ! qd_key_for "$ws" >/dev/null; then
  echo "QuietDo: no stored key reaches this repo's workspace ($ws); run \`qd keys add\` in a terminal of your own, not in this chat."
  exit 0
fi
qd_curl GET "$(qd_briefing_path)" 2>/dev/null || exit 0
[ "$QD_CODE" = 200 ] && qd_print_briefing
exit 0
