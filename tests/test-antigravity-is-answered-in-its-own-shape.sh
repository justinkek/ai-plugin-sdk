#!/usr/bin/env bash

# Antigravity sends a camelCase payload and reads answers of its own, so every
# hook runs through the adapter the build carries. Each script below is a stub
# in place of the plugin's own, run by the adapter the way hooks.json runs it,
# with the payload Antigravity's hooks page shows.

. "$(dirname "$0")/harness.sh"

printf "Test group: hooks.json is in the shape Antigravity reads\n"

BUILT_HERE="$BUILT/antigravity"
if [ ! -f "$BUILT_HERE/hooks.json" ]; then
  printf "  SKIP  this plugin has no Antigravity install\n"
  counted
  exit $?
fi

registered="$BUILT_HERE/hooks.json"

[ "$(jq --raw-output 'keys | join(" ")' "$registered")" = "$NAME" ]
assert "it holds one hook, named for the plugin" "$?" "got $(jq --compact-output keys "$registered")"

strays="$(jq --raw-output '.[] | keys[]
  | select(IN("SessionStart", "PreToolUse", "PostToolUse", "PreInvocation", "PostInvocation", "Stop") | not)' "$registered")"
[ -z "$strays" ]
assert "every event is one Antigravity fires" "$?" "it names $strays"

jq --exit-status '[.[] | (.PreToolUse // [], .PostToolUse // [])[] | has("matcher") and has("hooks")] | all' \
  "$registered" >/dev/null
assert "a tool event keeps its matcher and its hooks" "$?" "Antigravity reads a tool event in groups"

jq --exit-status '[.[] | (.SessionStart // [], .PreInvocation // [], .Stop // [])[] | has("command")] | all' \
  "$registered" >/dev/null
assert "any other event is a list of commands" "$?" "Antigravity reads those flat"

while read -r command; do
  script="$(printf '%s' "$command" | sed -n 's/^bash "\.\/antigravity-hook\.sh" [A-Za-z]* "\([^"]*\)"$/\1/p')"
  [ -n "$script" ] && [ -f "$BUILT_HERE/hooks/$script" ]
  assert "${script:-$command} runs through the adapter, from the plugin's own directory" "$?" \
    "Antigravity runs a hook from the folder hooks.json is in, and this names $command"
done < <(jq --raw-output '.[][][] | (.hooks // [.])[] | .command' "$registered")

# A hook the manifest declares under an event Antigravity never fires is not
# shipped here, so there is nothing to register and nothing to check.
for declared in $(jq --raw-output '.hooks[][]' "$DECLARED"); do
  [ -f "$BUILT_HERE/hooks/$declared" ] || continue
  jq --exit-status --arg s "$declared" '[.[][][] | (.hooks // [.])[] | .command | contains("\"" + $s + "\"")] | any' \
    "$registered" >/dev/null
  assert "$declared is registered" "$?" "the manifest declares it and Antigravity never runs it"
done

[ -f "$BUILT_HERE/.antigravity-plugin/plugin.json" ]
assert "a manifest Antigravity reads ahead of the SDK's own" "$?" "none at .antigravity-plugin/plugin.json"

stray_fields="$(jq --raw-output 'keys[] | select(IN("name", "displayName", "version", "description",
  "author", "license", "repository", "homepage", "logo", "keywords", "skills", "disabled", "suggestedPrompts") | not)' \
  "$BUILT_HERE/.antigravity-plugin/plugin.json")"
[ -z "$stray_fields" ]
assert "and it holds only fields Antigravity takes" "$?" "it holds $stray_fields"

printf "\nTest group: the adapter answers as Antigravity reads\n"

probe="$WORK/antigravity"
cp -R "$BUILT_HERE" "$probe"
workspace="$WORK/workspace"
mkdir -p "$workspace"
export "${PREFIX}_HOME=$WORK/home"

cat > "$probe/hooks/stub-deny.sh" <<'HOOK'
#!/usr/bin/env bash
payload="$(cat)"
. "$(dirname "$0")/lib/tool.sh"
. "$(dirname "$0")/lib/permission.sh"
while IFS= read -r entry; do
  [ "$(jq --raw-output .kind <<< "$entry")" = bash ] || continue
  command="$(jq --raw-output .command <<< "$entry")"
  hook_permission deny "no $command here"
done < <(tool_entries "$payload")
HOOK

cat > "$probe/hooks/stub-note.sh" <<'HOOK'
#!/usr/bin/env bash
payload="$(cat)"
. "$(dirname "$0")/lib/say.sh"
printf 'noted %s in %s\n' "$(hook_field "$payload" tool_name)" "$PWD" | hook_say "$(hook_event_of "$payload")"
HOOK

cat > "$probe/hooks/stub-count.sh" <<'HOOK'
#!/usr/bin/env bash
payload="$(cat)"
printf 'x' >> "$COUNTED"
printf 'asked %s\n' "$(printf '%s' "$payload" | jq --raw-output .prompt)"
HOOK

