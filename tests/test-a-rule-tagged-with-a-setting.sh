#!/usr/bin/env bash

. "$(dirname "$0")/harness.sh"

printf "Test group: a rule carries the setting that decides whether it is printed\n"

distribution="$(distributions | grep --line-regexp claude || distributions | head -1)"
library="$BUILT/$distribution/hooks/lib/settings.sh"
rules="$WORK/tagged.md"
export "${PREFIX}_HOME=$WORK/tagged-home"

{
  printf '# Rules\n\n'
  printf -- '- An untagged rule is always printed.\n'
  printf -- '- The on one. {a-switch=on}\n'
  printf -- '- The off one. {a-switch=off}\n'
  printf -- '- One of two values. {a-switch=on|maybe}\n'
} > "$rules"

filtered() {
  bash -c '. "$1"; rules_filtered "$2" "${@:3}"' filtered "$library" "$rules" "$@"
}

held="$(filtered a-switch=on)"

printf '%s' "$held" | grep --quiet --fixed-strings 'An untagged rule is always printed.'
assert "an untagged rule stays" "$?" "the filter ate a rule that asked for nothing"

printf '%s' "$held" | grep --quiet --fixed-strings 'The on one.'
assert "a rule whose value is held stays" "$?" "the setting reached nothing"

printf '%s' "$held" | grep --quiet --invert-match --fixed-strings 'The off one.'
assert "and one whose value is not held goes" "$?" "a session is told both of two opposites"

printf '%s' "$held" | grep --quiet --fixed-strings 'One of two values.'
assert "a rule naming several values stays on any of them" "$?" "the list of values is read as one word"

printf '%s' "$held" | grep --quiet --invert-match --fixed-strings 'a-switch='
assert "no tag reaches the reader" "$?" "the plumbing is printed with the rules"

printf "\nTest group: a value given by the caller outranks the setting\n"

other="$(filtered a-switch=off)"

printf '%s' "$other" | grep --quiet --fixed-strings 'The off one.'
assert "the caller's value decides" "$?" "it read the setting instead"

printf '%s' "$other" | grep --quiet --invert-match --fixed-strings 'The on one.'
assert "and the other one goes" "$?" "both were kept"

printf "\nTest group: a rule under a dropped one goes with it\n"

{
  printf -- '- A dropped rule. {a-switch=off}\n'
  printf '\n'
  printf '  Its indented body.\n'
  printf '\n'
  printf -- '- A rule after it.\n'
} > "$rules"

trailing="$(filtered a-switch=on)"

printf '%s' "$trailing" | grep --quiet --invert-match --fixed-strings 'Its indented body.'
assert "what is indented under it goes too" "$?" "a body is left with nothing above it"

printf '%s' "$trailing" | grep --quiet --fixed-strings 'A rule after it.'
assert "and the next rule stays" "$?" "the drop ran past the rule it was dropping"

counted
