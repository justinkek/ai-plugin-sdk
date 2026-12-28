#!/usr/bin/env bash

# build sources this file after builder/manifest.sh, so what that sets is
# already here. shellcheck reads one file at a time and cannot see it.
# shellcheck disable=SC2154

# Every page a person reads: one client's steps, a README per distribution, and
# the install page on the repository.

# A page is the plugin's where it has one, and the SDK's otherwise, so a plugin
# overrides one client's steps without carrying the other six.
page_source() {
  local named="$1" client="$2" where
  for where in "$plugin/clients/$client/$named.md" "$sdk/clients/$client/$named.md"; do
    if [ -s "$where" ]; then printf '%s' "$where"; return 0; fi
  done
  return 1
}

client_source() {
  local client="$1" where
  for where in "$plugin/clients/$client/client.json" "$sdk/clients/$client/client.json"; do
    if [ -f "$where" ]; then printf '%s' "$where"; return 0; fi
  done
  return 1
}

# A folder says what it is; a harness says which clients it can install for.
named_client() { jq --raw-output '.name' "$(client_source "$1")"; }

# One page of one client, with its links published. A page holding
# {same as <client>} is that client's page, read in its place.
page() {
  local named="$1" client="$2" source pointed
  source="$(page_source "$named" "$client")" || return 0
  pointed="$(sed -n "1s/^{same as \\([a-z-]*\\)}$/\\1/p" "$source")"
  if [ -n "$pointed" ]; then
    source="$(page_source "$named" "$pointed")" || {
      printf 'clients/%s/%s.md points at %s, which has no such page\n' "$client" "$named" "$pointed" >&2
      exit 1
    }
    if sed -n '1p' "$source" | grep --quiet '^{same as '; then
      printf 'clients/%s/%s.md points at %s, which points on again\n' "$client" "$named" "$pointed" >&2
      exit 1
    fi
  fi

  sed -E "s@\]\(([A-Za-z-]+\.md)([^)]*)\)@](PUBLISHED/\1\2)@g" "$source" \
    | sed "s@PUBLISHED@$published@g" | filled
}

# A client with auto mode rules has two more steps for a plugin that asks for
# one: adding them after the install, and taking them out before the removal.
steps() {
  local named="$1" client="$2"
  if [ "$auto_mode_rules" = "0" ] || ! page_source "$named-auto-mode" "$client" >/dev/null; then
    page "$named" "$client"
    return 0
  fi
  case "$named" in
    install) page install "$client"; printf '\n'; page install-auto-mode "$client" ;;
    uninstall) page uninstall-auto-mode "$client"; printf '\n'; page uninstall "$client" ;;
    *) page "$named" "$client" ;;
  esac
}

# Whether this install serves one client or several is the only branch in here,
# and both readers of it ask the same way.
# The count is compared as a number: a Mac's wc pads it with spaces.
serves_one() { [ "$(served "$1" | wc -l)" -eq 1 ]; }

# The steps for an install: one client's page, or one per client with the
# signature that tells them apart.
branched() {
  local named="$1" harness="$2" client
  if serves_one "$harness"; then
    steps "$named" "$(served "$harness")"
    return 0
  fi

  printf 'One install serves several clients. Read the signatures, then follow the\n'
  printf 'steps under the one that matches.\n'
  for client in $(served "$harness"); do
    printf '\n### %s\n\n' "$(named_client "$client")"
    page signature "$client"
    printf '\n'
    steps "$named" "$client"
  done
}

# One section of a README: one client's page, or one per client under its name.
section() {
  local named="$1" heading="$2" harness="$3" client shown="" first=1
  for client in $(served "$harness"); do
    if page_source "$named" "$client" >/dev/null; then shown="$shown $client"; fi
  done
  if [ -z "$shown" ]; then return 0; fi

  printf '## %s\n\n' "$heading"
  if serves_one "$harness"; then
    steps "$named" "${shown# }"
  else
    for client in $shown; do
      if [ "$first" = "0" ]; then printf '\n'; fi
      first=0
      printf '### %s\n\n' "$(named_client "$client")"
      steps "$named" "$client"
    done
  fi
  printf '\n'
}

# One page for one client, so a reader who fetches it gets that client's steps
# and no other's.
client_page() {
  local client="$1" target="$2" out="$2/clients/$1.md"
  mkdir -p "$target/clients"
  {
    printf '# %s for %s\n\n(audience: humans)\n\n' "$name" "$(named_client "$client")"
    if page_source support "$client" >/dev/null; then
      printf '## What works\n\n'
      page support "$client"
      printf '\n'
    fi
    printf '## Installing\n\n'
    steps install "$client"
    printf '\n## Updating\n\n'
    page update "$client"
    if page_source try "$client" >/dev/null; then
      printf '\n## Trying a branch\n\n'
      page try "$client"
    fi
    printf '\n## Uninstalling\n\n'
    steps uninstall "$client"
    printf '\n## Note\n\n%s\n' "$generated"
  } > "$out"
}

