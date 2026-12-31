#!/bin/bash
# Builds the Linux app in a Docker container, for a computer that is not Linux. Nothing is mounted from this computer (Docker Desktop need not
# share the folders): the app and the libraries' folders are copied into the volume and built there, so the repo's .build and Package.resolved
# are not touched. No credentials go into the container.
#
#   platform/linux/docker-build.sh [build|test|shot|shell]        build is the default; more arguments go to shot, such as app
#   SIZE=420x800@1 platform/linux/docker-build.sh shot            pictures in $OUT, named <screen>-<size>.png
#   LIBRARY_PATCH=fixes.patch platform/linux/docker-build.sh      a git diff for swift-multiplatform, applied to the container's copy only
set -euo pipefail
APP=${APP:-$(cd "$(dirname "$0")/../.." && pwd)}
REPOS=${REPOS:-$HOME/Documents/git/sm-work/repos}      # the libraries, copied, never changed
OUT=${OUT:-$APP/.build/linux-out}                       # pictures and logs come back here
SWIFT=${SWIFT:-$(cat "$APP/.swift-version")}
IMAGE=${IMAGE:-hourglass-linux-swift:$SWIFT}
VOLUME=${VOLUME:-hourglass-linux-build}
MEMORY=${MEMORY:-8g}
JOBS=${JOBS:-4}
SIZE=${SIZE:-1100x760@1}
LIBRARY_PATCH=${LIBRARY_PATCH:-}                        # for a library that does not build on Linux as it is
LOCK=${LOCK:-$HOME/Library/Caches/sm-build.lock}       # big builds on this computer take turns
TOOLS=$REPOS/swift-multiplatform-tools/Linux
# The library's Skia sources miss two includes (swift-multiplatform b75874d5): text.cpp needs SkShader.h, play.cpp SkBlurTypes.h. The compiler
# is handed them here. Set FIXES to nothing once the library has the lines.
SKIA=/opt/skia/current
FIXES=${FIXES-"-Xcxx -I$SKIA -Xcxx -include -Xcxx $SKIA/include/core/SkShader.h -Xcxx -include -Xcxx $SKIA/include/core/SkBlurTypes.h"}
command=${1:-build}; [ $# -eq 0 ] || shift

if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
  context=$(mktemp -d); trap 'rm -rf "$context"' EXIT
  cp "$TOOLS/get-skia.sh" "$TOOLS/get-sdl.sh" "$context/"
  cat >"$context/Dockerfile" <<DOCKERFILE
FROM swift:$SWIFT-noble
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \\
  cmake ninja-build pkg-config unzip curl rsync clang libfontconfig-dev libfreetype-dev libssl-dev libcurl4-openssl-dev libsqlite3-dev \\
  libx11-dev libxext-dev libxrandr-dev libxcursor-dev libxfixes-dev libxi-dev libxss-dev libxtst-dev libwayland-dev libxkbcommon-dev \\
  libegl-dev libgles-dev libdbus-1-dev libibus-1.0-dev libudev-dev libdecor-0-dev libmpv-dev fontconfig fonts-noto-core \\
  && rm -rf /var/lib/apt/lists/*
COPY get-skia.sh get-sdl.sh /opt/get/
RUN sh /opt/get/get-skia.sh /opt/skia && rm /opt/skia/*.zip && JOBS=$JOBS sh /opt/get/get-sdl.sh /opt/sdl && rm /opt/sdl/*.tar.gz
ENV SKIA_DIR=/opt/skia/current SDL_DIR=/opt/sdl/current
DOCKERFILE
  lockf -k "$LOCK" docker build -t "$IMAGE" "$context"
fi
# An image made before the player came: libmpv (the video library's player on Linux) is added on top, so Skia and SDL are not fetched again.
if ! docker run --rm "$IMAGE" test -f /usr/include/mpv/client.h; then
  printf 'FROM %s\nRUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends libmpv-dev && rm -rf /var/lib/apt/lists/*\n' "$IMAGE" \
    | lockf -k "$LOCK" docker build -t "$IMAGE" -
fi

mkdir -p "$OUT"
[ "$(docker volume ls -q -f "name=^$VOLUME\$")" ] || docker volume create "$VOLUME" >/dev/null
container=hourglass-linux-$command
docker run -d --name "$container" --memory "$MEMORY" -v "$VOLUME:/build" \
  -e SWIFT_MULTIPLATFORM_LOCAL=/build/repos -e SWIFT_VERSION="$SWIFT" -e SWIFT_FLAGS="-j $JOBS $FIXES" -e SIZE="$SIZE" -e JOBS="$JOBS" \
  "$IMAGE" sleep infinity >/dev/null
trap 'docker rm -f "$container" >/dev/null' EXIT

# Copies keep their times, so only what changed is compiled again.
export COPYFILE_DISABLE=1
docker exec "$container" sh -c 'rm -rf /build/repos /build/app/source /build/app/platform /build/app/tests /build/app/tools /build/app/assets /build/app/fonts && mkdir -p /build/repos /build/app /build/cache && ln -sfn /build/cache /root/.cache'
tar --no-xattrs -C "$REPOS" --exclude .build --exclude .git --exclude .gradle --exclude jniLibs --exclude .DS_Store -cf - . | docker exec -i "$container" tar -xf - --no-same-owner -C /build/repos
[ -z "$LIBRARY_PATCH" ] || docker exec -i -w /build/repos/swift-multiplatform "$container" git apply - <"$LIBRARY_PATCH"
# A platform's own file, or a form's version of a screen, may have been added or removed: the list in Package.swift is brought up to date
# here, on this computer, so the build in the container never stops to ask for it.
"$APP/tools/swift/screen-fallback/refresh" "$APP" >/dev/null || { echo "tools/swift/screen-fallback/refresh failed" >&2; exit 1; }
tar --no-xattrs -C "$APP" --exclude .DS_Store --exclude .build -cf - Package.swift Package.resolved .swift-version compose.properties screen-fallback.json source platform/linux tests tools/swift assets fonts \
  | docker exec -i "$container" tar -xf - --no-same-owner -C /build/app
# The libraries are folders here, so their pins are left out: with them Swift tries to fetch the libraries from GitHub first.
python3 -c 'import json, sys
resolved = json.load(open(sys.argv[1]))
resolved["pins"] = [pin for pin in resolved["pins"] if "/CubanAzcuy/" not in pin["location"]]
resolved.pop("originHash", None)
print(json.dumps(resolved, indent=2))' "$APP/Package.resolved" | docker exec -i "$container" sh -c 'cat >/build/app/Package.resolved'

# The public packages Swift already has here are handed over: some are large and slow to fetch again.
if [ -d "$APP/.build/repositories" ]; then
  seeded=$(cd "$APP/.build/repositories" && ls -d SafeDI-* GRDB.swift-* swift-syntax-* swift-argument-parser-* 2>/dev/null || true)
  [ -z "$seeded" ] || tar --no-xattrs -C "$APP/.build/repositories" -cf - $seeded \
    | docker exec -i "$container" sh -c 'd=/build/cache/org.swift.swiftpm/repositories; mkdir -p $d && tar -xf - --no-same-owner --skip-old-files -C $d'
fi

inside='
  set -euo pipefail
  cd /build/app
  command=$1; shift
  tools=/build/repos/swift-multiplatform-tools/Linux/compose-linux
  case $command in
    build) bash $tools build ;;
    test)  status=0; COMPOSE_TESTS=1 swift test --scratch-path .build/linux-test -j $JOBS >.build/linux-test.log 2>&1 || status=$?
           grep -E "Executed|error:|failed|Fatal" .build/linux-test.log | sort | uniq -c; exit $status ;;
    shot)  rm -rf .build/linux-out/shots; bash $tools shot "$@" --size "$SIZE" ;;
    *)     echo "build, test, shot or shell" >&2; exit 1 ;;
  esac'
status=0
if [ "$command" = shell ]; then
  docker exec -it -w /build/app "$container" bash
else
  lockf -k "$LOCK" docker exec "$container" bash -c "$inside" bash "$command" "$@" || status=$?
  for log in compose-linux.log linux-test.log; do docker cp "$container:/build/app/.build/$log" "$OUT/" >/dev/null 2>&1 || true; done
  if [ "$command" = shot ] && [ $status -eq 0 ]; then
    pictures=$(mktemp -d)
    docker cp "$container:/build/app/.build/linux-out/shots/." "$pictures/"
    for picture in "$pictures"/*.png; do cp "$picture" "$OUT/$(basename "$picture" .png)-${SIZE%@*}.png"; done
    rm -rf "$pictures"
  fi
fi
exit $status
