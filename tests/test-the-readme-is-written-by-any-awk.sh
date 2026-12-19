#!/usr/bin/env bash

. "$(dirname "$0")/harness.sh"

# The awk on a Mac is the BSD one, and it refuses what gawk, mawk and busybox
# all read: a value handed over with -v that holds a newline. The build wrote
# the README's install block that way, so on a Mac it stopped with "awk:
# newline in string", exit 2, and left a README.md.new behind.
#
# This runs the build with the strictest awk the machine has standing in for
# awk, and says which one that was. Where none of them refuses a newline, the
# stand-in refuses it itself, so the rule is held on every machine.

opens="<!-- ai-plugin-sdk install -->"
closes="<!-- ai-plugin-sdk install end -->"
newline='
'

# Whether this awk is the one a Mac ships: it answers -version with a date.
is_bsd() { "$1" -version 2>&1 | grep --quiet --extended-regexp '^awk version [0-9]'; }

# Whether this awk, with these flags, refuses a newline in a -v value.
refuses() { ! "$@" -v "held=one${newline}two" 'BEGIN { exit 0 }' >/dev/null 2>&1; }

real=""
called=""
for candidate in awk original-awk bwk nawk; do
  command -v "$candidate" >/dev/null 2>&1 || continue
  if is_bsd "$candidate"; then real="$candidate"; called="$candidate, the BSD awk a Mac ships"; break; fi
done
if [ -z "$real" ] && command -v gawk >/dev/null 2>&1; then
  real="gawk --posix"; called="gawk --posix"
fi
if [ -z "$real" ]; then
  for candidate in mawk "busybox awk" awk; do
    command -v "${candidate%% *}" >/dev/null 2>&1 || continue
    real="$candidate"; called="$candidate"; break
  done
fi

printf "Test group: the build writes the README under a strict awk\n"

if [ -z "$real" ]; then
  printf "  FAIL  there is an awk to run — none was found on this machine\n"
  fail=$((fail + 1))
  counted
  exit
fi

# Meant to split: the awk and the flag that makes it strict.
# shellcheck disable=SC2086
if refuses $real; then
  printf "  NOTE  awk here is %s\n" "$called"
  printf "        it refuses a newline in a -v value by itself\n"
else
  printf "  NOTE  awk here is %s\n" "$called"
  printf "        it reads a newline in a -v value, and no stricter awk is installed,\n"
  printf "        so the stand-in refuses one on its behalf\n"
fi

# What the build finds first when it asks for awk. It refuses a newline in a
# -v value whatever awk is behind it, then hands everything to that awk.
strict="$WORK/strict-bin"
mkdir -p "$strict"
{
  printf '#!/usr/bin/env bash\n'
  printf 'before=""\n'
  printf 'for argument in "$@"; do\n'
  printf '  value=""\n'
  printf '  case "$before" in -v) value="$argument" ;; esac\n'
  printf '  case "$argument" in -v?*) value="$argument" ;; esac\n'
  printf '  case "$value" in *"\n"*) printf "awk: newline in string\\n" >&2; exit 2 ;; esac\n'
  printf '  before="$argument"\n'
  printf 'done\n'
  printf 'exec %s "$@"\n' "$real"
} > "$strict/awk"
chmod +x "$strict/awk"

PATH="$strict:$PATH" awk -v "held=one${newline}two" 'BEGIN { exit 0 }' >/dev/null 2>&1
[ "$?" != "0" ]
assert "the stand-in refuses a newline in a -v value" "$?" "this test would pass on the bug it is here for"

[ "$(printf 'a b\n' | PATH="$strict:$PATH" awk -v want=2 '{ print $want }')" = "b" ]
assert "and runs everything else" "$?" "the stand-in is broken, so nothing below means anything"

copy="$WORK/strict-plugin"
readme="$copy/README.md"
mkdir -p "$copy"
cp -R "$PLUGIN"/. "$copy/"

marked() {
  printf '# Something of my own\n\n'
  printf 'A line before.\n\n'
  printf '%s\n' "$opens"
  printf '%s\n' "$closes"
  printf '\nA line after.\n'
}
marked > "$readme"

said="$(PATH="$strict:$PATH" "$SDK/build" "$copy" 2>&1 >/dev/null)"
assert "the build finishes" "$?" "$(printf '%s' "$said" | head -3)"

# only what awk says counts: other steps of the build may write to stderr on some machines
! printf '%s\n' "$said" | grep -qi 'awk'
assert "and awk complains of nothing" "$?" "$(printf '%s\n' "$said" | grep -i 'awk' | head -3)"

[ ! -e "$readme.new" ]
assert "no README.md.new is left behind" "$?" "the plugin has a stray file to delete"

grep --quiet --fixed-strings 'Copy/paste into your CLI prompt' "$readme"
assert "the block opens" "$?" "its first line is missing"

grep --quiet --fixed-strings 'hooks and reloads support on each product and surface.' "$readme"
assert "and closes: every line of it arrived" "$?" "its last line is missing"

grep --quiet --fixed-strings 'A line before.' "$readme" \
  && grep --quiet --fixed-strings 'A line after.' "$readme"
assert "what stood around the markers stays" "$?" "the build ate part of the README"

# The awk the machine calls awk has to write the same file, byte for byte.
plain="$WORK/plain-plugin"
mkdir -p "$plain"
cp -R "$PLUGIN"/. "$plain/"
marked > "$plain/README.md"
"$SDK/build" "$plain" >/dev/null 2>&1
cmp -s "$readme" "$plain/README.md"
assert "the machine's own awk writes the same README" "$?" "two awks disagree about the block"

printf "\nTest group: an awk that fails leaves nothing behind\n"

# An awk that writes half of something and then gives up.
broken="$WORK/broken-bin"
mkdir -p "$broken"
printf '#!/usr/bin/env bash\nprintf "half a README\\n"\nexit 2\n' > "$broken/awk"
chmod +x "$broken/awk"

marked > "$readme"
PATH="$broken:$PATH" "$SDK/build" "$copy" >/dev/null 2>&1
[ "$?" != "0" ]
assert "the build says it failed" "$?" "a README nobody wrote is reported as written"

[ ! -e "$readme.new" ]
assert "no README.md.new is left behind" "$?" "the half-written copy is still there"

[ "$(cat "$readme")" = "$(marked)" ]
assert "and the README is the one the plugin had" "$?" "a failed build changed it"

counted
