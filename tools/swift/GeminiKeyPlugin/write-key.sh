#!/bin/sh
# Writes GeminiKey.swift for GeminiKeyPlugin. Arguments: the repo, the output folder, a folder for the unfinished file. Prints nothing.
set -eu
properties="$1/local.properties"
output="$2/GeminiKey.swift"
unfinished="$3/GeminiKey.unfinished"

key="${GEMINI_API_KEY:-}"
if [ -f "$properties" ] && grep -q '^[[:space:]]*gemini\.apiKey[[:space:]]*=' "$properties"; then
    key=$(sed -n 's/^[[:space:]]*gemini\.apiKey[[:space:]]*=[[:space:]]*//p' "$properties" | tail -n 1)
fi
[ "${HG_NO_GEMINI_KEY:-}" = "1" ] && key=""
# Only what a key is made of, so nothing can end the string it goes into.
key=$(printf '%s' "$key" | tr -cd 'A-Za-z0-9_.-')

mkdir -p "$2"
printf '// Written while building, by GeminiKeyPlugin. Never commit it.\nlet builtGeminiKey = "%s"\n' "$key" > "$unfinished"
# Left alone when nothing changed, so nothing is compiled again.
if cmp -s "$unfinished" "$output"; then rm "$unfinished"; else mv "$unfinished" "$output"; fi
