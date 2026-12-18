#!/usr/bin/env bash

. "$(dirname "$0")/harness.sh"

# `skipClients` in plugin.json names clients the plugin does not support. They
# get no page and no folder, and the compatibility table says Not supported.
example="$SDK/example"

built() {
  local made="$WORK/$1" skipped="$2"
  rm -rf "$made"
  mkdir -p "$made"
  tar --create --file - --exclude distributions --directory "$example" . | tar --extract --file - --directory "$made"
  jq --tab --argjson s "$skipped" '.skipClients = $s' "$example/plugin.json" > "$made/plugin.json"
}

printf "Test group: a client switched off gets nothing\n"

built some '["zcode", "claude-chat"]'
"$SDK/build" "$WORK/some" >/dev/null
assert "the build succeeds" "$?" "a manifest with skipClients was refused"
OFF="$WORK/some/distributions"

[ ! -e "$OFF/claude/clients/zcode.md" ] && [ ! -e "$OFF/claude/clients/claude-chat.md" ]
assert "neither has a page" "$?" "$(ls "$OFF/claude/clients")"

[ -f "$OFF/claude/clients/claude-code-local.md" ] && [ -f "$OFF/claude/clients/claude-cowork.md" ]
assert "the other clients of the same distribution keep theirs" "$?" "$(ls "$OFF/claude/clients")"

! grep --quiet --fixed-strings 'distributions/claude/clients/zcode.md' "$WORK/some/INSTALL.md" \
  && ! grep --quiet --fixed-strings 'distributions/claude/clients/claude-chat.md' "$WORK/some/INSTALL.md"
assert "INSTALL.md lists neither" "$?" "$(grep 'zcode\|claude-chat' "$WORK/some/INSTALL.md")"

grep --quiet --extended-regexp '^\| ZCode \|.*\| Not supported \|' "$WORK/some/COMPATIBILITY.md" \
  && grep --quiet --extended-regexp '^\| Claude Chat \|.*\| Not supported \|' "$WORK/some/COMPATIBILITY.md"
assert "COMPATIBILITY.md says Not supported for both" "$?" "$(grep 'ZCode\|Claude Chat' "$WORK/some/COMPATIBILITY.md")"

printf "\nTest group: a distribution with no client left is not written\n"

built cloud '["claude-code-cloud"]'
"$SDK/build" "$WORK/cloud" >/dev/null
assert "it builds" "$?" "switching one client off broke the build"
[ ! -d "$WORK/cloud/distributions/claude-code-cloud" ]
assert "and its distribution folder is not there" "$?" "$(ls "$WORK/cloud/distributions")"

built none '["claude-code-local", "claude-chat", "claude-cowork", "zcode", "claude-code-cloud", "codex", "antigravity", "pi"]'
"$SDK/build" "$WORK/none" >/dev/null 2>&1
[ "$?" != "0" ]
assert "switching off every client is refused" "$?" "the build exited 0 having written nothing"

printf "\nTest group: a client the SDK does not know is refused\n"

built typo '["claude-cod"]'
said="$("$SDK/build" "$WORK/typo" 2>&1)"
[ "$?" != "0" ]
assert "a misspelled client fails the build" "$?" "it was ignored, and the client was built anyway"
printf '%s' "$said" | grep --quiet --fixed-strings 'claude-cod'
assert "and the message names it" "$?" "it said '$said'"

printf "\nTest group: leaving the field out changes nothing\n"

built empty '[]'
"$SDK/build" "$WORK/empty" >/dev/null
diff --recursive --exclude plugin.json "$WORK/empty/distributions" "$BUILT" >/dev/null 2>&1 || [ "$PLUGIN" != "$SDK/example" ]
assert "an empty list builds what a plugin without the field builds" "$?" \
  "$(diff --recursive --exclude plugin.json "$WORK/empty/distributions" "$BUILT" | head -5)"

counted
