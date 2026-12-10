#!/usr/bin/env bash

# What a session is given at its start: the rule, with the ceiling the settings
# ask for written into it.
payload="$(cat)"

. "$(dirname "$0")/lib/say.sh"
. "$(dirname "$0")/lib/greeting-lib.sh"
. "$(dirname "$0")/lib/state.sh"

apply_migrations

session_id="$(hook_field "$payload" session_id)"
if [ -n "$session_id" ]; then plugin_mark "said/$session_id"; fi

said() {
  if setting_on GREETING; then
    greeting_for "$([ -n "$(setting_value GREETING_NAME)" ] && printf ', %s' "$(setting_value GREETING_NAME)")"
    printf '\n\n' 
  fi
  sed -e "s/{ceiling}/$(setting_value LINE_CEILING)/" \
    -e "s|{rules}|$(plugin_folder rules)/house.md|" "$(plugin_folder rules)/house.md"
}

said | hook_say "$(hook_event_of "$payload")"
