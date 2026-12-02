Install a branch or a tag in place of the released version by naming it on the
clone in the install script:

    git clone --depth 1 --branch <branch-or-tag> https://github.com/{{repository}} /opt/{{name}}.new

To go back to the released version, put the line back as it is written above.
A new session rebuilds the container, so nothing is left of the branch once the
script no longer names it.
