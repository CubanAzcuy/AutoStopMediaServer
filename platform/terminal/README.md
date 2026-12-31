# Hour Glass in a terminal

The command `hourglass`: sign in to a Jellyfin or Plex server, browse Movies and Shows, search (with Ask AI when built with a key), and
play a title in mpv, in mpv's own window or drawn in the terminal. It is the same app as on a phone or TV with other screens: the
presenters, state, events, repositories, stores and sign-in are the app's own, unchanged. Only the screens are written for a terminal,
with `SwiftMultiplatformTerminal` (the `swift-multiplatform-terminal` repo), which runs on the Compose runtime alone: no UI library, no
pictures, no video library.

It lives in this repository as the platform `terminal`, beside `android`, `apple` and `linux`.

## Build and run

```sh
export SWIFT_MULTIPLATFORM_LOCAL=~/Documents/git/sm-work/repos COMPOSE_PLATFORM=terminal HG_NO_GEMINI_KEY=1
lockf -k ~/Library/Caches/sm-build.lock swift build -j 3 --product hourglass
.build/debug/hourglass                 # or: --data FOLDER
lockf -k ~/Library/Caches/sm-build.lock swift test -j 3      # the terminal tests
```

`platform/terminal/build.sh` does the build and puts a copy of the command in `~/.local/bin`; it can take keys from a properties file
(see its first lines). `hourglass --video terminal` makes the terminal the place Play shows the video; `--help` lists the options.

### On another computer

```sh
git clone -b terminal https://github.com/CubanAzcuy/AutoStopMediaServer.git && cd AutoStopMediaServer
platform/terminal/build.sh --no-keys        # the libraries come from GitHub; the command lands in ~/.local/bin
```

It needs a Swift 6 toolchain (the version in `.swift-version`), git, and to play, mpv. The libraries (`swift-multiplatform` and its
neighbours, `swift-multiplatform-terminal`, `grdb-sq`, `tile`) are private repositories: git on that computer has to be signed in to
GitHub as someone who can read them. With the libraries checked out side by side, `SWIFT_MULTIPLATFORM_LOCAL=<that folder>` uses them.

