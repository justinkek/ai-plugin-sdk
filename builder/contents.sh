#!/usr/bin/env bash

# build sources this file after builder/manifest.sh, so what that sets is
# already here. shellcheck reads one file at a time and cannot see it.
# shellcheck disable=SC2154

# What an install copies out of a distribution folder: the hooks and the
# libraries beside them, whatever else the plugin ships, and the skills.

# One case arm per setting, so a hook reads a default, a kind or a list of
# allowed values without jq.
case_function() {
  local named="$1" filter="$2"
  printf '%s() {\n  case "$1" in\n' "$named"
  settings_json | jq --raw-output "$filter" \
    | sed 's/printf %s/printf '"'"'%s'"'"'/'
  printf '  esac\n}\n'
}

# What the libraries read in place of knowing a plugin. Written into every
# distribution, so a hook needs no jq to read a setting.
plugin_manifest_sh() {
  local harness="$1" folder
  printf '#!/usr/bin/env bash\n\n'
  printf '# The plugin these libraries were built for. Nothing else here names it.\n\n'
  printf "PLUGIN_NAME='%s'\n" "$name"
  printf "PLUGIN_PREFIX='%s'\n" "$prefix"
  printf "PLUGIN_DISPLAY_NAME='%s'\n\n" "$display"

  # A list's default is its items, one to a line, so a hook reads the shipped
  # list without jq.
  case_function plugin_setting_default \
    'to_entries[] | "    \(.key)) printf %s \(.value.default | if type == "array" then join("\n") else (. // "") end | @sh) ;;"'
  printf '\n'
  case_function plugin_setting_kind \
    'to_entries[] | "    \(.key)) printf %s \(.value.kind // "text" | @sh) ;;"'
  printf '\n'
  case_function plugin_setting_values \
    'to_entries[] | select(.value.values) | "    \(.key)) printf %s \((.value.values | join(" ")) | @sh) ;;"'

  # Which tool calls, or which of an event's own values, each hook asked for in
  # its `on` list. A hook with none is not named, and wants everything.
  printf '\nplugin_hook_on() {\n  case "$1" in\n'
  jq --raw-output '(.hook_on // {}) | to_entries[]
    | "    \(.key | @sh)) printf '"'"'%s\\n'"'"' \(.value | map(@sh) | join(" ")) ;;"' "$manifest"
  printf '  esac\n}\n'

  # What this plugin prints at the start of a session, for the SDK's own hook
  # that prints it again on a client that never carried it.
  # A function with an empty body is a syntax error, and a plugin with no
  # session start hook would otherwise break every library that reads this file.
  printf '\nplugin_session_start_hooks() {\n  :\n'
  jq --raw-output $'.hooks.SessionStart[]? | "  printf \'%s\\\\n\' " + (. | @sh)' "$manifest"
  printf '}\n'

  # Where each folder the plugin ships was written in this distribution, for
  # plugin_folder. A client that reads a folder of that name for itself gets it
  # under another name.
  printf '\nplugin_shipped_as() {\n  case "$1" in\n'
  for folder in $(jq --raw-output '.ships[]? // empty | split("/")[0]' "$manifest" | sort -u); do
    printf "    %s) printf '%%s' %s ;;\n" "$(printf '%q' "$folder")" "$(printf '%q' "$(shipped_as "$harness" "$folder")")"
  done
  printf "    *) printf '%%s' \"\$1\" ;;\n"
  printf '  esac\n}\n'
}

# The name a folder the plugin ships is written under for this harness: its own
# name, unless the client reads a folder of that name for itself. Antigravity
# reads every .md under rules/ as a rule of its own and wants frontmatter on it,
# while a plugin's rules are text its hooks print.
shipped_as() {
  local harness="$1" folder="$2" top rest renamed
  top="${folder%%/*}"
  rest="${folder#"$top"}"
  renamed="$(jq --raw-output --arg top "$top" '.reserved_folders[$top] // empty' \
    "$sdk/harnesses/$harness/harness.json")"
  printf '%s%s' "${renamed:-$top}" "$rest"
}

# A generated file says so on its second line, so a reader who opens one knows
# before they edit it.
# A file whose comment is not `#` says so the same way, on its first line,
# because nothing above it needs to stay there.
mark_line() {
  local file="$1" line="$2"
  [ -f "$file" ] || return 0
  sed -i.bak "1i\\
$line" "$file"
  rm -f "$file.bak"
}

mark_scripts() {
  local folder="$1" script
  while read -r script; do
    [ -n "$script" ] && [ -f "$script" ] || continue
    sed -i.bak "1a\\
# $generated" "$script"
    rm -f "$script.bak"
  done < <(find "$folder" -name '*.sh' -type f | sort)
}

