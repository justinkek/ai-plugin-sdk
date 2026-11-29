#!/usr/bin/env bash

SDK="$(cd "$(dirname "$0")/.." && pwd)"
HERE="$(basename "$0")"

pass=0
fail=0

report() {
  local label="$1" hits="$2"
  if [ -z "$hits" ]; then
    printf "  PASS  %s\n" "$label"
    pass=$((pass + 1))
  else
    printf "  FAIL  %s\n" "$label"
    printf '%s\n' "$hits" | sed 's/^/        /'
    fail=$((fail + 1))
  fi
}

# The sed and grep on a Mac are the BSD ones. They read a pattern the GNU ones
# read, and no more: a GNU-only piece of syntax is not an error there, it
# quietly matches something else, so a check passes while measuring nothing.
# Two of these shipped before anyone ran the suite on a Mac.
#
# Each pattern is held in a variable, so this file does not match its own
# search.
perl_grep='grep[^|]*(--perl-regexp|[[:space:]]-[a-zA-Z]*P[[:space:]])'
gnu_bre='sed[^|]*\\(\?|\+|\|)'
bare_in_place='sed[^|]*-i[[:space:]]+[^.]'

# The SDK's own shell. A plugin's is the plugin's business.
files="$(git -C "$SDK" ls-files '*.sh' 'build' 'tests/run-tests' 'tests/version-changed' \
  'compatibility-page' 'new-plugin' | grep --invert-match '^example/' \
  | grep --invert-match --fixed-strings "$HERE")"

printf "Test group: nothing uses sed or grep in a way only the GNU ones read\n"

# Unquoted on purpose: the list arrives one file to a line.
# shellcheck disable=SC2086
found_in() { (cd "$SDK" && grep --line-number --extended-regexp "$1" $files || true); }

report "no grep asks for Perl patterns, which the BSD grep has not got" "$(found_in "$perl_grep")"
report "no sed uses \\? \\+ or \\|, which the BSD sed reads literally" "$(found_in "$gnu_bre")"
report "no sed edits in place without a backup suffix, which BSD sed demands" "$(found_in "$bare_in_place")"

[ -n "$files" ]
if [ "$?" = "0" ]; then
  printf "  PASS  there were files to search\n"
  pass=$((pass + 1))
else
  printf "  FAIL  there were files to search - the list came out empty\n"
  fail=$((fail + 1))
fi

printf "\nTest group: and the search finds each one when it is there\n"

planted="$(mktemp -d)"
trap 'rm -rf "$planted"' EXIT

plant() {
  local label="$1" pattern="$2" line="$3"
  printf '%s\n' "$line" > "$planted/planted.sh"
  if grep --quiet --line-number --extended-regexp "$pattern" "$planted/planted.sh"; then
    printf "  PASS  a planted %s is found\n" "$label"
    pass=$((pass + 1))
  else
    printf "  FAIL  a planted %s is missed - the search would not catch it coming back\n" "$label"
    fail=$((fail + 1))
  fi
}

plant "Perl pattern" "$perl_grep" 'grep --quiet --perl-regexp "^\t" "$file"'
plant "Perl pattern, short" "$perl_grep" 'grep -qP "^\t" "$file"'
plant "GNU basic expression" "$gnu_bre" 'printf x | sed -e "s/a\?b//"'
plant "in-place edit" "$bare_in_place" 'sed -i "s/a/b/" "$file"'

printf "\n%d passed, %d failed\n" "$pass" "$fail"
[ "$fail" -eq 0 ]
