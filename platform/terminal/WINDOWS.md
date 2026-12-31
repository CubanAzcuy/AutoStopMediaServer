# The terminal command on Windows: where it stands and what is left

`hourglass` does not build on Windows yet. The terminal library does, and its tests pass there. The app stops on four of the libraries
it depends on, which have no Windows code. This page is everything found so far, written so that someone else can pick it up without
repeating the search. It was last tried on 2026-12-30 at commit `7b78bc8` of this branch.

Nothing here is needed for Mac or Linux.

## Summary

| Part | State on Windows |
|---|---|
| `swift-multiplatform-terminal` (the terminal library) | Builds; 41 tests pass, with patch W1 below |
| `swift-multiplatform` runtime | Builds with W1 and W3 |
| `swift-multiplatform-navigation` | Builds with W4 |
| SafeDI (dependency injection, its code generator) | Works with W5 and W6 |
| The app's key plugins | Work with W7 |
| `swift-multiplatform-http` | **Needs a port**: no Windows transport or TLS |
| `swift-multiplatform-storage` | **Needs a port**: files, app folders, crypto, secure store |
| `swift-multiplatform-udp` | **Needs a port**: WinSock |
| `grdb-sq` (the database) | **Needs SQLite for Windows** |
| The app's own Windows files | Written, never compiled |
| First screen, playing through mpv's named pipe | Never reached |

The seven small patches (W1 to W7) were made only in copies inside the test machine. None is committed in any library. Each is a
proposal for the repository it names.

## The machine it was tried on

A Windows 11 ARM64 virtual machine in the SwiftVM app, reached by ssh as host `windows-11` (settings in
`~/Library/Application Support/SwiftVM/ssh_config`). The shell over ssh is PowerShell, which has no `&&`: run one command per call or
separate with `;`. `swiftvm exec` only works while somebody is logged in at the desktop, so ssh was used throughout.

Installed there, by `windows/install-swift.ps1` in this folder (it downloads from the vendors' own addresses, because `winget` could not
read its source over ssh):

| Tool | Version | Why |
|---|---|---|
| Git for Windows | 2.56.1, arm64 | SwiftPM fetches with it; its `sh.exe` runs the key plugins' scripts (W7) |
| Visual Studio 2022 Build Tools | VC tools for ARM64 and x64, Windows 11 SDK 22621 | The linker and the system headers Swift needs |
| Swift | 6.4.4, windows10-arm64 | The version in `.swift-version` |

The script's log goes to `C:\swift-setup-log.txt`; the installers are kept in `C:\swift-setup`. mpv is not installed there.

Folders made in the machine: `C:\work\terminal` (the terminal library and a patched `swift-multiplatform`) and `C:\work\hg` (this app
and patched copies of the libraries). They can be deleted.

## How to try it again

1. Copy the worktree and the library repositories into one folder in the machine, side by side, each under its repository's name.
   Never copy `local.properties`.
2. In PowerShell:

   ```powershell
   $env:SWIFT_MULTIPLATFORM_LOCAL = "C:\work\hg"      # the folder holding the libraries
   $env:COMPOSE_PLATFORM = "terminal"
   $env:HG_NO_GEMINI_KEY = "1"
   cd C:\work\hg\hourglass-terminal
   swift build --product hourglass
   ```

3. To see which library fails by itself, build each one alone: `cd C:\work\hg\<library>; swift build`.
4. The terminal library alone: `cd C:\work\hg\swift-multiplatform-terminal; swift test` (41 tests).

A first build of the terminal library took about 10 minutes in that machine (2 processors, 4 GB).

## The small patches, in the order the build meets them

| | Repository and file | The error, exactly | The fix |
|---|---|---|---|
| W1 | `swift-multiplatform`, `Sources/SwiftMultiplatformRuntime/runtime/Effects.swift` | `'UUID' is ambiguous for type lookup in this context` | One line at file scope: `fileprivate typealias UUID = Foundation.UUID`. Windows' own headers also define a `UUID` |
| W2 | This app, `Package.swift` | `'swift-multiplatform-video': product 'SwiftMultiplatformTvMaterial' required by package ... not found` | Already done here, commit `dfcad2a`: the terminal render no longer asks for the `tile` and video packages |
| W3 | `swift-multiplatform`, `Package.swift` | `'swift-multiplatform-storage': product 'SwiftMultiplatformFoundation' required by ... not found` | That product is added under `#if os(macOS) \|\| os(Linux)`: add `os(Windows)` for that one product |
| W4 | `swift-multiplatform-navigation`, `Package.swift` | `product 'SwiftMultiplatform' required by package ... not found` | Declare the `SwiftMultiplatformNavigationUI` product, its target and its tests only where the UI library exists. In the machine they were removed under `#if os(Windows)` |
| W5 | SafeDI 2.4.6, `Plugins/SafeDIGenerator/FilePathSpelling.swift`, lines 108, 184, 287 | `cannot find 'realpath' in scope` | Upstream: a Windows branch that calls `_fullpath`. In the machine: an added file defining `realpath` as `_fullpath(nil, path, 0)` under `#if os(Windows)` |
| W6 | SafeDI | `Tool SafeDITool is not supported on the target platform` | SafeDI's ready-made generator has no Windows program. It can be built from source: tools version 6.1 in this app's `Package.swift` and `traits: ["sourceBuild"]` on the SafeDI package. That worked. It was not committed because it changes the manifest's tools version for every platform: decide whether to do it for Windows only |
| W7 | This app, `tools/swift/BuildKeysPlugin/plugin.swift` and `tools/swift/GeminiKeyPlugin/plugin.swift` | `The operation could not be completed. The file doesn't exist.` (they start `/bin/sh`), then `tr: command not found` | Under `#if os(Windows)`: the executable `C:\Program Files\Git\bin\sh.exe` with first argument `-l` (a login shell, so `tr` and the rest are on its path). That worked. Not committed: it is shared build tooling |

