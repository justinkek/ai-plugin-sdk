#!/usr/bin/env bash

plugin_resume_requested() { [ -f "$PLUGIN_STATE/pause/asked-to-resume" ]; }
