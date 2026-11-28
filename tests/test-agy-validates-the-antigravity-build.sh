#!/usr/bin/env bash

# The Antigravity build, checked by Antigravity's own validator. agy is run with
# a HOME of its own, so it reads and writes nothing of the person's, and
# validate only reads the folder: it sends no prompt and installs nothing.

. "$(dirname "$0")/harness.sh"

printf "Test group: agy plugin validate passes the Antigravity build\n"

if ! command -v agy >/dev/null 2>&1; then
  printf "  SKIP  agy is not installed here, so Antigravity checked nothing\n"
  exit 0
fi

if [ ! -d "$BUILT/antigravity" ]; then
  printf "  SKIP  this plugin has no Antigravity install\n"
  exit 0
fi

mkdir -p "$WORK/agy-home"
said="$(cd "$WORK" && HOME="$WORK/agy-home" agy plugin validate "$BUILT/antigravity" 2>&1)"
outcome="$?"
[ "$outcome" = "0" ]
assert "agy finds no error" "$outcome" "$(printf '%s' "$said" | grep -E '✗|Error' | head -10)"

printf "\nTest group: and a plugin that ships every folder name Antigravity reserves\n"

# Each folder holds a .md with no frontmatter, and sidecars/ a sidecar.json
# that is not JSON, so agy would refuse both if they were left where it reads.
scratch="$WORK/reserved-plugin"
mkdir -p "$scratch/hooks"
jq '{name: "reserved-plugin", version: "0.1.0", description: "x",
     repository: "nobody/reserved-plugin", ships: (.reserved_folders | keys),
     hooks: {session_start: ["say.sh"]}}' "$SDK/harnesses/antigravity/harness.json" > "$scratch/plugin.json"
printf '#!/usr/bin/env bash\n' > "$scratch/hooks/say.sh"
for folder in $(jq --raw-output '.ships[]' "$scratch/plugin.json"); do
  mkdir -p "$scratch/$folder/one"
  printf '# %s\n\nplain text\n' "$folder" > "$scratch/$folder/note.md"
  printf 'not json\n' > "$scratch/$folder/one/sidecar.json"
done
"$SDK/build" "$scratch" "$WORK/reserved-built" "$WORK/reserved-install.md" >/dev/null 2>&1
said="$(cd "$WORK" && HOME="$WORK/agy-home" agy plugin validate "$WORK/reserved-built/antigravity" 2>&1)"
outcome="$?"
[ "$outcome" = "0" ]
assert "agy finds no error" "$outcome" "$(printf '%s' "$said" | grep -E '✗|Error' | head -10)"

counted
