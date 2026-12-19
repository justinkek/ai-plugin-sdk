#!/usr/bin/env bash

. "$(dirname "$0")/harness.sh"

# The wc on a Mac pads its count with spaces: "       1" where Linux prints
# "1". The build compared the number of clients an install serves with "1" as
# text, so on a Mac every install that serves one client was written as if it
# served several, with a heading per client, and the committed files differed
# from the ones a Linux build writes.
#
# This runs the build with a wc that pads its count standing in for wc, and
# compares what it writes with what the machine's own wc writes.

padded="$WORK/padded-bin"
mkdir -p "$padded"
real="$(command -v wc)"
{
  printf '#!/usr/bin/env bash\n'
  printf 'counted="$(%s "$@")" || exit\n' "$real"
  printf 'printf "       %%s\\n" "${counted#"${counted%%%%[! ]*}"}"\n'
} > "$padded/wc"
chmod +x "$padded/wc"

printf "Test group: a wc that pads its count builds the same files\n"

[ "$(printf 'a\n' | PATH="$padded:$PATH" wc -l)" = "       1" ]
assert "the stand-in pads its count" "$?" "this test would pass on the bug it is here for"

one="$WORK/padded-plugin"
two="$WORK/plain-plugin"
mkdir -p "$one" "$two"
cp -R "$PLUGIN"/. "$one/"
cp -R "$PLUGIN"/. "$two/"

PATH="$padded:$PATH" "$SDK/build" "$one" >/dev/null 2>&1
assert "the build finishes under the padded wc" "$?" "it stopped"

"$SDK/build" "$two" >/dev/null 2>&1
assert "and under the machine's own" "$?" "it stopped"

differing="$(diff -r "$one/distributions" "$two/distributions" 2>&1 | head -5)"
[ -z "$differing" ]
assert "both write the same distributions" "$?" "$differing"

counted
