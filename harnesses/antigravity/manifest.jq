{name, displayName, version, description, author, license,
  repository: (if .repository then "https://github.com/" + .repository else null end)}
| with_entries(select(.value != null))
