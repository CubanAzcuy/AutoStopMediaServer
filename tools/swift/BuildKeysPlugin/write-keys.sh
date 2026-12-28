#!/bin/sh
# Writes BuildKeys.swift for BuildKeysPlugin. Arguments: the repo, the output folder, a folder for the unfinished file. Prints nothing.
set -eu
properties="$1/local.properties"
output="$2/BuildKeys.swift"
unfinished="$3/BuildKeys.unfinished"

# $1: the property's name as a pattern. $2: the value without it.
keyOf() {
    value="$2"
    if [ -f "$properties" ] && grep -q "^[[:space:]]*$1[[:space:]]*=" "$properties"; then
        value=$(sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$properties" | tail -n 1)
    fi
    [ "${HG_NO_GEMINI_KEY:-}" = "1" ] && value=""
    # Only what a key is made of, so nothing can end the string it goes into.
    printf '%s' "$value" | tr -cd 'A-Za-z0-9_.-'
}

clientId=$(keyOf 'trakt\.clientId' "${TRAKT_CLIENT_ID:-}")
clientSecret=$(keyOf 'trakt\.clientSecret' "${TRAKT_CLIENT_SECRET:-}")
apifyToken=$(keyOf 'apify\.token' "${APIFY_TOKEN:-}")

mkdir -p "$2"
printf '// Written while building, by BuildKeysPlugin. Never commit it.\nlet builtTraktClientId = "%s"\nlet builtTraktClientSecret = "%s"\nlet builtApifyToken = "%s"\n' \
    "$clientId" "$clientSecret" "$apifyToken" > "$unfinished"
# Left alone when nothing changed, so nothing is compiled again.
if cmp -s "$unfinished" "$output"; then rm "$unfinished"; else mv "$unfinished" "$output"; fi
