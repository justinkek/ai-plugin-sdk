{{name}} asks for auto mode rules. After the install, run this in a terminal of its own. It shows each rule and why, and asks before it adds it to your Claude Code settings. Without it the plugin works, and auto mode stops where it did before.

    bash "$(ls -t "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/plugins/cache/*/{{name}}/*/set-up.sh | head -n 1)"

(audience: agents) Only a person can answer, so this writes nothing when you run it. Give them the command to run in their own terminal.
