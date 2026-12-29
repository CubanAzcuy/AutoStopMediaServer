#!/bin/sh
# Writes BuildKeys.swift for BuildKeysPlugin. Arguments: the repo, the output folder, a folder for the unfinished file. Prints nothing.
set -eu
properties="$1/local.properties"
output="$2/BuildKeys.swift"
unfinished="$3/BuildKeys.unfinished"

# What a key is made of, and what an email address is. Nothing else gets through, so nothing can end the string it goes into.
keyCharacters='A-Za-z0-9_.-'
addressCharacters='A-Za-z0-9_.@+-'

# $1: the property's name as a pattern. $2: the value without it. $3: the characters it may have, else a key's.
keyOf() {
    value="$2"
    if [ -f "$properties" ] && grep -q "^[[:space:]]*$1[[:space:]]*=" "$properties"; then
        value=$(sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$properties" | tail -n 1)
    fi
    [ "${HG_NO_GEMINI_KEY:-}" = "1" ] && value=""
    printf '%s' "$value" | tr -cd "${3:-$keyCharacters}"
}

clientId=$(keyOf 'trakt\.clientId' "${TRAKT_CLIENT_ID:-}")
clientSecret=$(keyOf 'trakt\.clientSecret' "${TRAKT_CLIENT_SECRET:-}")
apifyToken=$(keyOf 'apify\.token' "${APIFY_TOKEN:-}")
reportsEmail=$(keyOf 'reports\.email' "${REPORTS_EMAIL:-}" "$addressCharacters")
reportsPassword=$(keyOf 'reports\.gmailAppPassword' "${REPORTS_GMAIL_APP_PASSWORD:-}")

mkdir -p "$2"
printf '// Written while building, by BuildKeysPlugin. Never commit it.\nlet builtTraktClientId = "%s"\nlet builtTraktClientSecret = "%s"\nlet builtApifyToken = "%s"\nlet builtReportsEmail = "%s"\nlet builtReportsGmailAppPassword = "%s"\n' \
    "$clientId" "$clientSecret" "$apifyToken" "$reportsEmail" "$reportsPassword" > "$unfinished"
# Left alone when nothing changed, so nothing is compiled again.
if cmp -s "$unfinished" "$output"; then rm "$unfinished"; else mv "$unfinished" "$output"; fi
