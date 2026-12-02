---
name: resume
description: Let {{name}} print again in this conversation
---

# Resuming {{name}} here

Running this skill is the go-ahead for the one command below, and for nothing
else.

    bash "{{root}}/pause.sh" resume

It takes effect in whichever conversation sends the next message. A
conversation that was never paused is unchanged.

The session start print does not come back by itself. Ask for the reload skill
to be given it again.
