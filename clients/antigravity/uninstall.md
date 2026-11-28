    agy plugin uninstall {{name}}
    rm -rf {{home}}

Without the `agy` command, remove the folder instead of the first line:

    rm -rf ~/.gemini/config/plugins/{{name}}

The last line takes the settings and the state with it, so nothing is left.
