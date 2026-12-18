    git clone --depth 1 https://github.com/{{repository}} "${TMPDIR:-/tmp}/{{name}}-install"
    mv "${TMPDIR:-/tmp}/{{name}}-install/{{subpath}}distributions/antigravity" "${TMPDIR:-/tmp}/{{name}}-install/{{name}}"
    agy plugin install "${TMPDIR:-/tmp}/{{name}}-install/{{name}}"
    rm -rf "${TMPDIR:-/tmp}/{{name}}-install"

Install the folder, not the repository: `agy plugin install
https://github.com/{{repository}}` would read the manifest at the top of the
repository, which is the SDK's and not one Antigravity reads.

Without the `agy` command, copy the folder to where Antigravity looks for
plugins of yours instead of the `agy` line:

    mkdir -p ~/.gemini/config/plugins
    cp -R "${TMPDIR:-/tmp}/{{name}}-install/{{name}}" ~/.gemini/config/plugins/

The folder is renamed for the plugin, so the installed copy is called {{name}}
whether Antigravity names it after its folder or its manifest. Then start a new
conversation. In the command line, `/hooks` lists the {{hooks}} commands the
plugin registers.

The hooks need `jq`. Without it every hook answers that it has nothing to say,
so the skills are all that reaches a session.
