#!/usr/bin/env bash

# Everything set here is read by the test files that source it, so nothing in
# this file can be seen being used from inside it.
# shellcheck disable=SC2034

# What every test needs: the SDK, a plugin to build, and that plugin built.
# A test takes the plugin directory as its first argument, so the same tests
# run against any plugin; with none, they run against the example.

# A test makes scratch repositories, and git would read the machine's own
# config in them: a global hooks directory, a commit template, a signing key.
# Then a test says more about the machine than about the SDK. These three make
# git read nothing but what a test sets itself.
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_SYSTEM=/dev/null
export GIT_CONFIG_NOSYSTEM=1

SDK="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN="$(cd "${1:-$SDK/example}" && pwd)"
MANIFEST="$PLUGIN/plugin.json"

NAME="$(jq --raw-output '.name' "$MANIFEST")"
VERSION="$(jq --raw-output '.version' "$MANIFEST")"
PREFIX="$(printf '%s' "$NAME" | tr '[:lower:]-' '[:upper:]_')"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# The hooks the manifest declares, read the way the build reads them: each
# event under the name a registration carries, holding script names. A plugin
# names events by their common names and can name hooks as objects with an
# `on` list; this is the one shape every test reads.
DECLARED="$WORK/declared.json"
jq --slurpfile events "$SDK/builder/events.json" '
  .hooks = ((.hooks // {}) | with_entries(
    .key |= $events[0].events[.]
    | .value |= map(if type == "object" then .script else . end)))
' "$MANIFEST" > "$DECLARED"

# One build serves every test in a run: run-tests makes it once and puts its
# directory in AI_PLUGIN_SDK_TEST_BUILD, so the tests read one set of folders
# rather than each making its own. A test run on its own is given no such
# directory and builds into the one it throws away at the end.
OUT="${AI_PLUGIN_SDK_TEST_BUILD:-$WORK}"
BUILT="$OUT/distributions"
INSTALL="$OUT/INSTALL.md"
[ -d "$BUILT" ] || "$SDK/build" "$PLUGIN" "$BUILT" "$INSTALL" >/dev/null

pass=0
fail=0

assert() {
  local label="$1" outcome="$2" detail="$3"
  if [ "$outcome" = "0" ]; then
    printf "  PASS  %s\n" "$label"
    pass=$((pass + 1))
  else
    printf "  FAIL  %s — %s\n" "$label" "$detail"
    fail=$((fail + 1))
  fi
}

counted() {
  printf "\n%d passed, %d failed\n" "$pass" "$fail"
  [ "$fail" -eq 0 ]
}

# Every distribution the build wrote for this plugin.
distributions() { for folder in "$BUILT"/*/; do basename "$folder"; done; }

# Every command a harness registers, as the path it runs.
commands_of() {
  jq --raw-output '.hooks | to_entries[] | .value[] | .hooks[] | .command' "$1" \
    | sed -e 's/^bash "//' -e 's/"$//'
}
