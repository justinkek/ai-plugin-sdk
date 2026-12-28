#!/usr/bin/env bash

# build sets sdk, plugin, out and page before sourcing this, and everything
# this sets is read by the other files in builder/. shellcheck reads one file
# at a time and can see neither side of that.
# shellcheck disable=SC2154,SC2034

# The plugin's manifest, read once, and everything written with its name left
# open. Every other file in builder/ reads what this sets.

manifest="$plugin/plugin.json"
[ -f "$manifest" ] || { printf 'no plugin.json in %s\n' "$plugin" >&2; exit 1; }

# plugin.json names each hook under a common event name, and a hook can be an
# object with an `on` list saying which tool calls, or which of the event's own
# values, it runs for:
#
#   "before_tool": [ { "script": "guard.sh", "on": ["bash(git *)", "edit(*.sh)"] } ]
#
# Everything after this reads one shape: each event under the name the
# registrations carry, holding script names, with the `on` lists kept aside in
# hook_on. A client's own event name is refused, with the common one to use,
# so there is one way to write a manifest.
source_manifest="$manifest"
unknown_events="$(jq --raw-output --slurpfile events "$sdk/builder/events.json" '
  $events[0].events as $names
  | (.hooks // {}) | keys[] | select($names[.] == null) | . as $key
  | ($names | to_entries | map(select(.value == $key)) | first | .key) as $common
  | if $common then "\($key) is \($common)" else $key end
' "$source_manifest")"
if [ -n "$unknown_events" ]; then
  printf 'plugin.json names hooks under events the SDK does not know:\n\n' >&2
  printf '  %s\n' "$unknown_events" >&2
  printf '\nName each by its common name. The ones it knows are in builder/events.json.\n' >&2
  exit 1
fi
if jq --exit-status 'has("clients")' "$source_manifest" >/dev/null; then
  printf 'plugin.json names `clients`, which the SDK no longer reads.\n\n' >&2
  printf 'Which clients a plugin reaches is worked out from the hooks and skills it\n' >&2
  printf 'has, against what each client runs. Take the field out.\n' >&2
  exit 1
fi

# `repository` is `owner/repo`, or `{ "url": "owner/repo", "directory": "path" }`
# for a plugin that lives in a folder of a repository that holds more than one,
# the way npm writes it. The url may also be the full https://github.com address.
# Everything after this reads the one shape: `repository` is `owner/repo` and
# `repositoryDirectory` is the folder, with no slash at either end, or absent.
if ! jq --exit-status '
  (.repository // "") as $r
  | ($r | type) == "string" or (($r | type) == "object" and (($r.url // "") | type) == "string"
      and (($r.directory // "") | type) == "string")' "$source_manifest" >/dev/null; then
  printf 'plugin.json names `repository` as neither "owner/repo" nor {"url", "directory"}.\n' >&2
  exit 1
fi
known_clients="$(for folder in "$sdk"/clients/*/; do basename "$folder"; done)"
unknown_clients="$(jq --raw-output --arg known "$known_clients" '
  ($known | split("\n")) as $known
  | (.skipClients // [])[] | select(. as $c | $known | index($c) | not)' "$source_manifest")"
if [ -n "$unknown_clients" ]; then
  printf 'plugin.json skipClients names clients the SDK does not know:\n\n' >&2
  printf '  %s\n' "$unknown_clients" >&2
  printf '\nThe ones it knows are the folders in clients/: %s\n' "$(printf '%s' "$known_clients" | paste -sd ' ' -)" >&2
  exit 1
fi

manifest="$(mktemp)"
trap 'rm -f "$manifest"' EXIT
jq --slurpfile events "$sdk/builder/events.json" '
  $events[0].events as $names
  | (.repository // "") as $r
  | (if ($r | type) == "object" then ($r.url // "") else $r end
      | sub("^https://github.com/"; "") | sub("\\.git$"; "") | sub("/$"; "")) as $url
  | (if ($r | type) == "object" then ($r.directory // "") else "" end
      | sub("^\\./"; "") | sub("/+$"; "")) as $directory
  | (if $url == "" then del(.repository) else .repository = $url end)
  | (if $directory == "" then . else .repositoryDirectory = $directory end)
  | .hook_on = ([(.hooks // {}) | to_entries[] | .value[]?
      | select(type == "object" and ((.on // []) | length) > 0) | {key: .script, value: .on}] | from_entries)
  | .hooks = ((.hooks // {}) | with_entries(
      .key |= $names[.]
      | .value |= map(if type == "object" then .script else . end)))
' "$source_manifest" > "$manifest"

says() { jq --raw-output "$1 // empty" "$manifest"; }

# The auto mode rules a plugin asks a person to add, each with the reason:
#
#   "auto_mode": { "allow": [ { "rule": "...", "why": "..." } ] }
#
# A person reads both before they answer, so neither may be empty, and neither
# may hold a character a terminal does not show as itself, which could hide part
# of the rule.
if ! jq --exit-status '
  def shown: type == "string" and test("\\S") and (test("[\\p{Cc}\\p{Cf}\\p{Zl}\\p{Zp}]") | not);
  (has("auto_mode") | not) or (.auto_mode
    | type == "object" and (keys - ["allow"]) == [] and (.allow | type == "array")
      and all(.allow[]; type == "object" and (.rule | shown) and (.why | shown)))
' "$manifest" >/dev/null; then
  printf 'plugin.json auto_mode is {"allow": [{"rule": "...", "why": "..."}]} and nothing else.\n' >&2
  printf 'Every rule needs a `why`, and both are one line of plain text.\n' >&2
  exit 1
fi
auto_mode_rules="$(jq '.auto_mode.allow // [] | length' "$manifest")"

name="$(says .name)"
version="$(says .version)"
display="$(says '.displayName // .name')"
repository="$(says .repository)"
directory="$(says .repositoryDirectory)"
case "$directory" in
  /* | *..* | *\\*)
    printf 'plugin.json repository.directory is a path inside the repository, such as plugins/name.\n' >&2
    printf 'It does not start with a slash and it does not climb out with `..`.\n' >&2
    exit 1 ;;
esac
if [ -n "$directory" ] && [ -z "$repository" ]; then
  printf 'plugin.json repository.directory needs repository.url beside it.\n' >&2
  exit 1
fi
# A plugin in a folder of its repository is installed from that folder, and
# every page reaches it through these. For a plugin at the root of its
# repository each is empty or what it always was, so its pages do not change.
#   subpath    the folder with a slash after it, to put in front of a path
#   tree       what follows owner/repo to name the folder on GitHub
#   up         how a script in distributions/<harness> climbs to the repository
#   claude_sparse, codex_sparse   what a marketplace add is told to check out
subpath="${directory:+$directory/}"
tree="${directory:+/tree/main/$directory}"
up="../.."
rest="$directory"
while [ -n "$rest" ]; do
  up="$up/.."
  case "$rest" in */*) rest="${rest#*/}" ;; *) rest="" ;; esac
done
claude_sparse="${directory:+ --sparse .claude-plugin $directory}"
codex_sparse="${directory:+ --sparse .agents/plugins --sparse $directory}"
# The file the update check reads the published version from. A plugin at the
# root of its repository has a package.json there; one in a folder has no
# package.json that is its own, so it reads its plugin.json.
version_file="${directory:+$directory/plugin.json}"
version_file="${version_file:-package.json}"
[ -n "$name" ] && [ -n "$version" ] || { printf 'plugin.json needs a name and a version\n' >&2; exit 1; }

# What this SDK is, and what the plugin says it needs. A plugin that asks for
# more than this copy has would be built by rules it has not got.
sdk_version="$(jq --raw-output '.version' "$sdk/package.json")"
sdk_wanted="$(says '."ai-plugin-sdk".version')"
if [ -n "$sdk_wanted" ] && [ "$sdk_wanted" != "$sdk_version" ] \
  && [ "$(printf '%s\n%s\n' "$sdk_version" "$sdk_wanted" | sort --version-sort | tail -1)" = "$sdk_wanted" ]; then
  printf '%s asks for ai-plugin-sdk %s, and this copy is %s.\n\n' "$name" "$sdk_wanted" "$sdk_version" >&2
  printf 'Pull the SDK, or lower the version in plugin.json.\n' >&2
  exit 1
fi

prefix="$(printf '%s' "$name" | tr '[:lower:]-' '[:upper:]_')"
# Not a path this shell resolves: it is written into a page for a person to
# read, where ~ is what they want to see.
# shellcheck disable=SC2088
home="~/.$name"
generated="Generated by the ai-plugin-sdk build. Edit the plugin's own sources instead."
published="https://github.com/$repository/blob/main${directory:+/$directory}"

# The hooks a distribution registers: the plugin's own, and the SDK's own
# beside them. A plugin with only skills declares none and still gets the SDK's,
# so it is told when a newer version is out. What the session start hooks print reaches a client that drops
# it only if something prints it again on the first prompt, so a plugin that
# has a session start print gets the pair of hooks that carries it.
effective_hooks() {
  jq --arg repository "$repository" '
    ["mark-session-started.sh", "print-session-start-if-missed.sh", "replay-notes.sh",
     "note-a-new-version.sh"] as $ours
    | ((.hooks // {})
      | if length == 0 then {UserPromptSubmit: []} else . end)
      # A plugin that names a hook the SDK owns is naming a file it did not
      # write, and the SDK registers that file itself. Naming it twice would
      # run it twice.
      | with_entries(.value |= (. - $ours))
      | (if ((.SessionStart // []) | length) > 0 then
           .SessionStart += ["mark-session-started.sh"]
           | .UserPromptSubmit = (["print-session-start-if-missed.sh"] + (.UserPromptSubmit // []))
         else . end)
      # A note the last turn left is read last, next to the prompt it is about.
      | .UserPromptSubmit = ((.UserPromptSubmit // []) + ["replay-notes.sh"])
      # A plugin with nowhere to read a published version from is never told
      # there is a newer one.
      | (if $repository == "" then .
         else .UserPromptSubmit = (["note-a-new-version.sh"] + .UserPromptSubmit) end)
  ' "$manifest"
}

# Which of the SDK's own hooks this plugin's distributions carry: whatever the
# registration above names, so a file copied and a file registered cannot differ.
sdk_hooks() {
  local script named
  for script in "$sdk"/hooks/*.sh; do
    named="$(basename "$script")"
    effective_hooks | jq --exit-status --arg s "$named" 'any(.[]?[]; . == $s)' >/dev/null \
      && printf '%s\n' "$named"
  done
}

# The hooks a person is asked to trust, counted once for every page that says
# how many there are.
hook_count="$(effective_hooks | jq '[.[]?[]] | length')"

# The script a page tells someone to run by hand to be given what a session is
# given at its start.
session_start="$(jq --raw-output '.hooks.SessionStart[0] // empty' "$manifest")"

# The same map a harness that spawns the scripts itself has to be handed.
hooks_by_event="$(effective_hooks | jq --compact-output .)"

# How the harness being built names the plugin's directory. It differs per
# harness and is read by everything that fills a page, so it is set in one named
# place rather than passed through six functions that only carry it onwards.
harness_root=""
use_harness_root() { harness_root="$1"; }

# Everything written with the plugin's name left open, filled in here.
filled() {
  sed -e "s|{{name}}|$name|g" \
      -e "s|{{display}}|$display|g" \
      -e "s|{{version}}|$version|g" \
      -e "s|{{repository}}|$repository|g" \
      -e "s|{{directory}}|$directory|g" \
      -e "s|{{subpath}}|$subpath|g" \
      -e "s|{{tree}}|$tree|g" \
      -e "s|{{up}}|$up|g" \
      -e "s|{{claude-sparse}}|$claude_sparse|g" \
      -e "s|{{codex-sparse}}|$codex_sparse|g" \
      -e "s|{{version-file}}|$version_file|g" \
      -e "s|{{prefix}}|$prefix|g" \
      -e "s|{{home}}|$home|g" \
      -e "s|{{hooks}}|$hook_count|g" \
      -e "s|{{session-start}}|$session_start|g" \
      -e "s|{{hooks-by-event}}|$hooks_by_event|g" \
      -e "s|{{root}}|${1-$harness_root}|g"
}

# A default names the two directories before there is a home to point at. A
# person reading a page wants the path, so it is filled in here.
pathed() { sed -e "s|{state}|$home/state|g" -e "s|{home}|$home|g"; }

# The settings a plugin declares, over the ones every plugin gets. The built-in
# ones are filled first, because one of them names the plugin's repository.
# A plugin with no repository has nowhere to read a published version from, so
# it gets neither the update check nor the settings that shape it.
settings_json() {
  local builtin="$sdk/lib/settings.json" held
  # An empty root, because a setting is the same on every harness.
  held="$(filled '' < "$builtin")"
  if [ -z "$repository" ]; then
    held="$(printf '%s' "$held" | jq 'del(.UPDATE_CHECK, .UPDATE_CHECK_DAYS, .VERSION_SOURCE)')"
  fi
  # A list comes with the switch that leaves out what the plugin ships, so a
  # plugin declares the list alone.
  printf '%s' "$held" | jq --arg prefix "$prefix" --slurpfile declared <(jq '.settings // {}' "$manifest") '
    . * ($declared[0] // {})
    | . + (to_entries | map(select(.value.kind == "list") | {
        key: (.key + "_SHIPPED"),
        value: {
          kind: "switch",
          default: "on",
          says: "`off` leaves out the \(.value.default // [] | length) items the plugin ships in `\($prefix)_\(.key)`, so only the ones turned on there are used"
        }
      }) | from_entries)'
}
