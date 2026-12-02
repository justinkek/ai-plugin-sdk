---
name: pause
description: Stop {{name}} printing anything in this conversation
---

# Pausing {{name}} here

Running this skill is the go-ahead for the one command below, and for nothing
else.

    bash "{{root}}/pause.sh" pause

It takes effect in whichever conversation sends the next message, and it holds
there until that conversation is resumed. Every other conversation, and every
later one, is untouched.

Nothing is uninstalled and no setting changes. What was already printed into
this conversation stays in it; say so.

Tell them `/{{name}}-resume` turns it back on.
