#!/usr/bin/env bash

. "$(dirname "$0")/harness.sh"

# new-plugin lays down a plugin. What it lays down has to build, and the built
# hook has to speak, or an author's first run of the build fails on something
# the SDK wrote for them.
printf "Test group: what new-plugin writes is a plugin the build builds\n"

made="$WORK/made"

"$SDK/new-plugin" "$made/first-plugin" someone/first-plugin > "$WORK/said"
assert "new-plugin runs" "$?" "an author cannot start: $(cat "$WORK/said")"

for wanted in plugin.json package.json build LICENSE README.md hooks/say-the-rule.sh rules/reply-shape.md; do
  [ -f "$made/first-plugin/$wanted" ]
  assert "it writes $wanted" "$?" "the build would have nothing to read"
done

for generated in 'distributions/**' INSTALL.md COMPATIBILITY.md; do
  grep --quiet --line-regexp --fixed-strings "$generated linguist-generated=true" "$made/first-plugin/.gitattributes"
  assert "it marks $generated as generated" "$?" "a pull request shows every built file as a change to review"
done

jq --exit-status . "$made/first-plugin/plugin.json" >/dev/null
assert "the manifest is readable JSON" "$?" "the build stops on the first line"

[ "$(jq --raw-output '.version' "$made/first-plugin/package.json")" \
  = "$(jq --raw-output '.version' "$made/first-plugin/plugin.json")" ]
assert "package.json names the same version as plugin.json" "$?" \
  "a release is refused for naming two versions"

jq --exit-status '(.pi.extensions | length > 0) and (.pi.skills | length > 0)' \
  "$made/first-plugin/package.json" >/dev/null
assert "and tells Pi where the extension and the skills are" "$?" \
  "a Pi install of a new plugin loads nothing"

jq --exit-status '.author.name | length > 0' "$made/first-plugin/plugin.json" >/dev/null
assert "the manifest names an author" "$?" \
  "every install of it warns that nobody is named"

[ "$(jq --raw-output '.author.name' "$made/first-plugin/package.json")" \
  = "$(jq --raw-output '.author.name' "$made/first-plugin/plugin.json")" ]
assert "and package.json names the same one" "$?" "the two files disagree about who wrote it"

[ "$(jq --raw-output '."ai-plugin-sdk".version' "$made/first-plugin/plugin.json")" \
  = "$(jq --raw-output '.version' "$SDK/package.json")" ]
assert "and names this SDK as the one it needs" "$?" \
  "a new plugin asks for a version that is not the one that wrote it"

AI_PLUGIN_SDK="$SDK" "$made/first-plugin/build" >/dev/null 2>"$WORK/built-said"
assert "its own build wrapper builds it" "$?" "it said: $(cat "$WORK/built-said")"

AI_PLUGIN_SDK="$WORK/nowhere" "$made/first-plugin/build" >/dev/null 2>"$WORK/missing-said"
[ "$?" != "0" ]
assert "and says where to put the SDK when it is not there" "$?" "it failed without saying why"

grep --quiet --fixed-strings 'no ai-plugin-sdk at' "$WORK/missing-said"
assert "naming the path it looked in" "$?" "it said: $(cat "$WORK/missing-said")"

printf "\nTest group: its build wrapper refuses a copy of the SDK it does not ask for\n"

# A copy of the SDK that is the same in everything but the version it names.
other="$WORK/other-sdk"
mkdir -p "$other"
tar --create --file - --exclude .git --directory "$SDK" . | tar --extract --file - --directory "$other"
jq --tab '.version = "99.0.0"' "$SDK/package.json" > "$other/package.json"

before="$(find "$made/first-plugin/distributions" -type f -exec cksum {} + | sort)"

AI_PLUGIN_SDK="$other" "$made/first-plugin/build" >/dev/null 2>"$WORK/other-said"
[ "$?" != "0" ]
assert "a copy at another version stops the build" "$?" "it built, and CI would find the committed files differ"

grep --quiet --fixed-strings "$(jq --raw-output '.version' "$SDK/package.json")" "$WORK/other-said"
assert "and says which version the plugin asks for" "$?" "it said: $(cat "$WORK/other-said")"

grep --quiet --fixed-strings "99.0.0" "$WORK/other-said"
assert "and which one the copy is" "$?" "it said: $(cat "$WORK/other-said")"

[ "$(find "$made/first-plugin/distributions" -type f -exec cksum {} + | sort)" = "$before" ]
assert "and writes nothing" "$?" "the refused build changed the distributions"

printf "\nTest group: the build keeps the wrapper current\n"

printf '#!/usr/bin/env bash\nexec "$AI_PLUGIN_SDK/build" "$(dirname "$0")" "$@"\n' > "$made/first-plugin/build"
AI_PLUGIN_SDK="$SDK" "$made/first-plugin/build" >/dev/null 2>"$WORK/old-said"
assert "an old wrapper still builds" "$?" "it said: $(cat "$WORK/old-said")"

cmp -s "$SDK/builder/build.template" "$made/first-plugin/build"
assert "and the build replaces it with the current one" "$?" "a plugin keeps a wrapper the SDK has since changed"

[ -x "$made/first-plugin/build" ] && [ ! -e "$made/first-plugin/build.new" ]
assert "which can be run, with nothing left beside it" "$?" "the author cannot run it, or has a stray file"

printf "\nTest group: CI reads the SDK version the plugin asks for\n"

workflow="$made/first-plugin/.github/workflows/tests.yml"

grep --quiet --fixed-strings 'jq --raw-output '"'"'."ai-plugin-sdk".version'"'"' plugin.json' "$workflow"
assert "the workflow reads the version from plugin.json" "$?" \
  "CI tests against whatever the SDK happens to be, so an SDK release turns this plugin red"

grep --quiet --fixed-strings -- '--branch "v$asked"' "$workflow"
assert "and clones the tag for it" "$?" "the version it read is not the version it fetches"

printf "\nTest group: and the hook it wrote speaks\n"

distribution="$(for folder in "$made/first-plugin"/distributions/*/; do basename "$folder"; done | head -1)"
[ -n "$distribution" ]
assert "the build wrote a distribution" "$?" "there is nothing to install"

said="$(printf '{"hook_event_name":"SessionStart","session_id":"s1"}' \
  | env FIRST_PLUGIN_HOME="$WORK/made-home" \
    bash "$made/first-plugin/distributions/$distribution/hooks/say-the-rule.sh" 2>/dev/null)"

printf '%s' "$said" | jq --exit-status '.hookSpecificOutput.additionalContext | length > 0' >/dev/null
assert "a session start is given the rule" "$?" "it said '$said'"

printf '%s' "$said" | grep --quiet --fixed-strings 'at most 8 lines'
assert "with the default ceiling written into it" "$?" "the setting reached nothing"

printf '%s' "$said" | grep --quiet --fixed-strings '{ceiling}'
[ "$?" = "1" ]
assert "and nothing left to fill in" "$?" "a reader is shown the placeholder"

printf "\nTest group: it refuses to write over a plugin\n"

"$SDK/new-plugin" "$made/first-plugin" >/dev/null 2>&1
outcome="$?"
[ "$outcome" != "0" ]
assert "a directory that already holds a manifest is refused" "$?" \
  "it overwrote a plugin somebody was working on"

counted
