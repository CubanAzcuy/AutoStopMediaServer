# Hour Glass in a terminal

The command `hourglass`: sign in to a Jellyfin or Plex server, browse Movies and Shows, and (being built) play a title in mpv. It is the
same app as on a phone or TV with other screens: the presenters, state, events, repositories, stores and sign-in are the app's own,
unchanged. Only the screens are written for a terminal, with `SwiftMultiplatformTerminal` (the `swift-multiplatform-terminal` repo), which
runs on the Compose runtime alone: no UI library, no pictures, no video library.

It lives in this repository as the platform `terminal`, beside `android`, `apple` and `linux`.

## Build and run

```sh
export SWIFT_MULTIPLATFORM_LOCAL=~/Documents/git/sm-work/repos COMPOSE_PLATFORM=terminal HG_NO_GEMINI_KEY=1
lockf -k ~/Library/Caches/sm-build.lock swift build -j 3 --product hourglass
.build/debug/hourglass                 # or: --data FOLDER
lockf -k ~/Library/Caches/sm-build.lock swift test -j 3      # the terminal tests
```

| Key | Does |
|---|---|
| Arrows, typing | Move in the list; find |
| Tab | Movies / Shows |
| Enter | Play |
| Ctrl-F, Ctrl-W | Favourite, watched |
| Ctrl-D, Ctrl-U | Page the title's text |
| Ctrl-L, Ctrl-O | Accounts, sign out |
| Ctrl-K | When adding a Jellyfin server: a Quick Connect code instead of a password |
| Escape twice, Ctrl-C | Quit |

## Where things are

| Folder | Module | What's in it |
|---|---|---|
| `platform/terminal` | `hourglass` | `main.swift`: starts the command |
| `source/app/terminal` | `SharedApp` | The wiring, the back stack and every terminal screen |
| `source/core/host/api` | `CoreHostApi` | What the app asks of the computer, as protocols |
| `source/core/host/impl/{apple,linux,windows}` | `CoreHostImpl` | Each system's answer |
| `source/feature/settings/impl/terminal` | | The credits for this platform |
| `tests/terminal` | `TerminalTests` | Screens driven as text, with the app's fakes |

`Package.swift` picks the `terminal` folders when `COMPOSE_PLATFORM=terminal`, and in `core/host/impl` the folder of the system it builds
on. No source file asks which system it is on.

## Rules

1. **Logic stays in the app.** A terminal screen draws a presenter's state and sends its events, like any other screen. If a screen needs
   to decide something, that belongs in a presenter or `core/uilogic`, shared with the other platforms.
2. **What differs by system is behind a protocol** in `CoreHostApi`, handed in by SafeDI (`HostComponent`); tests hand in fakes.

   | Protocol | Job | Mac | Linux | Windows |
   |---|---|---|---|---|
   | `DataFolders` | Where the command keeps its files | Application Support | XDG data folder | AppData |
   | `LinkOpener` | Open a web page | `open` | `xdg-open` | `start` |
   | `HostDevice` | The name and id the server sees | | | |
   | `ProgramFinder` | Find an installed program, such as mpv | | | |

   The Linux and Windows files are written but not yet built or run there.
3. **Its own data.** The command keeps its database in `gives.robert.hourglass.terminal` and refuses the desktop app's folder, also when
   given with `--data`. Access tokens and PIN hashes are in that database, so a folder the command makes is private to the user.
4. **Owner accounts only, for now.** Timed and child profiles are listed and refused: watch time is counted from the player's reports,
   and an outside player's own keys get around the rules until they are switched off for those profiles.
5. **Tokens never leave the app in an address, an argument or a log.** They reach the player over its control channel.

## Playing: mpv, as a program (being built)

The desktop Linux app links mpv in (libmpv, in `swift-multiplatform-video`) and draws the picture itself. The terminal starts the mpv
program, which shows the video in its own window, and drives it over mpv's control socket.

| Layer | What it is | Differs by system |
|---|---|---|
| `VideoEngine` (`feature/player/api`) | What `PlayerPresenter` talks to; unchanged | No |
| The mpv engine | Engine calls to mpv commands; mpv's events to position, pause, tracks, end | No |
| Player channel | Send a line, receive lines, close | Unix socket on Mac and Linux; named pipe on Windows |
| Player process | Start the player, know when it ends, stop it | One small file per system |

Because `PlayerPresenter` stays in charge, resume, progress reports, watched marks and next episode work as in the app. The mpv engine
is tested with a fake channel, without mpv. Another player would be another engine on the same channel and process protocols.

## What it needs

| | To build | To run |
|---|---|---|
| Mac | Swift 6 toolchain, the library repos | mpv to play (`brew install mpv`) |
| Linux | The same | mpv from the package manager; `xdg-utils` for opening links |
| Windows | Swift for Windows, Visual Studio Build Tools | mpv |

No keys are needed: built with `HG_NO_GEMINI_KEY=1`, "Ask AI", Trakt and Common Sense are off and the rest works.

## Not there yet

Home and continue watching, the Search tab, Settings, parental controls, timed profiles. The wrong-PIN count is kept in memory, as in
the app, so starting the command again resets it; holding it needs a saved count in shared code.
