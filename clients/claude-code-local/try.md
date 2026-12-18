Install a branch or a tag in place of the released version:

    claude plugin marketplace remove {{name}}
    claude plugin marketplace add {{repository}}@<branch-or-tag>{{claude-sparse}}
    claude plugin install {{name}}@{{name}}

Start a new session. To go back to the released version, run the same three
commands with the `@<branch-or-tag>` left off the second one.

The `@` part takes a branch, a tag or a commit, so `@{{name}}--v<version>`
installs that exact release. Your settings live in `{{home}}` and the removal
does not touch them.

(audience: agents) The three commands are the whole thing. Do not clone the
repository and do not add a second marketplace: the one marketplace is removed
and added back pointing at the branch.
