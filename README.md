# ai-plugin-sdk

<h2 align="center">write once, plugin anywhere</h2>

(audience: humans)

- Create plugins for Claude, Codex, Pi, etc. from a single source.
- Comes with specific install/update/uninstall/settings instructions for each client, so you can focus on features, not harness infrastructure.

See [supported clients](COMPATIBILITY.md).

## Getting started

1. Clone the SDK and make a plugin with it:

```
git clone https://github.com/justinkek/ai-plugin-sdk
ai-plugin-sdk/new-plugin your-plugin you/your-plugin
```

That writes the manifest, one session start hook and the rule it prints. The
rest of the structure is yours to add as you need it:

```
your-plugin
    ├── plugin.json     name, version, repository, hooks by event, settings and defaults
    ├── hooks/          its own scripts, sourcing lib/ beside them
    ├── rules/          whatever it puts into a session, if anything
    ├── skills/         its own, beside the four the SDK generates
    ├── clients/        a support page per client, and any page it writes itself
    ├── install-page/   the prose around the install table
    ├── distributions/  generated, committed
    └── tests/          its own behaviour only
```

<details>
<summary>Details</summary>

```json
// plugin.json
{
  "name": "example-plugin",
  "version": "0.1.0",
  "description": "What it is for.",
  "repository": "you/example-plugin",
  "ai-plugin-sdk": { "version": "0.6.1" },
  "ships": ["rules"],
  "hooks": {
    "session_start": [{ "script": "say-the-rule.sh", "on": ["startup", "resume"] }],
    "before_tool": [{ "script": "guard.sh", "on": ["bash(git *)", "edit(*.sh)"] }],
    "stop": ["note-a-long-reply.sh"]
  },
  "settings": {
    "LINE_CEILING": {
      "kind": "count",
      "default": "8",
      "says": "the most lines a reply may hold"
    }
  }
}
```

## The manifest

`ai-plugin-sdk.version` is the oldest SDK that can build this plugin. A build
from an older copy stops and says so rather than writing folders by rules it
has not got. Leave it out and any copy builds it. The version that did build
is written at the foot of `INSTALL.md`.

`ships` names the folders an install carries besides the hooks and skills. A
hook reads one through `plugin_folder`, never `$PLUGIN_ROOT/rules`:

```bash
sed "s/{ceiling}/8/" "$(plugin_folder rules)/house.md"
```

A client may read a folder of that name for itself. Antigravity reads every
`.md` under `rules/` as a rule of its own, and `agents/`, `commands/`,
`workflows/`, `sidecars/` and `bin/` each mean something to it too, so its
build writes them as `sdk-rules/`, `sdk-agents/` and so on. Your source keeps
`rules/`, and every other client gets `rules/`.

A plugin is built for every client the SDK knows, minus any it could not reach -
a client running neither hooks nor skills. `skipClients` switches off the ones
you do not support:

```json
"skipClients": ["zcode", "claude-chat"]
```

Each name is a folder in the SDK's `clients/`. A client switched off gets no
page and no distribution folder, and `COMPATIBILITY.md` says Not supported for
it. A distribution whose every client is switched off is not written, and a
name the SDK does not know fails the build. `hooks` is read by every harness:
each one registers those scripts the way it wants to be told. `settings` is read
by the settings library and by the settings skill, so a key you declare is a key
a person is offered.

## Auto mode rules

Claude Code reads auto mode rules only from a person's own settings, a company's
settings, or a file passed at start, so a plugin cannot carry one. It can ask:

```json
"ai-plugin-sdk": { "version": "0.15.8" },
"auto_mode": {
  "allow": [
    {
      "rule": "Pushing to the docs branch of a repository the user keeps notes in",
      "why": "The plugin saves your notes there, and auto mode cannot know that"
    }
  ]
}
```

Only `allow` is taken, and a rule with no `why` fails the build. A plugin with a
rule ships `set-up.sh` in its Claude Code install, and that client's install and
uninstall steps say to run it. `set-up.sh` shows each rule that is not in the
settings yet, with the reason, and adds it to `autoMode.allow` in
`${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json` on a yes. A list it starts
itself begins with `"$defaults"`, which keeps Claude Code's own rules.
`set-up.sh --remove` takes out what it added. Both need a person at a terminal,
and jq. No other client has auto mode rules.

## A plugin in a folder of a repository

`repository` is `owner/repo` for a plugin that is the whole repository. For one
that lives in a folder of a repository that holds more, write it the way npm
does, with the folder in `directory`:

```json
"repository": { "url": "you/monorepo", "directory": "plugins/example" }
```