| Where | Key | Does |
|---|---|---|
| Lists | Arrows, typing | Move in the list; find (on Search: what to search for) |
| | Tab, Shift-Tab | Movies / Shows / Search |
| | Enter | Movies: play. Shows: open the show's episodes. Search: search what was just typed, else as Movies or Shows |
| | Ctrl-P | On a show: play what the app picks (the next episode) |
| | Ctrl-T | Play the other way (in the terminal, or in mpv's window); Enter then plays that way too |
| | Ctrl-B | Play from the beginning, when the title has a place to resume |
| | Ctrl-F, Ctrl-W | Favourite, watched |
| | Ctrl-D, Ctrl-U | Page the title's text |
| | Ctrl-A | On Search, when the app offers it: Ask AI what the words describe |
| | Ctrl-L, Ctrl-O | Accounts, sign out |
| Inside a show | Arrows, typing, Enter | Move among the episodes; find one; play it |
| | Escape, Left | Back to the list, at the row it was on |
| Playing | Space | Pause, play |
| | Left, Right | 10 seconds back, forward |
| | n, p | Next, previous episode |
| | a, s | The next audio track, the next subtitles |
| | q, Escape | Stop: mpv closes, where it stopped is reported, back to the list |
| Adding a server | Ctrl-K | Jellyfin: a Quick Connect code instead of a password |
| Anywhere | Escape twice, Ctrl-C | Quit. mpv is closed and the last report sent before the command ends |

## Render, form and platform

A screen is found from general to specific, **render → form → platform**, each falling back to the one before.

| | What it is | Values | Chosen |
|---|---|---|---|
| Render | What draws the screens | `native` (the UI library; folder `ui`), `terminal` (text; folder `terminal`), and later `web` | When building: `Package.swift` leaves the other render's folder out |
| Form | The shape of the screen | Native: phone, TV, desktop (`ScreenForm`; a desktop screen falls back to the TV's). Terminal: a narrow and a wide window (`WindowForm`) | While running, because one build serves several: by the one function that picks a screen's layout |
| Platform | Where it runs | `android`, `apple` (iPhone, iPad, Apple TV and Mac), `linux`, `windows` | When building: `Package.swift` leaves the other platforms' folders out |

Renders never borrow from each other: the terminal compiles no `ui` folder, and the native render no `terminal` folder. Inside a render,
the general file is the fallback, and a form or a platform gets a folder only where it really differs:

| Folder in a module | Compiled when |
|---|---|
| `ui/`, `terminal/` | The build is that render, for every form and platform |
| `ui/tv/`, `ui/phone/`, `ui/desktop/` | Always with its render: the form is picked while running, and falls back desktop → TV → the general screen |
| `ui/linux/`, `ui/tv/android/`, `terminal/windows/` | The build is that render on that platform |
| `apple/`, `linux/`, … beside them | The build runs on that platform, whatever the render |

`COMPOSE_PLATFORM` says both in one word, as before: `android`, `apple` or `linux` is that platform drawn natively; `terminal` is the
terminal render on the platform of the computer that builds; `none` (or `COMPOSE_TESTS=1`) is the logic tests, with no screens.
`COMPOSE_RENDER` sets the render alone. No source file asks which platform or render it is on.

### The fallback, in the build

`tools/swift/screen-fallback` makes the lookup real (it knows nothing of this app, and is meant to move to `swift-multiplatform-tools`):

- **Platform.** `ui/linux/Bar.swift` replaces `ui/Bar.swift` on Linux; every other platform compiles the general one. Same name, same
  function, nothing else to write.
- **Form.** `titlelist/wide/ThreePanelsWide.swift` and `titlelist/narrow/ThreePanelsNarrow.swift` declare `ThreePanelsWide` and
  `ThreePanelsNarrow`; the plugin writes `ThreePanels`, which calls the one for the form now. A form with no file falls back as
  `screen-fallback.json` says (desktop → TV), then to the general `ThreePanels.swift` if there is one, which stays as it is written.
  Every version has the same parameters. A build with a form missing and no general screen fails and says which file to add.
- **After adding or removing such a file, run `tools/swift/screen-fallback/refresh`.** It rewrites the list of replaced files in
  `Package.swift`. SwiftPM and Xcode keep a manifest's result while its text is the same, so a manifest that looked for the files itself
  would pass over a new one; the build fails with this instruction until the list is current, and never compiles the wrong file quietly.
  `platform/terminal/build.sh` runs the refresh itself before it builds, so through it there is nothing to remember.

The plugin runs on both renders. `screen-fallback.json` has a group of forms for each: the native one (`phone`, `tv`, `desktop`, read from
`LocalScreenForm`, desktop falling back to TV) and the terminal one (`narrow`, `wide`); a form's folder name says
which group a screen is in. A native screen written this way, for example the component gallery's list: `gallery/impl/ui/GalleryList.swift` is the
general screen (the TV layout, which the desktop also gets) and `ui/phone/GalleryListPhone.swift` the phone's.

**How far this is proven:** the terminal render is built and tested with it (Mac). The native render with the plugin attached compiles for the
iPhone simulator, with thirteen screens split by form (settings, attributions, title pages, library, search, parental, Common Sense and
five gallery pages; the general file is the TV's layout and `ui/phone` the phone's). Sixteen files that only pick a number or one small
element by form still ask `LocalLayoutStyle`, the main screen and the player among them. Not yet done: pictures of the split screens
compared with before, and a native build on Android and Linux.

`platform/linux/docker-build.sh` runs the refresh too, on this computer before it copies the sources. `smp` and Xcode do not: after
adding or removing such a file by hand, run the refresh, or the build stops and says so.

Two things are not settled. A few platform folders outside `ui` are really the native render's (`source/app/{android,apple,linux}`,
`source/feature/settings/impl/{android,apple,linux}`): the terminal leaves them out by a list in `Package.swift` (`nativeOnly`) until they
move to `ui/<platform>`. And a web render runs in a browser, not on one of these platforms: it needs a platform value of its own, or
none. That is for the web work to settle.

## Where things are

Each feature owns its terminal screens, in `impl/terminal` beside `impl/ui`. A **route** is the only place that makes the presenter;
under it, screens and panels take the state and an event sink, and only draw.

| Feature | Terminal folder | Route | Presenter it draws |
|---|---|---|---|
| Start | `source/feature/start/impl/terminal` | `StartRoute` | `StartPresenter` |
| Add a server | `source/feature/serveradd/impl/terminal` | `ServerAddRoute` | `ServerAddPresenter` |
| Accounts | `source/feature/accounts/impl/terminal` | `AccountsRoute` | `AccountsPresenter` |
| Signed in: the tabs | `source/feature/main/impl/terminal` | `MainRoute` | `MainPresenter` |
| Movies, Shows | `source/feature/library/impl/terminal` | `LibraryRoute` | `LibraryPresenter` |
| Search | `source/feature/search/impl/terminal` | `SearchRoute` | `SearchPresenter` |
| A title's page; a show's episodes | `source/feature/details/impl/terminal` | `TitlePageRoute`, `ShowEpisodesRoute` | `MovieDetailsPresenter` |
| Playing | `source/feature/player/impl/terminal` | `PlayerRoute` | `PlayerPresenter` |
| Credits | `source/feature/settings/impl/terminal` | none yet | |

Around them:

| Folder | Module | What's in it |
|---|---|---|
| `platform/terminal` | `hourglass` | `main.swift`: starts the command |
| `source/app/terminal` | `SharedApp` | What `source/app` is on every platform: the command (`Run`) and the app (`HourGlassApp`) at the top; `wiring/` (what the screens are handed: `TerminalWiring`, `Dependencies`, the data folder); `navigation/` (the back stack, each key's route in `TerminalEntry`, the tabs' lists); `device/` (what this computer is told to be: playback, links, pictures) |
| `source/core/terminalui` | `CoreTerminalUI` | The controls two features share: choices, notices and the key line, the waiting line, and the list of titles with its page and box (`titlelist`) |
| `source/core/outsideplayer/api` | `CoreOutsidePlayerApi` | A player that is another program, as protocols. No mpv in it |
| `source/core/outsideplayer/impl/{apple,linux,windows}` | `CoreOutsidePlayerImpl` | Each platform's way to start one and talk to it |
| `source/core/outsideplayer/mpv` | `CoreOutsidePlayerMpv` | The mpv engine: its rules, its link to the program |
| `source/core/host/api` | `CoreHostApi` | What the app asks of the computer, as protocols |
| `source/core/host/impl/{apple,linux,windows}` | `CoreHostImpl` | Each platform's answer |
| `tests/terminal` | `TerminalTests` | Screens driven as text, with the app's fakes |
| `tests/outsideplayer-mpv` | `CoreOutsidePlayerMpvTests` | mpv's rules, with no mpv |

A list of titles knows cards, not what a title's page is: the app hands the library and search routes the details feature's page and
episodes (`TitleSlots`, in `TabList.swift`), so no feature depends on another's `impl`.

The terminal's forms are a wide and a narrow window (`WindowForm`). `ThreePanels` has a file for each, in `titlelist/wide` and
`titlelist/narrow`; its chooser is written by the build.

## How to add a screen

1. In the feature's `impl/terminal`, write `…Route`: public, takes the presenter's `Instantiator`, its arguments and the navigator, makes
   the presenter with `rememberPresenter { … }.present(navigator:)`, and calls the screen.
2. Write the screen beside it: it takes `state` and `eventSink` (or plain values and closures), draws, and sends events. No presenter,
   no navigator. Shared controls come from `CoreTerminalUI`; what it computes goes in the feature's logic, outside `terminal`, with a test.
3. In `source/app/terminal`: add the presenter's `Instantiator` to `wiring/TerminalWiring.swift`, a case for the key in `navigation/TerminalEntry.swift`, and take the
   key out of `noticeInsteadOf`.
4. Add a test in `tests/terminal` that drives it as text.

## Rules

1. **Logic stays in the app.** A terminal screen draws a presenter's state and sends its events, like any other screen. If a screen needs
   to decide something, that belongs in a presenter or `core/uilogic`, shared with the other platforms.
2. **What differs by system is behind a protocol** in `CoreHostApi` or `CoreOutsidePlayerApi`, handed in by SafeDI (`HostComponent`); tests hand in fakes.

   | Protocol | Job | Mac | Linux | Windows |
   |---|---|---|---|---|
   | `DataFolders` | Where the command keeps its files | Application Support | XDG data folder | AppData |
   | `LinkOpener` | Open a web page | `open` | `xdg-open` | `start` |
   | `HostDevice` | The name and id the server sees | | | |
   | `ProgramFinder` | Find an installed program, such as mpv | | | |
   | `InstallHints` | How to get a program that is missing | `brew install` | the package manager | scoop or choco |
   | `PlayerProcesses`, `PlayerProcess` | Start a player (in a window of its own, or drawing on this terminal), know when it ends, stop it, and say how the player is tied to the command's life (`lifeline`) | `posix_spawn` | `posix_spawn` | `Process` |
   | `PlayerChannels`, `PlayerChannel` | A private place for the control channel; send a line, receive lines, close | Unix socket in a 0700 folder | the same, under `XDG_RUNTIME_DIR` | named pipe |

   The Linux and Windows files are written but not yet built or run there.
3. **Its own data.** The command keeps its database in `gives.robert.hourglass.terminal` and refuses the desktop app's folder, also when
   given with `--data`. Access tokens and PIN hashes are in that database, so a folder the command makes is private to the user. The
   wrong PIN tries are in `pin-tries.json` beside it (`PinTriesFile`): the count and the end of a lock-out, never a PIN.
4. **Owners and child profiles; no timed profiles yet.** A profile under a person with no time limit signs in with its PIN. Its age
   limit is the library's and the server's (`AgeRule`, the rating ceiling), which the terminal runs unchanged; leaving it for the owner
   or adding a server asks for the owner's PIN, as in the app. A profile with the simple or the grid look gets one list, Movies: the app
   gives it Home only, and there is no Home here. Timed profiles are listed and refused: their time is counted from the player's
   reports and holds only while every key goes through the app, and mpv has keys of its own (see "Not there yet"). The limits are
   against the app's screens, not against the computer: whoever has a shell as the same user can read the database.
5. **Tokens never leave the app in an address, an argument or a log.** They reach the player over its control channel.

## Playing: mpv, as a program

The desktop Linux app links mpv in (libmpv, in `swift-multiplatform-video`) and draws the picture itself. The terminal starts the mpv
program and drives it over mpv's control channel (JSON lines).

| Layer | What it is | Differs by system |
|---|---|---|
| `VideoEngine` (`feature/player/api`) | What `PlayerPresenter` talks to; unchanged | No |
| `MpvPlayback` | The rules: engine calls to mpv commands; mpv's replies and events to position, pause, tracks, end. No process, no channel | No |
| `MpvEngine`, `MpvLink` | The thin part: owns the started mpv and its channel, passes lines both ways | No |
| `OutsidePlayer`, `OutsidePlayers` | What the player's screen asks of the engine besides `VideoEngine`: where the picture is, whether the viewer closed it | No |
| `PlayerChannel` | Send a line, receive lines, close | Unix socket on Mac and Linux; named pipe on Windows |
| `PlayerProcess` | Start the player, know when it ends, stop it | One small file per system |

Because `PlayerPresenter` stays in charge, resume, progress reports, watched marks and next episode work as in the app. The rules are
tested without mpv, the screens with a fake process and channel. Another player would be another engine on the same two protocols.

**Where the video is shown.** In mpv's own window (the default), where mpv's keys and seek bar work too; or in the terminal, drawn by
the same mpv in coloured half blocks (`--vo=tct`). Then the app lends its screen to mpv (`terminal.lendScreen()`), draws nothing, and
still takes every key; mpv reads none. Stop takes the screen back once mpv has left it. `--video window|terminal` sets where Enter
plays, Ctrl-T plays the other way, and the last way used is kept until the command ends. About 24 frames a second of a 24-frame clip
were measured, 1.6 to 1.9 MB a second written at 100x30 and 7.8 MB at 200x60, so over ssh it wants a fast line or a small window.

**The sign-in.** A stream's headers go to mpv over the control channel only: never in its arguments, the address or a log. The channel
is in a folder only the user can open, made for that one mpv and removed with it. mpv is started without the user's `mpv.conf` and
scripts, and without youtube-dl, so nothing else is handed the address. So hardware decoding, which is off in mpv unless asked for,
is asked for: `--hwdec=auto-safe` in mpv's window, `auto-copy-safe` in the terminal, where the picture is read back to draw it.

**Ending.** Stop, the end of the video, sign-out, quitting, Ctrl-C and a terminate signal all close mpv (asked first, stopped if it
does not go) and wait for the last report before the command ends. Closing mpv's window is a stop. If the command itself is killed
outright, mpv ends too: on Mac and Linux it holds the reading end of a pipe as a second control connection
(`--input-ipc-client`) and quits when the pipe closes with the command; on Windows a job object is meant to do it (never compiled).
mpv older than that option would not start.

## What it needs

| | To build | To run |
|---|---|---|
| Mac | Swift 6 toolchain, the library repos | mpv to play (`brew install mpv`); a true-colour terminal for video in the terminal |
| Linux | The same | mpv from the package manager; `xdg-utils` for opening links |
| Windows | Does not build yet (see "Not there yet"). Swift for Windows, Visual Studio Build Tools, Git for Windows (its `sh` runs the key scripts) | mpv |

No keys are needed: built with `HG_NO_GEMINI_KEY=1`, "Ask AI", Trakt and Common Sense are off and the rest works.

## Not there yet

**Windows.** The terminal library builds and passes its tests there, and so does this app's own terminal code as far as it has been
reached, but four libraries under the app have no Windows version yet: `swift-multiplatform-http` (its secure socket), `swift-multiplatform-storage`
(files and the secure store), `swift-multiplatform-udp` (sockets) and `grdb-sq` (it needs SQLite's header and library). Before those, small
things stop the build, each with a known fix: `swift-multiplatform` offers `SwiftMultiplatformFoundation` only on Mac and Linux and has one
ambiguous `UUID`; `swift-multiplatform-navigation` always asks for the UI library; SafeDI's ready-made tool has no Windows program (it builds
from source with its `sourceBuild` trait, which needs tools version 6.1 here); and the two key plugins start `/bin/sh`.

Home and continue watching, Settings, parental controls. PINs and profiles cannot be made here yet (that is parental controls), so
the PIN box and the profiles show only over a data folder that already has them. A show's episodes are one list (no season headings or
watched marks: the app's episode shelf has none). The way to show the video is not remembered between runs. Moving a playing title
between the window and the terminal means stopping and playing again. Sharper pictures for terminals with a graphics protocol
(`--vo=kitty`) are not chosen automatically.

**Timed profiles.** The app lets the title that is playing finish when the time is up, and holds the limit by refusing to go back
near the end, to start what does not fit, and to play on; then "Time's up" signs the profile out. Here that needs: mpv started with
its own keys, mouse, on-screen controls, console, media keys and dropped files switched off for such a profile (in `MpvLink`; today
seeking back or looping in mpv's window goes round the app, and `VideoEngineOptions.sessionGoesBack` is not passed on); the time to
pick at sign-in (`AccountsState.timePicker`); "Leave?" before signing out or switching (`MainState.leaveConfirm`); and "Time's up" on
Movies and Shows (`MovieDetailsState.timeUp`; Search has it). Until then `AccountsScreen` refuses them before the PIN is asked.

**The wrong PIN tries.** A lock-out is saved as the time of day it ends, so a clock set forward ends it early; set back, it is never
longer than the longest wait. Deleting `pin-tries.json` starts the count over, which whoever can do can also read the database.
