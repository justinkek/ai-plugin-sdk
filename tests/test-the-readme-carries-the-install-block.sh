#!/usr/bin/env bash

. "$(dirname "$0")/harness.sh"

printf "Test group: the build writes the install block between its markers\n"

opens="<!-- ai-plugin-sdk install -->"
closes="<!-- ai-plugin-sdk install end -->"
readme="$WORK/readme-plugin/README.md"

mkdir -p "$WORK/readme-plugin"
cp -R "$PLUGIN"/. "$WORK/readme-plugin/"

{
  printf '# Something of my own\n\n'
  printf 'A line the build must not touch.\n\n'
  printf '## 7. Install\n\n'
  printf '%s\n' "$opens"
  printf '%s\n' "$closes"
  printf '\n## After it\n\nAnother line the build must not touch.\n'
} > "$readme"

"$SDK/build" "$WORK/readme-plugin" >/dev/null
assert "the build runs" "$?" "nothing wrote the block"

grep --quiet --fixed-strings 'Copy/paste into your CLI prompt' "$readme"
assert "the block is there" "$?" "a reader has nothing to copy"

grep --quiet --fixed-strings "https://github.com/$(jq --raw-output '.repository' "$MANIFEST")" "$readme"
assert "naming this repository" "$?" "it names another repository, or none"

grep --quiet --fixed-strings 'A line the build must not touch.' "$readme"
assert "what came before the markers stays" "$?" "the build overwrote the README"

grep --quiet --fixed-strings 'Another line the build must not touch.' "$readme"
assert "and so does what came after" "$?" "the build ate the rest of the README"

grep --quiet --fixed-strings '## 7. Install' "$readme"
assert "the heading is the plugin's own" "$?" "the build wrote a heading over it"

before="$(wc -c < "$readme")"
"$SDK/build" "$WORK/readme-plugin" >/dev/null
[ "$(wc -c < "$readme")" = "$before" ]
assert "a second build writes the same file" "$?" "the block stacks up on every build"

printf "\nTest group: a README without the markers is left alone\n"

printf '# No markers here\n' > "$readme"
"$SDK/build" "$WORK/readme-plugin" >/dev/null
[ "$(cat "$readme")" = "# No markers here" ]
assert "nothing is added to it" "$?" "the build wrote into a README that did not ask"

counted
