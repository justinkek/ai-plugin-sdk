#!/usr/bin/env bash

. "$(dirname "$0")/harness.sh"

# A plugin declares the auto mode rules it wants, and a person adds them by
# running set-up.sh in a terminal. This test builds a copy of the example that
# declares two, and answers the script through a pseudo-terminal.

rule='Pushing to the notes branch of a repository the user keeps notes in, when the plugin saved a note there'
why='The plugin saves your notes there, and auto mode cannot know that'
second='Reading the notes folder'

declared() {
  local made="$1" auto_mode="$2"
  rm -rf "$made"
  mkdir -p "$made"
  cp -R "$SDK/example/." "$made/"
  rm -rf "$made/distributions"
  jq --tab --argjson a "$auto_mode" '.auto_mode = $a' "$SDK/example/plugin.json" > "$made/plugin.json"
}

printf "Test group: the build reads auto_mode\n"

two="$(jq --null-input --arg r "$rule" --arg w "$why" --arg s "$second" \
  '{allow: [{rule: $r, why: $w}, {rule: $s, why: $w}]}')"
declared "$WORK/asks" "$two"
"$SDK/build" "$WORK/asks" >/dev/null
assert "a plugin with rules builds" "$?" "the build refused two rules with reasons"
made="$WORK/asks/distributions/claude"

[ -f "$made/set-up.sh" ]
assert "and its Claude install carries set-up.sh" "$?" "there is nothing for a person to run"

page="$made/clients/claude-code-local.md"
grep -q 'set-up.sh | head -n 1)"$' "$page" && grep -q -e 'set-up.sh | head -n 1)" --remove$' "$page"
assert "its Claude Code page has both steps" "$?" "$(grep 'set-up' "$page")"

[ "$(grep -n -e '--remove' "$page" | cut -d: -f1)" -lt "$(grep -n 'claude plugin uninstall' "$page" | cut -d: -f1)" ]
assert "and takes the rules out before the plugin is removed" "$?" "the script is gone by then"

grep -q 'set-up.sh' "$made/skills/uninstall/SKILL.md"
assert "the uninstall skill carries the removal step" "$?" "an agent would leave the rules behind"

others="$(grep -rl 'set-up\.sh' "$WORK/asks/distributions" | grep -v '/distributions/claude/' || true)"
[ -z "$others" ] && ! grep -q 'set-up\.sh' "$made/clients/zcode.md"
assert "no other client's page or folder names it" "$?" "$others"

[ ! -e "$BUILT/claude/set-up.sh" ] || jq --exit-status 'has("auto_mode")' "$MANIFEST" >/dev/null
assert "a plugin that declares nothing has no set-up.sh" "$?" "an install carries a script with nothing to do"

jq --exit-status 'has("auto_mode")' "$MANIFEST" >/dev/null || ! grep -rq 'set-up\.sh' "$BUILT" "$INSTALL"
assert "and no page that names it" "$?" "$(grep -rl 'set-up\.sh' "$BUILT")"

for bad in '{"allow": [{"rule": "x"}]}' '{"allow": [{"rule": "x", "why": " "}]}' \
  '{"allow": [{"rule": "x\ny", "why": "z"}]}' '{"deny": []}' '{"allow": ["x"]}' '[]'; do
  declared "$WORK/bad" "$bad"
  ! "$SDK/build" "$WORK/bad" >/dev/null 2>&1
  assert "auto_mode $bad fails the build" "$?" "a person would be asked about half a rule"
done

if ! command -v python3 >/dev/null 2>&1; then
  printf "  SKIP  python3 is not installed here, so set-up.sh was not run\n"
  counted
  exit
fi

# Runs a command on a pseudo-terminal, typing one answer at each question, and
# prints what the terminal showed. Its status is the command's.
cat > "$WORK/terminal.py" <<'PY'
import os, pty, sys

answers = sys.argv[1].split(",")
pid, terminal = pty.fork()
if pid == 0:
    os.execvp(sys.argv[2], sys.argv[2:])
shown, answered = b"", 0
while True:
    try:
        chunk = os.read(terminal, 4096)
    except OSError:
        break
    if not chunk:
        break
    shown += chunk
    while shown.count(b"[y/N]") > answered:
        answer = answers[answered] if answered < len(answers) else "n"
        os.write(terminal, (answer + "\n").encode())
        answered += 1
sys.stdout.write(shown.decode().replace("\r", ""))
sys.exit(os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]))
PY

home="$WORK/home"
settings="$home/.claude/settings.json"
asked() {
  env -u CLAUDE_CONFIG_DIR -u EXAMPLE_PLUGIN_HOME HOME="$home" \
    python3 "$WORK/terminal.py" "$1" bash "$made/set-up.sh" ${2+"$2"}
}
fresh() {
  rm -rf "$home"
  mkdir -p "$home/.claude"
  [ -z "${1-}" ] || printf '%s\n' "$1" > "$settings"
}
holds() { jq --exit-status --arg r "$rule" --arg s "$second" "$1" "$settings" >/dev/null 2>&1; }
same() { [ "$(cat "$settings")" = "$1" ]; }

