{name, displayName, version, description, author, license,
  repository: (if .repository then "https://github.com/" + .repository
    + (if .repositoryDirectory then "/tree/main/" + .repositoryDirectory else "" end) else null end)}
| with_entries(select(.value != null))
