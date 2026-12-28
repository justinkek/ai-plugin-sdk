#!/usr/bin/env bash

# Adds the auto mode rules this plugin asks for to the person's own Claude Code
# settings, one yes at a time, or takes out the ones it added.
#
#   bash set-up.sh
#   bash set-up.sh --remove
#
# Both are run by a person: with no terminal on standard input, nothing is
# written. A rule already in the settings is not asked about. What was added is
# noted in the plugin's own state folder, once for each settings file, and
# --remove takes out that and no more. A settings file that is a link is written
# through the link, and one that is not the JSON expected is left alone.

. "$(dirname "$0")/hooks/lib/settings.sh"

manifest="$(dirname "$0")/plugin.json"
noted="$PLUGIN_STATE/auto-mode.json"
config="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
settings="${config%/}/settings.json"
case "$settings" in
  "$HOME"/*) shown="~${settings#"$HOME"}" ;;
  *) shown="$settings" ;;
esac

stop() {
  printf '%s\n' "$1" >&2
  exit 1
}

case "$#:${1-}" in
  0:) removing="" ;;
  1:--remove) removing=1 ;;
  *) printf 'usage: set-up.sh [--remove]\n' >&2; exit 2 ;;
esac

command -v jq >/dev/null 2>&1 || stop "set-up.sh needs jq, and there is none here"
[ -t 0 ] || stop "Only a person can answer this, so nothing was written. Run set-up.sh in a terminal."

# The file a chain of links ends at, without readlink -f, which an older Mac
# has not got.
target="$settings"
hops=0
while [ -L "$target" ]; do
  hops=$((hops + 1))
  [ "$hops" -le 40 ] || stop "$shown is a link that leads back to itself, so nothing was written."
  next="$(readlink "$target")"
  case "$next" in
    /*) target="$next" ;;
    *) target="$(dirname "$target")/$next" ;;
  esac
done

# Checked before each question and each write, so a file that changed while a
# question waited is read as it now is.
readable() {
  [ -e "$target" ] || return 0
  [ "$(jq --slurp '
    length == 1 and (.[0] | type == "object"
      and (.autoMode | type == "null" or (type == "object"
        and (.allow | type == "null" or type == "array"))))' "$target" 2>/dev/null)" = "true" ] \
    || stop "$shown is not the JSON expected, so nothing was written. Mend it first."
}

new_settings=""
new_noted=""
trap 'rm -f "$new_settings" "$new_noted"' EXIT

current() {
  if [ -e "$target" ]; then cat "$target"; else printf '{}\n'; fi
}

# The new note is made before the settings are written and moved into place
# after, so a state folder that cannot be written stops the run before any rule
# is added that could not be taken out again.
prepare_note() {
  local held='{}'
  mkdir -p "$PLUGIN_STATE" && new_noted="$(mktemp "$noted.XXXXXX")" \
    || stop "cannot write $PLUGIN_STATE, so nothing was written."
  [ -f "$noted" ] && held="$(cat "$noted")"
  printf '%s' "$held" | jq --arg file "$settings" "$@" > "$new_noted" \
    || stop "cannot read $noted, so nothing was written."
}

# Written whole beside the file and moved over it, so it is never half written.
write_settings() {
  local indent=""
  mkdir -p "$(dirname "$target")" && new_settings="$(mktemp "$target.XXXXXX")" \
    || stop "cannot write $shown"
  if [ -e "$target" ]; then
    [ -w "$target" ] || stop "$shown is read only, so nothing was written."
    cp -p "$target" "$new_settings" || stop "cannot write $shown"
    grep -q "^$(printf '\t')" "$target" && indent="--tab"
  fi
  # Unquoted on purpose: an empty indent is no argument at all.
  # shellcheck disable=SC2086
  current | jq $indent "$@" > "$new_settings" && mv "$new_settings" "$target" \
    || stop "cannot write $shown"
}

wrapped() {
  awk '{
    count = split($0, word, " "); line = ""
    for (i = 1; i <= count; i++) {
      if (line != "" && length(line) + 1 + length(word[i]) > 66) { print line; line = word[i] }
      else line = (line == "" ? word[i] : line " " word[i])
    }
    print line
  }'
}

field() {
  printf '%s\n' "$2" | wrapped | {
    label="$1"
    while IFS= read -r line; do
      printf '  %-8s%s\n' "$label" "$line"
      label=""
    done
  }
}

remove() {
  local record
  record=""
  if [ -f "$noted" ]; then
    record="$(jq --compact-output --arg file "$settings" '.[$file] // empty' "$noted")" \
      || stop "cannot read $noted, so nothing was written."
  fi
  if [ -z "$record" ]; then
    printf '%s added no auto mode rule to %s, so there is nothing to take out.\n' "$PLUGIN_NAME" "$shown"
    return 0
  fi
  readable
  prepare_note 'del(.[$file])'
  if [ -e "$target" ]; then
    write_settings --argjson record "$record" '
      if .autoMode.allow == null then . else
        .autoMode.allow |= map(select(. as $rule | $record.added | index([$rule]) | not))
        | if $record.started_list and (.autoMode.allow - ["$defaults"]) == [] then del(.autoMode.allow) else . end
        | if $record.started_mode and .autoMode == {} then del(.autoMode) else . end
      end'
  fi
  mv "$new_noted" "$noted"
  printf 'Took the auto mode rules %s added out of %s.\n' "$PLUGIN_NAME" "$shown"
}

add() {
  local count index rule why answer started_list started_mode asked=0
  count="$(jq '.auto_mode.allow // [] | length' "$manifest")"
  index=0
  while [ "$index" -lt "$count" ]; do
    rule="$(jq --raw-output --argjson i "$index" '.auto_mode.allow[$i].rule' "$manifest")"
    why="$(jq --raw-output --argjson i "$index" '.auto_mode.allow[$i].why' "$manifest")"
    index=$((index + 1))
    readable
    [ "$(current | jq --arg rule "$rule" '.autoMode.allow // [] | index([$rule]) != null')" = "true" ] && continue
    asked=$((asked + 1))

    printf '%s asks to add 1 auto mode rule to %s\n\n' "$PLUGIN_NAME" "$shown"
    field allow "$rule"
    field why "$why"
    printf '\nAdd it? [y/N] '
    answer=""
    read -r answer || printf '\n'
    case "$answer" in
      [Yy] | [Yy][Ee][Ss]) ;;
      *) printf 'Not added, and nothing was written.\n\n'; continue ;;
    esac

    readable
    started_list="$(current | jq '.autoMode.allow == null')"
    started_mode="$(current | jq '.autoMode == null')"
    prepare_note --arg rule "$rule" --argjson list "$started_list" --argjson mode "$started_mode" '
      .[$file] |= {
        added: (((.added // []) - [$rule]) + [$rule]),
        started_list: (.started_list or $list),
        started_mode: (.started_mode or $mode)
      }'
    write_settings --arg rule "$rule" '
      .autoMode.allow |= (if . == null then ["$defaults", $rule]
        elif index([$rule]) then . else . + [$rule] end)'
    mv "$new_noted" "$noted"
    printf 'Added.\n\n'
  done

  [ "$asked" -gt 0 ] || printf 'Every auto mode rule %s asks for is already in %s.\n' "$PLUGIN_NAME" "$shown"
}

if [ -n "$removing" ]; then remove; else add; fi
