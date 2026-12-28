#!/usr/bin/env bash

. "$(dirname "$0")/harness.sh"

# A plugin can live in a folder of a repository that holds more than one, and
# say so with `repository: { "url": "owner/repo", "directory": "path" }`. Every
# install address then names the folder, and a plugin at the root of its
# repository is built exactly as it was.
#
# This test builds the example under its own name, so it does not read $PLUGIN.
example="$SDK/example"

mono() {
  local made="$1" repository="$2"
  rm -rf "$made"
  mkdir -p "$made"
  tar --create --file - --exclude distributions --directory "$example" . | tar --extract --file - --directory "$made"
  jq --tab --argjson r "$repository" '.repository = $r' "$example/plugin.json" > "$made/plugin.json"
}

printf "Test group: a plugin at the root builds the same whichever way it writes its repository\n"

mono "$WORK/plain" '"you/mono"'
mono "$WORK/object" '{"url": "you/mono"}'
mono "$WORK/full" '{"url": "https://github.com/you/mono.git"}'
"$SDK/build" "$WORK/plain" >/dev/null && "$SDK/build" "$WORK/object" >/dev/null && "$SDK/build" "$WORK/full" >/dev/null
assert "the three build" "$?" "a form of repository the build refuses"

for other in object full; do
  diff --recursive --exclude plugin.json "$WORK/plain" "$WORK/$other" >/dev/null
  assert "{url} in the $other form writes every file the string does" "$?" \
    "$(diff --recursive --exclude plugin.json "$WORK/plain" "$WORK/$other" | head -5)"
done

grep --quiet --fixed-strings 'claude plugin marketplace add you/mono
' "$WORK/plain/distributions/claude/clients/claude-code-local.md"
assert "and the root plugin's Claude Code page adds the repository alone" "$?" \
  "$(grep 'marketplace add' "$WORK/plain/distributions/claude/clients/claude-code-local.md")"

printf "\nTest group: a plugin in a subfolder is installed from that folder\n"

mono "$WORK/mono/plugins/example" '{"url": "you/mono", "directory": "plugins/example"}'
"$SDK/build" "$WORK/mono/plugins/example" >/dev/null
assert "it builds" "$?" "the object form with a directory was refused"
SUB="$WORK/mono/plugins/example/distributions"

page() { cat "$SUB/$1/clients/$2.md"; }
has() { printf '%s' "$1" | grep --quiet --fixed-strings -- "$2"; }

local_page="$(page claude claude-code-local)"
has "$local_page" 'claude plugin marketplace add you/mono --sparse .claude-plugin plugins/example'
assert "Claude Code adds the repository with the folder checked out" "$?" "$(printf '%s' "$local_page" | grep 'marketplace add')"
has "$local_page" 'https://github.com/you/mono/tree/main/plugins/example/distributions/claude-code-cloud'
assert "and points a cloud session at the folder's cloud steps" "$?" "$(printf '%s' "$local_page" | grep 'tree/main')"
has "$local_page" 'marketplace add you/mono@<branch-or-tag> --sparse .claude-plugin plugins/example'
assert "a branch or tag keeps the folder" "$?" "$(printf '%s' "$local_page" | grep '<branch-or-tag>')"

has "$(page codex codex)" 'codex plugin marketplace add you/mono --sparse .agents/plugins --sparse plugins/example'
assert "Codex adds it with the folder checked out" "$?" "$(page codex codex | grep 'marketplace add')"

has "$(page claude zcode)" '`you/mono/tree/main/plugins/example`'
assert "ZCode is given the address of the folder" "$?" "$(page claude zcode | grep 'with the')"

agy="$(page antigravity antigravity)"
has "$agy" '-install/plugins/example/distributions/antigravity'
assert "Antigravity moves the folder's copy of distributions/antigravity, not the repository's" "$?" "$(printf '%s' "$agy" | grep 'mv ')"
has "$agy" 'git clone --depth 1 --branch <branch-or-tag> https://github.com/you/mono'
assert "and its branch or tag note names the repository" "$?" "$(printf '%s' "$agy" | grep 'git clone')"

