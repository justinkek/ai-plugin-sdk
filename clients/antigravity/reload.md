    printf '{}' | bash ~/.gemini/config/plugins/{{name}}/hooks/{{session-start}}

If that file is not there, the plugin was installed somewhere else, so find it
and run it:

    find ~ -path '*plugins/{{name}}/hooks/{{session-start}}' 2>/dev/null

    printf '{}' | bash <the path it finds>
