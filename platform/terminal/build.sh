#!/bin/sh
# Builds the terminal command `hourglass` and puts a copy where it can be run from.
#
#   platform/terminal/build.sh                    keys from local.properties here, else from the main checkout's
#   platform/terminal/build.sh --keys FILE        keys from FILE (lines such as gemini.apiKey=...)
#   platform/terminal/build.sh --no-keys          no keys: Ask AI, Trakt and Common Sense are off
#   platform/terminal/build.sh --release          optimised, slower to build
#
# The keys are handed to the build in its environment and are never printed. A build with keys has them inside the command: don't pass
# that copy on. The copy goes to $HOURGLASS_BIN (default ~/.local/bin), so later builds in this folder don't change the one in use.
set -eu
app=$(cd "$(dirname "$0")/../.." && pwd)
repos=${SWIFT_MULTIPLATFORM_LOCAL:-$HOME/Documents/git/sm-work/repos}      # the libraries
bin=${HOURGLASS_BIN:-$HOME/.local/bin}
lock=${LOCK:-$HOME/Library/Caches/sm-build.lock}                           # big builds on this computer take turns
jobs=${JOBS:-3}
configuration=debug
keys=
use_keys=yes

while [ $# -gt 0 ]; do
  case "$1" in
    --keys) [ $# -ge 2 ] || { echo "--keys needs a file" >&2; exit 2; }; keys=$2; shift ;;
    --no-keys) use_keys=no ;;
    --release) configuration=release ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option $1 (see --help)" >&2; exit 2 ;;
  esac
  shift
done

# The value of one name in the keys file; empty when it isn't there.
property() {
  sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$keys" | tail -n 1 | tr -d '\r'
}

if [ "$use_keys" = yes ] && [ -z "$keys" ]; then
  if [ -f "$app/local.properties" ]; then
    keys=$app/local.properties
  else
    main=$(cd "$app" && git rev-parse --path-format=absolute --git-common-dir 2>/dev/null | sed 's|/\.git$||') || main=
    [ -n "$main" ] && [ -f "$main/local.properties" ] && keys=$main/local.properties
  fi
fi

if [ "$use_keys" = no ]; then
  export HG_NO_GEMINI_KEY=1
  echo "Keys: none"
elif [ -z "$keys" ]; then
  export HG_NO_GEMINI_KEY=1
  echo "Keys: no local.properties found, building without (give one with --keys FILE)"
else
  [ -f "$keys" ] || { echo "No such keys file: $keys" >&2; exit 2; }
  unset HG_NO_GEMINI_KEY
  GEMINI_API_KEY=$(property 'gemini\.apiKey'); export GEMINI_API_KEY
  TRAKT_CLIENT_ID=$(property 'trakt\.clientId'); export TRAKT_CLIENT_ID
  TRAKT_CLIENT_SECRET=$(property 'trakt\.clientSecret'); export TRAKT_CLIENT_SECRET
  APIFY_TOKEN=$(property 'apify\.token'); export APIFY_TOKEN
  REPORTS_EMAIL=$(property 'reports\.email'); export REPORTS_EMAIL
  REPORTS_GMAIL_APP_PASSWORD=$(property 'reports\.gmailAppPassword'); export REPORTS_GMAIL_APP_PASSWORD
  found=
  [ -n "$GEMINI_API_KEY" ] && found="$found Gemini"
  [ -n "$TRAKT_CLIENT_ID" ] && found="$found Trakt"
  [ -n "$APIFY_TOKEN" ] && found="$found CommonSense"
  [ -n "$REPORTS_EMAIL" ] && found="$found reports"
  echo "Keys: from $keys (${found:- none of them set})"
fi

# The libraries from the folder beside this one when it is there, else from GitHub (Package.swift decides by this variable).
if [ -d "$repos/swift-multiplatform-terminal" ]; then
  export SWIFT_MULTIPLATFORM_LOCAL="$repos"
  echo "Libraries: $repos"
else
  unset SWIFT_MULTIPLATFORM_LOCAL
  echo "Libraries: from GitHub"
fi
export COMPOSE_PLATFORM=terminal
cd "$app"
# A platform's own file, or a form's version of a screen, may have been added or removed: bring the list in Package.swift up to date,
# so the build never stops to ask for it. It changes Package.swift only when such a file came or went.
"$app/tools/swift/screen-fallback/refresh" "$app" >/dev/null || { echo "tools/swift/screen-fallback/refresh failed" >&2; exit 1; }
if command -v lockf >/dev/null 2>&1; then
  mkdir -p "$(dirname "$lock")"
  lockf -k "$lock" swift build -c "$configuration" -j "$jobs" --product hourglass
else
  swift build -c "$configuration" -j "$jobs" --product hourglass
fi

mkdir -p "$bin"
cp "$app/.build/$configuration/hourglass" "$bin/hourglass.new"
mv "$bin/hourglass.new" "$bin/hourglass"
echo "Built: $bin/hourglass"
case ":$PATH:" in *":$bin:"*) ;; *) echo "($bin is not on your PATH: run it by that full path)" ;; esac
