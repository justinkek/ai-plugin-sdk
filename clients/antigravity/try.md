Install a branch or a tag in place of the released version by naming it on the
clone, and otherwise following the install steps above:

    git clone --depth 1 --branch <branch-or-tag> https://github.com/{{repository}} "${TMPDIR:-/tmp}/{{name}}-install"

To go back to the released version, run the install steps as they are written.
Your settings live in `{{home}}` and neither the install nor the update touches
them.
