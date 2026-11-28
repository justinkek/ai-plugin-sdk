#!/usr/bin/env bash

# Antigravity reads some folders in a plugin for itself: every .md under rules/
# is a rule of its own and needs frontmatter, and agents/, commands/,
# workflows/, sidecars/ and bin/ each mean something to it too. A plugin's rules
# are text its own hooks print, so the build writes each such folder under the
# name harness.json gives it, and a hook finds it through plugin_folder. This
# needs no agy; test-agy-validates-the-antigravity-build.sh asks agy itself.

. "$(dirname "$0")/harness.sh"

BUILT_HERE="$BUILT/antigravity"
RESERVED="$SDK/harnesses/antigravity/harness.json"

printf "Test group: every .md under rules/ in the Antigravity build has frontmatter\n"

if [ ! -d "$BUILT_HERE" ]; then
  printf "  SKIP  this plugin has no Antigravity install\n"
  counted
  exit $?
fi

# Frontmatter is a first line of --- and a second --- that closes it.
bare=""
while IFS= read -r file; do
  [ -n "$file" ] || continue
  if [ "$(head -1 "$file")" != "---" ] || [ "$(sed -n '2,$p' "$file" | grep -c '^---$')" = "0" ]; then
    bare="$bare ${file#"$BUILT_HERE"/}"
  fi
done < <(find "$BUILT_HERE/rules" -name '*.md' -type f 2>/dev/null)
[ -z "$bare" ]
assert "no rule Antigravity would refuse" "$?" "these have none:$bare"

printf "\nTest group: what the plugin ships is never in a folder Antigravity reads\n"

for folder in $(jq --raw-output '.ships[]? // empty | split("/")[0]' "$MANIFEST" | sort -u); do
  [ -d "$PLUGIN/$folder" ] || continue
  renamed="$(jq --raw-output --arg f "$folder" '.reserved_folders[$f] // empty' "$RESERVED")"
  written="${renamed:-$folder}"

  [ -d "$BUILT_HERE/$written" ]
  assert "$folder/ is written as $written/" "$?" "there is no $written/ in the build"

  if [ -n "$renamed" ]; then
    [ ! -e "$BUILT_HERE/$folder" ]
    assert "and nothing is left at $folder/" "$?" "Antigravity would read it"
  fi

  found="$(bash -c '. "$1/hooks/lib/settings.sh" && plugin_folder "$2"' _ "$BUILT_HERE" "$folder")"
  [ "$found" = "$BUILT_HERE/$written" ]
  assert "plugin_folder $folder names $written/" "$?" "it named $found"
done

printf "\nTest group: every other client keeps the folder its source names\n"

for distribution in $(distributions); do
  [ "$distribution" = "antigravity" ] && continue
  [ -f "$BUILT/$distribution/hooks/lib/settings.sh" ] || continue
  for folder in $(jq --raw-output '.ships[]? // empty | split("/")[0]' "$MANIFEST" | sort -u); do
    [ -d "$PLUGIN/$folder" ] || continue
    found="$(bash -c '. "$1/hooks/lib/settings.sh" && plugin_folder "$2"' _ "$BUILT/$distribution" "$folder")"
    [ "$found" = "$BUILT/$distribution/$folder" ] && [ -d "$found" ]
    assert "$distribution keeps $folder/" "$?" "plugin_folder named $found"
  done
done

printf "\nTest group: a plugin that ships every reserved name builds clean\n"

# A plugin of its own, shipping one folder for each name Antigravity reserves
# and one it does not, each holding a .md with no frontmatter.
scratch="$WORK/reserved-plugin"
mkdir -p "$scratch/hooks"
jq '{name: "reserved-plugin", version: "0.1.0", description: "x",
     repository: "nobody/reserved-plugin", ships: ((.reserved_folders | keys) + ["templates"]),
     hooks: {session_start: ["say.sh"]}}' "$RESERVED" > "$scratch/plugin.json"
printf '#!/usr/bin/env bash\ncat "$(dirname "$0")/lib/say.sh" >/dev/null\n' > "$scratch/hooks/say.sh"
for folder in $(jq --raw-output '.ships[]' "$scratch/plugin.json"); do
  mkdir -p "$scratch/$folder"
  printf '# %s\n\nplain text\n' "$folder" > "$scratch/$folder/note.md"
done
"$SDK/build" "$scratch" "$WORK/reserved-built" "$WORK/reserved-install.md" >/dev/null 2>&1
assert "it builds" "$?" "the build failed"

for folder in $(jq --raw-output '.ships[]' "$scratch/plugin.json"); do
  renamed="$(jq --raw-output --arg f "$folder" '.reserved_folders[$f] // empty' "$RESERVED")"
  if [ -n "$renamed" ]; then
    [ ! -e "$WORK/reserved-built/antigravity/$folder" ] && [ -f "$WORK/reserved-built/antigravity/$renamed/note.md" ]
    assert "$folder/ goes to $renamed/" "$?" "the build left it where Antigravity reads it"
  else
    [ -f "$WORK/reserved-built/antigravity/$folder/note.md" ]
    assert "$folder/ keeps its name" "$?" "the build moved a folder nothing reserves"
  fi
  [ -f "$WORK/reserved-built/claude/$folder/note.md" ]
  assert "and Claude Code still has $folder/" "$?" "only Antigravity reserves these"
done

counted
