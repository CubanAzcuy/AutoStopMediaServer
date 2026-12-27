# Hour Glass TV

An Android TV app for **Jellyfin** and **Plex** home media servers, built like a VHS player:
glassy, remote-first screens, a split-flap (or LED) loading board, and tape-style playback
(fast forward and rewind step 1.5× → 3× → 6×; Play goes back to 1×; it stops at the ends).

Built for TV boxes such as the NVIDIA SHIELD and the Google TV Streamer.

> **A learning project.** I'm building this to learn Android TV, Compose and app architecture,
> with help from AI (Claude Code). It's a personal app, not a finished product: expect
> rough edges and big changes. It isn't affiliated with or endorsed by Jellyfin, Plex, Trakt or
> Common Sense Media; it only talks to their public APIs.

## Features

- **Jellyfin and Plex**: find servers on the network, sign in with a code (Quick Connect,
  plex.tv/link), and browse movies, shows, search (typed or spoken) and title details.
- **Playback** with Media3 ExoPlayer: direct play when the box can, the server's stream when it
  can't; versions, audio and subtitle picks remembered per title; next and previous episode.
- **Accounts for the family**: a PIN for the owner, and sub accounts with their own favourites
  and progress, an age limit (official ratings, Common Sense Media ages, or set by hand), a
  simpler look, and an optional time limit.
- **Trakt**: each account can link its own Trakt account; playing scrobbles, marking watched
  syncs, and what's watched on Trakt shows as watched.
- **Common Sense Media** age ratings for the library.

## Building

You need Android Studio (or the Android SDK), JDK 17, and the llama.cpp submodule:

```sh
git clone --recurse-submodules <this repo>
# or, after a plain clone:
git submodule update --init

./gradlew :androidTvApp:assembleDebug        # one APK per CPU: arm64-v8a, armeabi-v7a, x86_64
./gradlew testDebugUnitTest                  # unit tests
```

Install on a TV over ADB: `adb install -r androidTvApp/build/outputs/apk/debug/androidTvApp-arm64-v8a-debug.apk`.

### Optional services (`local.properties`)

Everything works without these; each feature says it isn't set up when its key is missing.
`local.properties` is git-ignored: keys never go in the repo.

| Key | For |
|---|---|
| `trakt.clientId` | Trakt (register an app at trakt.tv/oauth/applications) |
| `apify.token` | Common Sense Media lookups (through Apify) |
| `gemini.apiKey` | Voice search descriptions and title guesses |
| `reports.email`, `reports.gmailAppPassword` | Emailing "bad ending" reports |
| `server.address` | What the address field starts with when adding a server |

Keys built into an APK can be read out of it: don't share builds made with your own keys.

## Code

Kotlin, Compose for TV, Metro (dependency injection), Molecule presenters, Navigation 3,
SQLDelight, Ktor, Media3. Modules are split by purpose (`sdk/`, `core/`, `data/`,
`integrations/`, `feature/*/api` + `impl`). [AGENTS.md](AGENTS.md) has the full layout and
conventions; `docs/` has design notes.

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
