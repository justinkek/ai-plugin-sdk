Before the plugin is removed, take out the auto mode rules it added. Run this in a terminal of its own:

    bash "$(ls -t "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/plugins/cache/*/{{name}}/*/set-up.sh | head -n 1)" --remove

A rule that is still in your settings file after the plugin is gone is yours to delete from it.

(audience: agents) This writes nothing when you run it. Ask the person to run it in their own terminal, and wait until they say it is done before you remove anything.
