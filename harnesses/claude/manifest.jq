{name, version, description, author, license}
| with_entries(select(.value != null))