## The real work: four libraries without Windows code

Found by building each library alone, after the patches above.

### swift-multiplatform-http

- **Error:** `no such module 'SwiftMultiplatformFoundation'`, first in `FakeHttp.swift`. The dependency is declared
  `.when(platforms: [.android, .linux])`.
- **What is missing:** there is an `Http.<platform>.swift` and a `SecureSocket.<platform>.swift` for the other platforms and none for
  Windows.
- **What it needs:** `.windows` added to that condition, and a Windows transport: sockets plus TLS. Two ways: Schannel through
  WinSock (no new dependency, more code), or `FoundationNetworking`'s `URLSession` (less code; check that it can stream, send the
  headers the app sends, and that it is in the Windows toolchain's Foundation).
- **Why it matters first:** everything the app does with a server goes through this library.

### swift-multiplatform-storage

- **Error:** `no such module 'Glibc'` in `Files.swift`.
- **What is missing:** the library has `.apple`, `.linux` and `.android` files only.
- **What it needs:** Windows versions of four things: files, the app's folders (`%APPDATA%`, `%LOCALAPPDATA%`), crypto, and the secure
  store (the Windows Credential Manager, or DPAPI's `CryptProtectData`, is the natural place).

### swift-multiplatform-udp

- **Error:** `cannot find type 'sockaddr'`, `socklen_t`, `in_addr`, `IFF_UP` in `Sockets.swift`.
- **What it needs:** a WinSock version (`import WinSDK`, `WSAStartup`, `SOCKET` handles, `closesocket`, `GetAdaptersAddresses` for the
  list of network interfaces).
- **What uses it:** finding Jellyfin servers on the local network when adding a server. A first Windows version could leave discovery
  out and ask for the address: `ServerAddPresenter` already goes on to the address field when discovery finds nothing.

### grdb-sq

- **Error:** `'sqlite3.h' file not found`, then `could not build C module 'CSQLiteMetadata'`.
- **What it needs:** SQLite itself. Windows has no system SQLite. Either build the SQLite amalgamation (one C file) into the package for
  Windows, or depend on a package that does.
- **Why it matters:** saved servers, accounts and settings are all in this database.

## The app's own Windows code, written and never compiled

| File | Lines | What it does |
|---|---|---|
| `source/core/host/impl/windows/SystemHost.swift` | 69 | The data folder under AppData, opening a link with `start`, the computer's name, finding a program on `PATH` and in Program Files, the install hint for mpv (scoop or choco) |
| `source/core/outsideplayer/impl/windows/SystemPlayer.swift` | 136 | Starting mpv with Foundation's `Process`, the channel to it over a named pipe (`--input-ipc-server=\\.\pipe\NAME`), and a job object (`JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`) so mpv ends with the command. The job object part was added later and is the least sure: whether `BOOL` results come in as `Bool`, and the spelling of `JobObjectExtendedLimitInformation` |

Expect compile errors in both on the first build. Things to check once they compile:

- mpv must not receive the console's Ctrl-C. On Mac and Linux that is done with a process group; on Windows it needs
  `CREATE_NEW_PROCESS_GROUP`, which Foundation's `Process` does not offer directly.
- Video drawn in the terminal starts mpv attached to the console. That path was written for `/dev/tty` and has no Windows version.
- The named pipe must be readable only by the user who made it.

In the terminal library, `SessionWindows.swift` is the console side (raw input, sizes, colours) and is covered by its 41 tests. Not
checked on a real console there: live resize, and how the classic console host draws compared with Windows Terminal.

## Suggested order

1. Land W1, W3 and W4 in their libraries (each is a few lines) and decide W6 and W7 in this app. After that the build reaches the four
   libraries without any local patch.
2. `grdb-sq`: SQLite for Windows. Small, and nothing else in the app starts without a database.
3. `swift-multiplatform-storage`.
4. `swift-multiplatform-http`. The largest piece.
5. Build the app; fix the two Windows files above; first screen in Windows Terminal with an empty `--data` folder.
6. `swift-multiplatform-udp`, or leave discovery out on Windows.
7. Install mpv in the machine; prove the named pipe with the two real-mpv tests in `tests/outsideplayer-mpv` (they need a local test
   server that asks for a header and serves byte ranges; the Mac run used a small Python one).

RexAnywhere's terminal command has a different blocker on Windows: its `CoreWebSocket` has no Windows connection. Porting
`swift-multiplatform-http`'s sockets and TLS would give most of what that needs.

## Rules that held during the search

- The other libraries were never edited: patches lived only in the machine's copies.
- No keys file was copied into the machine, and the builds ran with `HG_NO_GEMINI_KEY=1`.
- Only one build at a time: the machine shares the Mac's processor with every other build.
