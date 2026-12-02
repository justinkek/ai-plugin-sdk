#!/usr/bin/env bash

. "$(dirname "$0")/harness.sh"

printf "Test group: the repository carries a catalog a client can read\n"

if [ -d "$BUILT/claude" ]; then
  CATALOG="$PLUGIN/.claude-plugin/marketplace.json"

  [ -f "$CATALOG" ]
  assert "there is a Claude Code catalog" "$?" \
    "'claude plugin marketplace add' finds nothing, so the plugin cannot be installed"

  [ "$(jq --raw-output '.plugins[0].source' "$CATALOG")" = "./distributions/claude" ]
  assert "pointing at the built folder" "$?" \
    "it points somewhere the build does not write"

  [ "$(jq --raw-output '.plugins[0].name' "$CATALOG")" = "$(jq --raw-output '.name' "$MANIFEST")" ]
  assert "under the plugin's own name" "$?" "an install would be called something else"

  jq --exit-status '.owner.name | length > 0' "$CATALOG" >/dev/null
  assert "and naming an owner" "$?" "the catalog is refused for having none"
fi

if [ -d "$BUILT/codex" ]; then
  CODEX="$PLUGIN/.agents/plugins/marketplace.json"

  [ -f "$CODEX" ]
  assert "there is a Codex catalog" "$?" "'codex plugin marketplace add' finds nothing"

  [ "$(jq --raw-output '.plugins[0].source.path' "$CODEX")" = "./distributions/codex" ]
  assert "pointing at the built folder" "$?" "it points somewhere the build does not write"
fi

printf "\nTest group: a manifest names no field the plugin left out\n"

for built in "$BUILT"/*/; do
  for declared in "${built}.claude-plugin/plugin.json" "${built}.antigravity-plugin/plugin.json" \
    "${built}.codex-plugin/plugin.json" "${built}plugin.json"; do
    [ -f "$declared" ] || continue
    label="$(printf '%s' "${declared#"$BUILT"/}")"
    jq --exit-status 'to_entries | map(select(.value == null)) | length == 0' "$declared" >/dev/null
    assert "$label holds no null" "$?" \
      "a client validating it refuses the manifest: $(jq --compact-output 'to_entries|map(select(.value==null))|map(.key)' "$declared")"
  done
done

counted