fires_here() {
  local harness="$1" script="$2" client event wanted
  wanted="$(jq --raw-output --arg script "$script" '
    (.hooks // {}) | to_entries[]
    | .key as $event
    | .value[] | (if type == "object" then .script else . end)
    | select(. == $script) | $event
  ' "$source_manifest" | sort --unique)"
  [ -n "$wanted" ] || return 0

  for client in $(served "$harness"); do
    for event in $wanted; do
      if [ "$(client_runs "$client" ".runs.events | index(\"$event\")")" != "" ]; then
        return 0
      fi
    done
  done
  return 1
}

hooks() {
  local harness="$1" target="$2" helper
  mkdir -p "$target/hooks/lib"
  cp "$plugin"/hooks/*.sh "$target/hooks/" 2>/dev/null || true
  for helper in "$target"/hooks/*.sh; do
    [ -f "$helper" ] || continue
    fires_here "$harness" "$(basename "$helper")" || rm -f "$helper"
  done
  # The SDK's own hooks, which a plugin does not write and does not register.
  for helper in $(sdk_hooks); do cp "$sdk/hooks/$helper" "$target/hooks/"; done
  if [ -z "$(harness_says "$harness" .adapter)" ]; then
    cp "$sdk/hooks/unless-paused.sh" "$target/hooks/unless-paused.sh"
  fi
  # lib/ is a directory per subject with one function to a file, so it is copied
  # whole. settings.json is the build's, not a hook's.
  cp -R "$sdk"/lib/. "$target/hooks/lib/"
  rm -f "$target/hooks/lib/settings.json"
  plugin_manifest_sh "$harness" > "$target/hooks/lib/plugin-manifest.sh"

  # A plugin's own hooks/ holds hooks, which a harness runs, and files its hooks
  # source, which nothing runs. The second kind ends -lib.sh, and migrations.sh
  # is one of them by another name. They go beside the SDK's libraries, so what
  # is left in hooks/ is what the manifest registers and nothing else.
  for helper in "$target"/hooks/*-lib.sh "$target/hooks/migrations.sh"; do
    [ -f "$helper" ] || continue
    mv "$helper" "$target/hooks/lib/$(basename "$helper")"
  done
}

# The code that reads a tool call as entries, for the one client family this
# distribution serves and no other.
tool_reader() {
  local harness="$1" target="$2" family
  family="$(harness_says "$harness" .tools)"
  [ -n "$family" ] && [ -f "$sdk/builder/tools/$family.sh" ] || return 0
  cp "$sdk/builder/tools/$family.sh" "$target/hooks/lib/tool/tool_entries_read.sh"
}

# Whatever else the plugin says it ships: its rules, its templates, its data.
# Each goes under the name shipped_as gives it, which a hook finds through
# plugin_folder.
shipped() {
  local harness="$1" target="$2" folder written
  for folder in $(jq --raw-output '.ships[]? // empty' "$manifest"); do
    [ -d "$plugin/$folder" ] || continue
    written="$(shipped_as "$harness" "$folder")"
    mkdir -p "$target/$written"
    cp -R "$plugin/$folder/." "$target/$written/"
  done
}

# The script the settings skill runs to write one setting. It reads the
# libraries beside the hooks, so it goes where they do and nowhere else. The
# settings every plugin gets count, so a plugin declaring none of its own still
# has a skill that names this script.
setting_writer() {
  local target="$1"
  [ "$(settings_json | jq 'length')" != "0" ] || return 0
  cp "$sdk/set-setting.sh" "$target/set-setting.sh"
  cp "$sdk/pause.sh" "$target/pause.sh"
}

# The script a person runs to add the auto mode rules the plugin asks for. It
# goes where a client the install serves has a page saying to run it.
rule_setter() {
  local harness="$1" target="$2" client
  [ "$auto_mode_rules" != "0" ] || return 0
  for client in $(served "$harness"); do
    if page_source install-auto-mode "$client" >/dev/null; then
      cp "$sdk/set-up.sh" "$target/set-up.sh"
      return 0
    fi
  done
}

contents() {
  local harness="$1" target="$2"
  mkdir -p "$target"
  cp "$source_manifest" "$target/plugin.json"

  if ships "$harness" hooks; then hooks "$harness" "$target"; tool_reader "$harness" "$target"; setting_writer "$target"; rule_setter "$harness" "$target"; fi
  shipped "$harness" "$target"
  if ships "$harness" skills; then skills "$harness" "$target"; fi
}