printf "\nTest group: yes adds the rule and keeps what was there\n"

before='{"model": "opus", "permissions": {"allow": ["Bash(ls)"]}, "autoMode": {"environment": ["a"]}}'
fresh "$before"
said="$(asked y,n)"
assert "the run succeeds" "$?" "$said"
printf '%s' "$said" | grep -q 'asks to add 1 auto mode rule to ~/.claude/settings.json'
assert "it names the settings file" "$?" "$said"
printf '%s' "$said" | sed -n '/^  allow /,/^  why /p' | sed '$d' | cut -c11- | tr '\n' ' ' \
  | grep -q --fixed-strings "$rule "
assert "it shows the rule in full" "$?" "$said"
printf '%s' "$said" | grep -q --fixed-strings "  why     $why"
assert "and why" "$?" "$said"
holds '.autoMode.allow == ["$defaults", $r] and .autoMode.environment == ["a"]
  and .model == "opus" and .permissions.allow == ["Bash(ls)"]'
assert "the yes is written, the no is not, and the rest stays" "$?" "$(cat "$settings")"

said="$(asked y)"
[ "$(printf '%s' "$said" | grep -c 'Add it?')" = "1" ] && holds '.autoMode.allow == ["$defaults", $r, $s]'
assert "a second run asks only about the rule that is not there" "$?" "$said"

written="$(cat "$settings")"
said="$(asked y)"
! printf '%s' "$said" | grep -q 'Add it?' && same "$written"
assert "a third asks nothing and adds nothing" "$?" "$said"

asked "" --remove >/dev/null
holds '. == {model: "opus", permissions: {allow: ["Bash(ls)"]}, autoMode: {environment: ["a"]}}'
assert "--remove leaves the settings as they were" "$?" "$(cat "$settings")"

printf "\nTest group: no, and no terminal, change nothing\n"

fresh "$before"
asked n,"" >/dev/null
same "$before"
assert "no and an empty answer write nothing" "$?" "$(cat "$settings")"

said="$(printf 'y\ny\n' | env HOME="$home" bash "$made/set-up.sh" 2>&1)"
[ "$?" = "1" ] && same "$before" && printf '%s' "$said" | grep -q 'in a terminal'
assert "answers piped in write nothing and say to use a terminal" "$?" "$said"

fresh
printf 'y\n' | env HOME="$home" bash "$made/set-up.sh" >/dev/null 2>&1
[ ! -e "$settings" ]
assert "and make no settings file" "$?" "a file appeared"

printf "\nTest group: only what it added is taken out\n"

fresh "$(jq --null-input --arg s "$second" '{autoMode: {allow: ["mine", $s]}}')"
asked y >/dev/null
holds '.autoMode.allow == ["mine", $s, $r]'
assert "a list a person wrote is not given \$defaults" "$?" "$(cat "$settings")"
asked "" --remove >/dev/null
holds '.autoMode.allow == ["mine", $s]'
assert "--remove keeps the rules a person wrote, one the plugin asks for among them" "$?" "$(cat "$settings")"

fresh '{"autoMode": {"allow": ["$defaults"]}}'
asked y,y >/dev/null
asked "" --remove >/dev/null
holds '.autoMode.allow == ["$defaults"]'
assert "a list of \$defaults a person wrote stays" "$?" "$(cat "$settings")"

fresh
asked y,y >/dev/null
holds '.autoMode.allow == ["$defaults", $r, $s]'
assert "with no settings file, one is made" "$?" "$(cat "$settings" 2>/dev/null)"
asked "" --remove >/dev/null
holds '. == {}'
assert "and emptied again" "$?" "$(cat "$settings")"

printf "\nTest group: a settings file that is a link, or not JSON\n"

fresh
mkdir -p "$home/kept"
printf '{\n\t"model": "opus"\n}\n' > "$home/kept/settings.json"
chmod 640 "$home/kept/settings.json"
ln -s ../kept/settings.json "$settings"
asked y,y >/dev/null
[ -L "$settings" ] && jq --exit-status '.autoMode.allow | length == 3' "$home/kept/settings.json" >/dev/null
assert "the link stays and the file behind it is written" "$?" "$(ls -l "$settings")"
[ -n "$(find "$home/kept/settings.json" -perm 640)" ] && grep -q "^$(printf '\t')\"model\"" "$home/kept/settings.json"
assert "with its mode and its tabs" "$?" "$(ls -l "$home/kept/settings.json")"
[ "$(ls -A "$home/kept")" = "settings.json" ]
assert "and nothing left beside it" "$?" "$(ls -A "$home/kept")"

for broken in '{"model": ' '' '[]' '{"autoMode": {"allow": "x"}}'; do
  fresh
  printf '%s' "$broken" > "$settings"
  ! asked y,y >/dev/null && same "$broken"
  assert "'$broken' is left alone" "$?" "$(cat "$settings")"
done

fresh "$before"
mkdir -p "$home/.example-plugin"
: > "$home/.example-plugin/state"
! asked y >/dev/null 2>&1 && same "$before"
assert "no rule is added that could not be noted" "$?" "$(cat "$settings")"

counted