`url` may also be the full `https://github.com/you/monorepo` address. The build
then names the folder wherever an install needs it:

| Where | What it says |
| --- | --- |
| Claude Code, Codex | `marketplace add you/monorepo` with `--sparse` for the folder |
| ZCode | `you/monorepo/tree/main/plugins/example` |
| Antigravity | the copy of `plugins/example/distributions/antigravity` in the clone |
| Claude Code in the cloud | the clone of the repository, and the install and refresh run from inside the folder |
| the new-version notice | reads `version` from `plugins/example/plugin.json` on `main`, where a plugin at the root of its repository reads `package.json` |

Two things the build cannot do for you. Claude Code and Codex read a catalog at
the root of the repository they are told to add, so the monorepo carries one
that lists this plugin; the one the build writes sits in the plugin's folder.
Pi installs only a whole repository, so its page still names the repository.
A plugin at the root of its repository builds exactly as before.

## Naming hooks

`hooks` names each script under an event, by the same name on every client:
`session_start`, `prompt`, `before_tool`, `after_tool`, `permission_request`,
`stop`, `compact`, `after_compact`, `session_end`, `subagent_start`,
`subagent_stop` and `interrupt`. The build writes each client's own name for
it. A client's own event name, such as `SessionStart`, is refused, and the
build says which common name to use.

A script can be a name, or an object with an `on` list of what it runs for. On
`before_tool`, `after_tool` and `permission_request` the list names tool calls
by kind, each with an optional pattern in brackets. On every other event it
names the event's own values, such as `startup` and `resume`.

| Kind | The pattern matches |
| --- | --- |
| `bash`, `powershell` | the command, each subcommand on its own, as Claude Code matches `Bash(git *)` |
| `read`, `write`, `edit`, `multi_edit`, `notebook_edit`, `delete`, `move` | the file |
| `grep`, `glob`, `list` | the search pattern |
| `web_fetch`, `web_search` | the URL, or the query |
| `agent` | the prompt |
| `agent_report` | the report a subagent hands back |
| `mcp` | the tool's name |

Each client's tool names for each kind are in `builder/tools/`. Where a client
filters on the tool input, the pattern becomes its own filter; where it does
not, the hook is called for every call of that kind, and `tool_entries` hands
it only the ones its `on` list asked for:

```bash
payload="$(cat)"
. "$(dirname "$0")/lib/tool.sh"
. "$(dirname "$0")/lib/permission.sh"
while IFS= read -r entry; do
  file="$(jq --raw-output .file <<< "$entry")"
  added="$(jq --raw-output .added <<< "$entry")"
  # ...decide, then refuse with: hook_permission deny "why"
done < <(tool_entries "$payload")
```

Every entry has the same fields on every client: `kind`, `tool`, `file`,
`command`, `added`, `removed`, `pattern`, `url`, `query` and `prompt`. One call
can be several entries: a Codex patch that adds one file and changes another
is two.

A setting has a `kind`: `count`, `switch`, `choice` (with `values`), `text`, or
`list`. A value the kind does not take is refused and the default stands,
because a hook that reads a value it has no rule for is worse than one reading
the default. `{state}` and `{home}` in a default are filled in at run time.

A setting is read from the environment first, then from the person's local file
for the project, `.<name>/settings.local.json`, then from the project's own
`.<name>/settings.json`, then from the person's `~/.<name>/settings.json`, then
the default. Each file is one JSON object whose keys are the setting names
without the prefix. The project's files are the nearest at or above the
directory the hook runs in, and a hook that has a payload can name that
directory outright:

```bash
settings_from_project "$(hook_field "$payload" cwd)"
```

A `list` declares its items as its default, and no layer replaces it. Each
layer names items in a JSON object, `false` to take one off and anything else
to turn one on, and the last layer to name an item decides it. The build adds
a `<KEY>_SHIPPED` switch beside every list, which `off` leaves the shipped
items out of. `setting_list` hands a hook the items one to a line, and
`setting_value` hands them space separated.

```json
"PLAIN_WORDS": { "kind": "list", "default": ["utilise", "leverage"], "says": "..." }
```

```bash
export EXAMPLE_PLUGIN_PLAIN_WORDS='{"leverage": false, "synergy": true}'
```

Before 0.8.0 the SDK wrote `~/.<name>/settings` as `KEY = value` lines, which
nothing reads now. Call `settings_converted` from the plugin's
`hooks/migrations.sh` to turn it into `settings.json` once; a list in it comes
across as its items turned on with the shipped ones left out, as the old value
replaced them.

## What a hook can read

Every hook script gets `hooks/lib/` beside it. Source the subject you need:

| Source this         | What it gives                                                                 |
| ------------------- | ----------------------------------------------------------------------------- |
| `lib/payload.sh`    | `hook_field`, which reads a key in either spelling, whichever harness sent it |
| `lib/say.sh`        | `hook_say` and `hook_say_aloud`, the one answer shape every client reads      |
| `lib/reply.sh`      | `hook_last_reply`, out of the payload or out of a transcript                  |
| `lib/notes.sh`      | `stop_note_record` and `stop_note_take`, in a directory this plugin owns      |
| `lib/settings.sh`   | `setting_value`, `setting_list`, `setting_on`, `setting_is_set`, `settings_from_project`, `settings_converted` |
| `lib/state.sh`      | `installed_version`, `apply_migrations`, `plugin_mark`                        |
| `lib/permission.sh` | `hook_permission`, a deny, ask or allow on the tool call a hook was handed    |
| `lib/tool.sh`       | `tool_entries`, the tool call a hook was handed, the same on every client     |

Each of those is a directory beside it with one function to a file, so
`setting_value` is in `lib/settings/setting_value.sh`. A subject sources what it
needs, so sourcing `notes.sh` gets you `settings.sh` and `state.sh` as well.

## When two plugins disagree

A hook on a tool call answers deny, ask or allow, and every plugin installed
answers the same call. A deny outranks an ask, and an ask outranks an allow, so
a plugin that allows a call never lets it past another plugin refusing it.
Claude Code and Codex merge the answers that way themselves. On Pi the SDK runs
the hooks, and `strongest_permission` in `lib/permission.sh` is the merge.

## Which clients it knows

| Client                       | Harness             |
| ---------------------------- | ------------------- |
| Claude Code, on your machine | `claude`            |
| ZCode                        | `claude`            |
| Claude Chat                  | `claude`            |
| Claude Cowork                | `claude`            |
| Claude Code, in the cloud    | `claude-code-cloud` |
| Codex                        | `codex`             |
| Pi                           | `pi`                |
| Antigravity                  | `antigravity`       |

Pi installs a plugin from its repository and loads only what the plugin's own
`package.json` names under `pi`. The build cannot write that file, so name both
parts it writes for Pi:

```json
"pi": {
  "extensions": ["./distributions/pi/src/index.ts"],
  "skills": ["./distributions/pi/skills"]
}
```

Antigravity reads neither Claude's payload nor its answers, so its
`hooks.json` runs every script through `antigravity-hook.sh`, which the build
puts beside it. That script hands the hook the payload every other client
sends and turns what it answers into Antigravity's own: a system message at
the start of a session and before a model call, a decision on a tool call.
A hook that allows a tool call is Antigravity's `auto_approve`, so
Antigravity runs it without asking, as Claude Code does, unless a rule the
person or their organization set says otherwise. A hook that says nothing is
Antigravity's plain `allow`, which leaves the call to Antigravity's own rules.
Gemini CLI reads extensions in a format of its own, and nothing is built for
it.

A page any of them ships is the SDK's. Put a file of the same name under your
plugin's `clients/<client>/` and yours is used instead.

</details>

2. Build it, whenever the manifest or a hook changes:

```
ai-plugin-sdk/build your-plugin
```

It reads `your-plugin/plugin.json` and writes:

- `your-plugin/distributions/` - one folder per harness, what an install copies
- `your-plugin/INSTALL.md` - how to install it, per client
- `your-plugin/COMPATIBILITY.md` - where it can be installed, and what reaches
  a session there

3. Commit all three. An install fetches files from your repository, so what is
   committed is what a person gets. `new-plugin` writes a `.gitattributes`
   marking them `linguist-generated`, so GitHub folds their diff in a pull
   request; a plugin started by hand can copy it:

   ```
   distributions/** linguist-generated=true
   INSTALL.md linguist-generated=true
   COMPATIBILITY.md linguist-generated=true
   ```

4. On every pull request, check the version moved where it has to:

   ```
   ai-plugin-sdk/version-changed your-plugin origin/main
   ```

   It asks for a new version when the change reaches `distributions/`, the
   marketplace manifests, `plugin.json` or `package.json`, and for none when it
   touches only the README, the tests or CI. `new-plugin` writes a CI workflow
   that runs it, and the SDK's tests, on every pull request.

## Plugins built with `ai-plugin-sdk`

- [unsolicited-text](https://github.com/justinkek/unsolicited-text)

## Tests

    tests/run-tests [plugin-directory]

With no directory it runs against `example/`, the plugin in this repository.
Point it at your own and the same tests run against that.
