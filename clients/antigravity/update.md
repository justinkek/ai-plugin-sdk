    git clone --depth 1 https://github.com/{{repository}} "${TMPDIR:-/tmp}/{{name}}-install"
    mv "${TMPDIR:-/tmp}/{{name}}-install/{{subpath}}distributions/antigravity" "${TMPDIR:-/tmp}/{{name}}-install/{{name}}"
    agy plugin uninstall {{name}}
    agy plugin install "${TMPDIR:-/tmp}/{{name}}-install/{{name}}"
    rm -rf "${TMPDIR:-/tmp}/{{name}}-install"

Antigravity has no update command, so an update is the old copy taken away and
the new one put in its place. Without the `agy` command, replace the folder by
hand instead of the two `agy` lines:

    rm -rf ~/.gemini/config/plugins/{{name}}
    cp -R "${TMPDIR:-/tmp}/{{name}}-install/{{name}}" ~/.gemini/config/plugins/

Antigravity keeps whether a plugin is turned on in its own `config.json`, and
your settings are in `{{home}}`, so the update touches neither. Start a new
conversation to be given the new copy.