cat > "$probe/hooks/stub-block.sh" <<'HOOK'
#!/usr/bin/env bash
cat >/dev/null
printf '{"decision":"block","reason":"not done yet"}\n'
HOOK

common="$(jq --null-input --compact-output --arg w "$workspace" \
  '{conversationId: "c-1", workspacePaths: [$w], transcriptPath: "", modelName: "auto", lastUserInput: "make it so"}')"
called() { jq --compact-output "$2" <<< "$common" | (cd "$probe" && bash ./antigravity-hook.sh "$1" "$3"); }

answer="$(called PreToolUse '. + {toolCall: {name: "run_command", args: {CommandLine: "git push"}}, stepIdx: 1}' stub-deny.sh)"
jq --exit-status '.decision == "deny" and .reason == "no git push here"' <<< "$answer" >/dev/null 2>&1
assert "a deny is Antigravity's deny, with the command the hook read as its reason" "$?" "got '$answer'"

answer="$(called PreToolUse '. + {toolCall: {name: "view_file", args: {AbsolutePath: "/a"}}, stepIdx: 2}' stub-deny.sh)"
jq --exit-status '.decision == "allow"' <<< "$answer" >/dev/null 2>&1
assert "a hook with nothing to say leaves the call to Antigravity" "$?" "got '$answer'"

cat > "$probe/hooks/stub-allow.sh" <<'HOOK'
#!/usr/bin/env bash
payload="$(cat)"
. "$(dirname "$0")/lib/tool.sh"
. "$(dirname "$0")/lib/permission.sh"
while IFS= read -r entry; do
  case "$(jq --raw-output .command <<< "$entry")" in
    "git status") hook_permission allow "git status is read only" ;;
    "rm -rf /") hook_permission deny "not that" ;;
    "make deploy") hook_permission ask "a person decides" ;;
  esac
done < <(tool_entries "$payload")
HOOK

ran() { called PreToolUse ". + {toolCall: {name: \"run_command\", args: {CommandLine: \"$1\"}}, stepIdx: 1}" "$2"; }

answer="$(ran "git status" stub-allow.sh)"
jq --exit-status '.decision == "auto_approve" and .reason == "git status is read only"' <<< "$answer" >/dev/null 2>&1
assert "an allow is Antigravity's auto_approve, so Antigravity does not ask" "$?" "got '$answer'"

answer="$(ran "ls" stub-allow.sh)"
[ "$answer" = '{"decision":"allow"}' ]
assert "a hook that says nothing is plain allow, which leaves the call to Antigravity's own rules" "$?" "got '$answer'"

answer="$(ran "make deploy" stub-allow.sh)"
jq --exit-status '.decision == "ask"' <<< "$answer" >/dev/null 2>&1
assert "an ask is Antigravity's ask" "$?" "got '$answer'"

answer="$(ran "rm -rf /" stub-allow.sh)"
jq --exit-status '.decision == "deny" and .reason == "not that"' <<< "$answer" >/dev/null 2>&1
assert "a deny is still a deny from a hook that allows other calls" "$?" "got '$answer'"

# A script that reads several entries out of one call answers for each of
# them, a line apiece, so one call can be allowed in part and denied in part.
cat > "$probe/hooks/stub-both.sh" <<'HOOK'
#!/usr/bin/env bash
cat >/dev/null
. "$(dirname "$0")/lib/permission.sh"
hook_permission allow "this part is fine"
hook_permission deny "that part is not"
HOOK
answer="$(ran "git status" stub-both.sh)"
jq --exit-status '.decision == "deny" and .reason == "that part is not"' <<< "$answer" >/dev/null 2>&1
assert "and a call allowed in part and denied in part is denied" "$?" "got '$answer'"

cat > "$probe/hooks/stub-odd.sh" <<'HOOK'
#!/usr/bin/env bash
cat >/dev/null
printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"sure"}}\n'
HOOK
answer="$(ran "git status" stub-odd.sh)"
jq --exit-status '.decision == "deny"' <<< "$answer" >/dev/null 2>&1
assert "a decision that is none of the three is a deny, never an auto_approve" "$?" "got '$answer'"

answer="$(called PostToolUse '. + {toolCall: {name: "write_to_file", args: {TargetFile: "/a"}}, stepIdx: 3, error: ""}' stub-note.sh)"
[ "$answer" = "{}" ]
assert "after a tool call it answers with nothing, as Antigravity asks" "$?" "got '$answer'"

export COUNTED="$WORK/counted"
answer="$(called UserPromptSubmit '. + {invocationNum: 0, initialNumSteps: 4}' stub-count.sh)"
said="$(jq --raw-output '.injectSteps[0].systemMessage.systemMessage' <<< "$answer" 2>/dev/null)"
case "$said" in
  *"noted write_to_file in $workspace"*) true ;;
  *) false ;;
