#!/usr/bin/env bash

plugin_pause_requested() { [ -f "$PLUGIN_STATE/pause/asked-to-pause" ]; }
