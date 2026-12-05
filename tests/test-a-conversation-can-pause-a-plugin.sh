#!/usr/bin/env bash

. "$(dirname "$0")/harness.sh"

printf "Test group: a registration runs every hook through the pause wrapper\n"

for folder in "$BUILT"/*/; do
  harness="$(basename "$folder")"
  if [ -n "$(jq --raw-output '.adapter // empty' "$SDK/harnesses/$harness/harness.json")" ]; then
    grep --quiet --fixed-strings 'plugin_paused' "$BUILT/$harness/$(jq --raw-output '.adapter' "$SDK/harnesses/$harness/harness.json")"
    assert "$harness reads a pause in its own adapter" "$?" "nothing can pause this install"
    continue
  fi
  [ -f "$folder/hooks/unless-paused.sh" ]
  assert "$harness carries the wrapper" "$?" "nothing can pause this install"
done

printf "\nTest group: the clients with a runner of their own read it too\n"

if [ -d "$BUILT/antigravity" ]; then
  grep --quiet --fixed-strings 'plugin_paused' "$BUILT/antigravity/antigravity-hook.sh"
  assert "the Antigravity adapter reads a pause" "$?" "an Antigravity conversation cannot be paused"
fi

if [ -d "$BUILT/pi" ]; then
  grep --quiet --fixed-strings 'unless-paused.sh' "$BUILT/pi/src/index.ts"
  assert "the Pi extension runs its hooks through the wrapper" "$?" "a Pi session cannot be paused"
fi

printf "\nTest group: a pause holds in one conversation and nowhere else\n"

distribution="$(for folder in "$BUILT"/*/; do basename "$folder"; done | grep --line-regexp claude || true)"
if [ -z "$distribution" ]; then
  distribution="$(for folder in "$BUILT"/*/; do basename "$folder"; done | head -1)"
fi

home="$WORK/paused-home"
rm -rf "$home"
export "${PREFIX}_HOME=$home"

started="$BUILT/$distribution/hooks/$(jq --raw-output '.hooks.SessionStart[0] // empty' "$DECLARED")"
if [ ! -f "$started" ]; then
  printf "  SKIP  this plugin prints nothing at session start\n\n"
  counted
  exit $?
fi

wrapper="$BUILT/$distribution/hooks/unless-paused.sh"

said_in() {
  printf '{"hook_event_name":"SessionStart","session_id":"%s"}' "$1" \
    | bash "$wrapper" "$started"
}

if [ -z "$(said_in first)" ]; then
  printf "  SKIP  this plugin's session start says nothing here, so a pause would show nothing\n\n"
  counted
  exit $?
fi

[ -n "$(said_in second)" ]
assert "it speaks before anything is paused" "$?" "there is nothing to pause"

bash "$BUILT/$distribution/pause.sh" pause >/dev/null
assert "the pause script runs" "$?" "a person has no way to ask for one"

[ -z "$(said_in second)" ]
assert "the conversation that asked hears nothing" "$?" "the pause did not take"

[ -n "$(said_in third)" ]
assert "another conversation still hears it" "$?" "one pause silenced every conversation"

[ -z "$(said_in second)" ]
assert "and the pause holds on a later prompt" "$?" "it lasted one prompt only"

bash "$BUILT/$distribution/pause.sh" resume >/dev/null
assert "the resume script runs" "$?" "a pause cannot be undone"

[ -n "$(said_in second)" ]
assert "the paused conversation speaks again" "$?" "resume did not take"

counted
