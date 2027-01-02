# Hour Glass

An app for **Jellyfin** and **Plex** home media servers, built like a VHS player: glassy
screens, a wall of tapes on the TV, and tape-style playback (fast forward and rewind step
1.5× → 3× → 6×; Play goes back to 1×; it stops at the ends).

One app for Android phones and TVs (such as the NVIDIA SHIELD), iPhone, iPad, Apple TV, Mac
and Linux. It is written in Swift with Swift Multiplatform (Compose written in Swift).

> **A learning project.** I'm building this to learn app architecture across platforms, with
> help from AI (Claude Code). It's a personal app, not a finished product: expect rough edges
> and big changes. It isn't affiliated with or endorsed by Jellyfin, Plex, Trakt or Common
> Sense Media; it only talks to their public APIs.

This branch is the Swift rewrite. The Kotlin Android TV app it is ported from is still in the
tree (`androidTvApp`, `core`, `data`, `feature`, `integrations`, `sdk`) as the reference, and
is the app on `main`.

## Features

- **Jellyfin and Plex**: find servers on the network, sign in with a name and password or a
  code (Quick Connect, plex.tv/link), use several servers at once, and browse Home, Movies,
  Shows, search (with AI) and title details.
- **Two layouts**: a tab bar and cards on a phone; the TV layout, driven by a remote or
  keyboard, on TVs, tablets and computers.
- **Playback**: direct play when the device can, the server's stream when it can't; audio and
  subtitle picks; next and previous episode.
- **Accounts for the family**: a PIN for the owner, and sub accounts with an age limit and an
  optional time limit.
- **Trakt** and **Common Sense Media** age ratings, when their keys are set.

Not everything from the Kotlin app is ported yet, and some parts have only been tried on an
emulator.

## Building

You need Xcode with Swift 6, the Swift Multiplatform libraries and their `swift-multiplatform`
tool (called `smp` below), and for Android the Android SDK and NDK. The Swift Multiplatform
repos are not public yet, so for now only someone with access to them can build this branch.

```sh
HG_NO_GEMINI_KEY=1 smp test          # logic tests, without a device or a key
smp android build                    # Android: platform/android/app/build/outputs/apk/debug/app-debug.apk
platform/linux/docker-build.sh       # Linux, in a Docker container
cd platform/ios && xcodegen generate # Apple: then build HourGlass.xcodeproj in Xcode
```

Code passes `tools/lint.sh`: swift-format, SwiftLint (`brew install swiftlint`) and the Compose rules of the library's `ComposeLint.swift`.

### The web app (no screens yet)

`COMPOSE_PLATFORM=web` builds everything below the screens as WebAssembly, served as plain files. There are no screens yet: the product
`WebProof` runs the real presenters for signing in and Home, and `tests/web/run.ts` drives it in a headless Chrome against stand-ins for
Jellyfin and Plex. It needs swift.org's toolchain with its Wasm SDK, Deno and Chrome.

```sh
export COMPOSE_PLATFORM=web PATH=~/.swiftly/bin:$PATH
# The stack must be larger than Wasm's 64 KB. In a file, because -Xlinker would also reach the tools that are built for this computer.
echo '{"schemaVersion":"1.0","swiftCompiler":{"extraCLIOptions":["-Xlinker","-z","-Xlinker","stack-size=4194304","-Xlinker","--stack-first","-Xlinker","--global-base=4194304"]}}' > /tmp/wasm-stack.json
swift package --swift-sdk swift-6.4.4-RELEASE_wasm --toolset /tmp/wasm-stack.json --allow-writing-to-package-directory js --product WebProof -c release --output site
cp platform/web/index.html site/
cp -R fonts platform/web/icons site/
swift package --allow-writing-to-package-directory web-page --output site
deno run -A --unstable-no-legacy-abort tests/web/run.ts --site site
```

The stores' tests run against the web's stores with `HG_STORES=web` in front of the test command.

A web build has no keys built in, whatever `local.properties` or the environment holds: everyone who opens the page could read them. So
AI search, Trakt, Common Sense and the report email are not available there yet. Signing in keeps the server's access token in the
browser's storage, which any script on the same origin and whoever uses the browser next can read: give the app an origin of its own, and
sign out when done (that forgets the server).

### Optional services (`local.properties`)

Everything works without these; each feature says it isn't set up when its key is missing.
`local.properties` is git-ignored: keys never go in the repo.

| Key | For |
|---|---|
| `trakt.clientId`, `trakt.clientSecret` | Trakt (register an app at trakt.tv/oauth/applications) |
| `apify.token` | Common Sense Media lookups (through Apify) |
| `reports.email`, `reports.gmailAppPassword` | Emailing "bad ending" reports (a Gmail address and an app password) |
| `gemini.apiKey` | AI search |

Keys built into an app can be read out of it: don't share builds made with your own keys.

## Code

Swift, Swift Multiplatform, SafeDI (dependency injection), presenters that return a screen's
state, GRDB. Modules are split by purpose (`sdk/`, `core/`, `data/`, `integrations/`,
`feature/*/api` + `impl`) under `source/`, with tests in `tests/`.

## License

Copyright (C) 2026 Robert Gross

This program is free software: you can redistribute it and/or modify it under the terms of the
GNU Affero General Public License as published by the Free Software Foundation, either version 3
of the License, or (at your option) any later version.

This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without
even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
[LICENSE](LICENSE) file for the full text.

Third-party libraries keep their own licenses; the app lists them under Settings → Attributions.

The fonts in `fonts/` (Anton, Bebas Neue, Figtree, Space Grotesk, Unbounded), bundled for Apple platforms and Linux, are from
[google/fonts](https://github.com/google/fonts) under the SIL Open Font License 1.1; each has its `OFL-*.txt` beside it.