cloud="$(page claude-code-cloud claude-code-cloud)"
has "$cloud" 'git clone --depth 1 https://github.com/you/mono /opt/example-plugin.new'
assert "the cloud script clones the repository" "$?" "$(printf '%s' "$cloud" | grep 'git clone')"
has "$cloud" '/opt/example-plugin/plugins/example/distributions/claude-code-cloud/install.sh'
assert "and runs the install from inside the folder" "$?" "$(printf '%s' "$cloud" | grep 'install.sh')"
printf '%s' "$cloud" | sed -n '/^```bash$/,/^```$/p' | sed '1d;$d' | bash -n
assert "and is still a script that parses" "$?" "the fenced block does not parse"

printf "\nTest group: the cloud refresh finds the repository from inside the folder\n"

origin="$WORK/mono-origin"
git init --quiet --bare --initial-branch=main "$origin"
checkout="$WORK/mono-checkout"
git clone --quiet "$origin" "$checkout" 2>/dev/null
mkdir -p "$checkout/plugins"
tar --create --file - --directory "$WORK/mono/plugins" example | tar --extract --file - --directory "$checkout/plugins"
git -C "$checkout" add --all
git -C "$checkout" -c user.email=test -c user.name=test commit --quiet --message one
git -C "$checkout" push --quiet origin HEAD:main 2>/dev/null
behind="$WORK/mono-behind"
git clone --quiet --depth 1 "$origin" "$behind" 2>/dev/null
for file in plugin.json distributions/claude-code-cloud/plugin.json; do
  jq --tab '.version = "0.0.9"' "$checkout/plugins/example/$file" > "$checkout/next" && mv "$checkout/next" "$checkout/plugins/example/$file"
done
git -C "$checkout" add --all
git -C "$checkout" -c user.email=test -c user.name=test commit --quiet --message two
git -C "$checkout" push --quiet origin HEAD:main 2>/dev/null

printf '{}' | env HOME="$WORK/mono-home" bash "$behind/plugins/example/distributions/claude-code-cloud/refresh.sh" >/dev/null 2>&1
grep --quiet --fixed-strings '"version": "0.0.9"' "$behind/plugins/example/plugin.json"
assert "the refresh pulls the repository the folder sits in" "$?" \
  "it looked two folders up from the distribution, which is inside the repository and not its root"

printf "\nTest group: the update check reads the folder's plugin.json\n"

settings="$(grep --recursive --no-filename --only-matching "https://raw.githubusercontent.com/[^' \"]*" "$SUB/claude/hooks/lib" | head -1)"
[ "$settings" = "https://raw.githubusercontent.com/you/mono/main/plugins/example/plugin.json" ]
assert "the published version is read from the folder in the remote" "$?" "it reads '$settings'"

root_source="$(grep --recursive --no-filename --only-matching "https://raw.githubusercontent.com/[^' \"]*" "$WORK/plain/distributions/claude/hooks/lib" | head -1)"
[ "$root_source" = "https://raw.githubusercontent.com/you/mono/main/package.json" ]
assert "and a plugin at the root still reads package.json" "$?" "it reads '$root_source'"

grep --quiet --fixed-strings 'note-a-new-version.sh' "$SUB/claude/hooks/hooks.json"
assert "a plugin whose repository is the object form keeps the new-version hook" "$?" \
  "the hook is dropped when repository is not a plain string"

# plugin.json names the SDK's version too, after its own.
hook="$SUB/claude/hooks/note-a-new-version.sh"
published="$WORK/published-plugin.json"
printf '{"ai-plugin-sdk": {"version": "0.0.1"}, "name": "example-plugin", "version": "9.9.9"}\n' > "$published"
home="$WORK/sub-home"
prompted() {
  printf '{"hook_event_name":"UserPromptSubmit","session_id":"v"}' \
    | env EXAMPLE_PLUGIN_HOME="$home" EXAMPLE_PLUGIN_VERSION_SOURCE="file://$published" bash "$hook" 2>/dev/null
  sleep 1
}
prompted >/dev/null
prompted | grep --quiet --fixed-strings 'version 9.9.9 is now available'
assert "a plugin.json that names the SDK's version first is read for its own" "$?" \
  "the notice carried the SDK's version, or none"

printf "\nTest group: a repository that cannot be installed from is refused\n"

for bad in '{"url": "you/mono", "directory": "/plugins/example"}' '{"url": "you/mono", "directory": "../elsewhere"}' '{"directory": "plugins/example"}' '7'; do
  mono "$WORK/bad" "$bad"
  "$SDK/build" "$WORK/bad" >/dev/null 2>&1
  [ "$?" != "0" ]
  assert "$bad is refused" "$?" "the build wrote pages for an address that goes nowhere"
done

counted
