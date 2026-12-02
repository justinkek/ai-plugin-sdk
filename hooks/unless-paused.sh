#!/usr/bin/env bash

payload="$(cat)"

. "$(dirname "$0")/lib/payload.sh"
. "$(dirname "$0")/lib/state.sh"

if plugin_paused "$(hook_field "$payload" session_id 2>/dev/null || true)"; then
  exit 0
fi

printf '%s' "$payload" | bash "$@"