readme() {
  local harness="$1" target="$2" body client
  body="$({
    printf '# %s for %s\n\n(audience: humans)\n\n' "$name" "$(named_harness "$harness")"
    section support "What works" "$harness"
    section install "Installing" "$harness"
    section update "Updating" "$harness"
    section try "Trying a branch" "$harness"
    section uninstall "Uninstalling" "$harness"
    printf '## Note\n\n%s\n' "$generated"
  })"
  printf '%s\n' "$body" > "$target/README.md"

  for client in $(served "$harness"); do
    client_page "$client" "$target"
  done
}

# The install page a person reads on the repository, from the same sources.
install_page() {
  local harness client
  use_harness_root ""
  {
    if [ -f "$plugin/install-page/intro.md" ]; then filled < "$plugin/install-page/intro.md"; fi
    printf '\nOpen the page for your client and follow it. Each one carries that client\n'
    printf 'and no other, and the folder it sits in is what the install copies:\n\n'
    printf '| Client | Page |\n| --- | --- |\n'
    for harness in $(harnesses); do
      if builds_for "$harness"; then
        for client in $(served "$harness"); do
          printf '| %s | [distributions/%s/clients/%s.md](distributions/%s/clients/%s.md) |\n' \
            "$(named_client "$client")" "$harness" "$client" "$harness" "$client"
        done
      fi
    done
    printf '\n'
    if [ -f "$plugin/install-page/tail.md" ]; then filled < "$plugin/install-page/tail.md"; fi
    # The one place that records which SDK wrote the committed folders.
    printf '\n## Note\n\n%s\nBuilt with ai-plugin-sdk %s.\n' "$generated" "$sdk_version"
  } > "$page"
}

# The paths the build owns, named for git. GitHub folds a generated file's diff
# on a pull request and leaves it out of the language count.
git_attributes() {
  local file="$1" folder
  folder="${out#"$plugin"/}"
  # A build told to write somewhere outside the plugin has no path to name
  # that would mean anything in the plugin's repository, so it names none.
  case "$folder" in /*) return 0 ;; esac
  {
    printf '# %s\n' "$generated"
    printf '%s/** linguist-generated=true\n' "$folder"
    printf '%s linguist-generated=true\n' "$(basename "$page")"
    printf 'COMPATIBILITY.md linguist-generated=true\n'
  } > "$file"
}

# The script a plugin's author runs. It is the SDK's, so the build writes it on
# every run and a plugin has the current one whenever it moves to a new version.
# It is written beside the old one and moved over it: the old one may be the
# script that is running this build, and a shell reads its script as it goes.
build_wrapper() {
  local file="$1"
  cmp -s "$sdk/builder/build.template" "$file" && return 0
  cp "$sdk/builder/build.template" "$file.new" && chmod +x "$file.new" && mv "$file.new" "$file"
}

catalogued() {
  local harness="$1" at="$2"
  if [ ! -d "$out/$harness" ]; then return 0; fi
  mkdir -p "$(dirname "$at")"
  jq --tab --from-file "$sdk/harnesses/$harness/marketplace.jq" "$manifest" > "$at"
}

marketplaces() {
  catalogued claude "$plugin/.claude-plugin/marketplace.json"
  catalogued codex "$plugin/.agents/plugins/marketplace.json"
}


install_block() {
  printf 'Copy/paste into your CLI prompt:\n\n'
  printf '```text\n'
  printf 'Install the %s plugin from https://github.com/%s, refer to the repo'"'"'s INSTALL.md for instructions.\n' \
    "$name" "$repository"
  printf '```\n\n'
  printf 'Or 🔗 [check the installation instructions](INSTALL.md).\n\n'
  printf 'See 🔗 [product compatibility](COMPATIBILITY.md) for what installation,\n'
  printf 'hooks and reloads support on each product and surface.\n'
}

readme_install() {
  local file="$1" opens="$2" closes="$3" written
  [ -f "$file" ] || return 0
  [ -n "$repository" ] || return 0
  grep --quiet --fixed-strings "$opens" "$file" || return 0
  grep --quiet --fixed-strings "$closes" "$file" || return 0

  written="$(install_block)"

  # The block is several lines, and the awk on a Mac refuses a newline in a
  # value handed over with -v: "awk: newline in string". The environment
  # carries it whole to every awk, so that is where all three go.
  if README_OPENS="$opens" README_CLOSES="$closes" README_BLOCK="$written" awk '
    BEGIN {
      opens = ENVIRON["README_OPENS"]
      closes = ENVIRON["README_CLOSES"]
      written = ENVIRON["README_BLOCK"]
    }
    $0 == opens { print; print ""; print written; print ""; inside = 1; next }
    $0 == closes { inside = 0 }
    !inside { print }
  ' "$file" > "$file.new" && mv "$file.new" "$file"; then
    return 0
  fi

  # Whatever went wrong, the half-written copy is not the plugin's to keep.
  rm -f "$file.new"
  printf 'the install block could not be written into %s\n' "$file" >&2
  return 1
}