esac
assert "what the tool hook said reaches the next model call, said from the workspace" "$?" "got '$answer'"

case "$said" in
  *"asked make it so"*) true ;;
  *) false ;;
esac
assert "and a prompt hook is handed the prompt" "$?" "got '$answer'"

answer="$(called UserPromptSubmit '. + {invocationNum: 1, initialNumSteps: 4}' stub-count.sh)"
[ "$answer" = "{}" ] && [ "$(cat "$COUNTED")" = "x" ]
assert "the prompt hook runs once for one run of the loop, and the note is said once" "$?" \
  "got '$answer', and it ran $(wc -c < "$COUNTED" | tr -d ' ') times"

called UserPromptSubmit '. + {invocationNum: 0, initialNumSteps: 9}' stub-count.sh >/dev/null
[ "$(cat "$COUNTED")" = "xx" ]
assert "and again for the next prompt" "$?" "it ran $(wc -c < "$COUNTED" | tr -d ' ') times"

answer="$(called Stop '. + {executionNum: 1, terminationReason: "model_stop", fullyIdle: true}' stub-block.sh)"
jq --exit-status '.decision == "continue" and .reason == "not done yet"' <<< "$answer" >/dev/null 2>&1
assert "a stop hook that blocks keeps the agent going" "$?" "got '$answer'"

cat > "$probe/hooks/stub-reply.sh" <<'HOOK'
#!/usr/bin/env bash
payload="$(cat)"
. "$(dirname "$0")/lib/reply.sh"
hook_last_reply "$payload" "$(hook_field "$payload" transcript_path)" > "$REPLIED"
hook_field "$payload" stop_hook_active > "$REPLIED.active"
HOOK

# A transcript as Antigravity writes it: one step to a line, the model's answers
# as PLANNER_RESPONSE, the last of them a tool call with no text.
transcript="$WORK/transcript.jsonl"
{
  printf '%s\n' '{"step_index":0,"source":"USER_EXPLICIT","type":"USER_INPUT","content":"make it so"}'
  printf '%s\n' '{"step_index":1,"source":"MODEL","type":"PLANNER_RESPONSE","content":"first answer"}'
  printf '%s\n' '{"step_index":2,"source":"MODEL","type":"PLANNER_RESPONSE","content":"line one\nline two"}'
  printf '%s\n' '{"step_index":3,"source":"MODEL","type":"PLANNER_RESPONSE","content":""}'
  printf '%s\n' '{"step_index":4,"source":"SYSTEM","type":"SYSTEM_MESSAGE","content":"not the reply"}'
} > "$transcript"
export REPLIED="$WORK/replied"
called Stop ". + {executionNum: 1, terminationReason: \"NO_TOOL_CALL\", fullyIdle: true, continuationActive: true,
  transcriptPath: \"$transcript\"}" stub-reply.sh >/dev/null
[ "$(cat "$REPLIED")" = "$(printf 'line one\nline two')" ]
assert "a stop hook reads the reply the turn ended with out of Antigravity's transcript" "$?" "got '$(cat "$REPLIED")'"

[ "$(cat "$REPLIED.active")" = "true" ]
assert "and knows when a stop hook already kept the agent going" "$?" "got '$(cat "$REPLIED.active")'"

if [ -n "$(jq --raw-output '.hooks.SessionStart[0] // empty' "$DECLARED")" ]; then
  first="$(jq --raw-output '.hooks.SessionStart[0]' "$DECLARED")"
  # A plugin can print something on its first run only, so that run is spent
  # before the two that are compared.
  printf '{"hook_event_name":"SessionStart"}' | env "${PREFIX}_PLAIN=1" bash "$probe/hooks/$first" >/dev/null 2>&1
  given="$(printf '{"hook_event_name":"SessionStart"}' | env "${PREFIX}_PLAIN=1" bash "$probe/hooks/$first")"
  answer="$(called SessionStart '.conversationId = "c-2"' "$first")"
  if [ -z "$given" ]; then
    printf "  SKIP  this plugin's session start says nothing on this machine\n"
    counted
    exit $?
  fi

  jq --exit-status --arg given "$given" \
    '.injectSteps[0].systemMessage.systemMessage == $given' <<< "$answer" >/dev/null 2>&1
  assert "what the session start hook prints is a system message at the start" "$?" "got '$answer'"

  answer="$(called UserPromptSubmit '.conversationId = "c-3" | . + {invocationNum: 0, initialNumSteps: 0}' \
    print-session-start-if-missed.sh)"
  jq --exit-status --arg given "$given" '.injectSteps[0].systemMessage.systemMessage | contains($given)' \
    <<< "$answer" >/dev/null 2>&1
  assert "and an Antigravity with no session start is given it on the first prompt" "$?" "got '$answer'"
fi

counted
