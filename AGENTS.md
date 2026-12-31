# Hour Glass: notes for coding agents

A home media app for Jellyfin and Plex servers, for phones, TVs, tablets, Mac and Linux, written in Swift with Swift Multiplatform
(Compose written in Swift). Signed in, it shows Home, Movies, Shows, Search (with AI), details and the player, over glass.
App id `gives.robert.hourglass`.

The work here is the Swift app: `source/`, `tests/`, `platform/`, `tools/swift/`. The Kotlin app it is ported from (`androidTvApp`,
`core`, `data`, `feature`, `integrations`, `sdk`) stays in the tree until the Swift one can replace it. Don't change it. Read it as the
reference: same names, same order, same behaviour (its own notes: `git show main:AGENTS.md`).

Follow what's here; when unsure, copy how the search feature (`source/feature/search`, `tests/search`) does it.

## Modules

Declared in `Package.swift`. A build is a render on a platform. The render is what draws: `native` (a folder `ui`) or `terminal` (a
folder `terminal`); both folders are left out of the logic tests. The platform is where it runs: `android`, `apple`,
`linux`, `web` (the native screens in a browser) and `windows` hold what only that platform needs, also inside a render's folder (`ui/linux`). A form (phone, TV, desktop) is
picked while running, by one chooser per screen, falling back to the general screen. `platform/terminal/README.md` has the table.
After adding or removing a platform's own version of a file or a form's version of a screen, run `tools/swift/screen-fallback/refresh`.

What differs by platform is a protocol in a module without platform imports, named after what the app wants; each platform's folder
implements it, and only there are GRDB, JavaScriptKit and the like imported. `Package.swift` and `source/app/<platform>` choose. No `#if`
in shared code for it, and no interface for what doesn't differ.

| Folder under `source/` | Module | What's in it |
|---|---|---|
| `sdk/api` | `SdkApi` | The server contract: `ApiResult`, `ApiError`, `ServerApi`, `LibraryApi` and their models. No dependencies |
| `sdk/plex`, `sdk/jellyfin` | `SdkPlex`, `SdkJellyfin` | Each server's implementation |
| `sdk/session` | `SdkSession` | The signed-in user: `SignInManager`, `SessionGraph`, `AccountSession` |
| `core/basics` | `CoreBasics` | What differs below everything: Foundation's few uses (on web FoundationEssentials and `Intl`), `ServiceKeys` |
| `core/navigation`, `core/presenter` | `CoreNavigation`, `CorePresenter` | Screens, moving between them, presenters and their effects |
| `core/uilogic` | `CoreUILogic` | UI values and plain functions, tested without a screen |
| `core/ui` | `CoreUI` | Glass, controls, shelves, theme, icons drawn by hand |
| `core/terminalui` | `CoreTerminalUI` | The terminal render's shared controls: choices, notices, the list of titles with its page |
| `core/host/api`, `impl` | `CoreHostApi`, `CoreHostImpl` | Terminal: what the app asks of the computer (data folder, browser, programs), per platform in impl |
| `core/outsideplayer/api`, `impl`, `mpv` | `CoreOutsidePlayerApi`, `…Impl`, `…Mpv` | Terminal: a player that is another program; starting it per platform in impl; the mpv engine |
| `core/storage/api`, `impl` | `CoreStorageApi`, `CoreStorageImpl` | The stores; the database in impl (GRDBSq, `.sq` files), the browser's storage in web |
| `core/ai/api`, `impl` | `CoreAiApi`, `CoreAiImpl` | `LanguageModel`; Gemini in impl |
| `data/account/api`, `impl` | `DataAccountApi`, `DataAccountImpl` | Accounts, PINs, sub accounts |
| `data/library/api`, `impl` | `DataLibraryApi`, `DataLibraryImpl` | `LibraryRepository`: the only way presenters reach titles, with the age and time rules; `WatchClock` |
| `feature/start`, `accounts`, `serveradd` | `Feature…Api`, `Feature…Impl` | Starting up and signing in |
| `feature/main`, `home`, `library` | `Feature…Api`, `Feature…Impl` | The signed-in shell, Home, the Movies and Shows lists |
| `feature/search`, `details`, `player` | `Feature…Api`, `Feature…Impl` | Search, a title's pages, playing |
| `feature/gallery` | `FeatureGalleryApi`, `FeatureGalleryImpl` | Component tests, opened from Settings: a demo page per part of the app's UI |
| `app` | `SharedApp` | Wiring: the SafeDI tree, navigation, what each platform hands in |

`tools/swift/GeminiKeyPlugin` writes the Gemini key from `local.properties` or `GEMINI_API_KEY` into the build folder.
`tools/swift/BuildKeysPlugin` does the same for Trakt (`trakt.clientId`, `trakt.clientSecret`) and Common Sense (`apify.token`),
and for the address that emails the "bad ending" reports (`reports.email`, `reports.gmailAppPassword`).

A feature is two modules: `api` is the key that opens it, for other features; `impl` is its presenter, state, events and, in `ui`, its
screen. Only the app depends on an `impl`. An outside service is one `integrations/<name>` module pair; `data/` is for the app's own data.

## Build and test

`smp` is `swift-multiplatform`, from the `swift-multiplatform-tools` repo. Run it from the repo root. Builds on one computer take
turns through a lock, so a build may wait: use a long timeout. Never delete `.build`.

```sh
# All logic tests, without a phone or a key. HG_TESTS builds only some test targets and what they need.
HG_NO_GEMINI_KEY=1 lockf -k ~/Library/Caches/sm-build.lock env SWIFT_FLAGS="-j 3" smp test
HG_NO_GEMINI_KEY=1 HG_TESTS=FeatureSearchTests,SdkPlexTests lockf -k ~/Library/Caches/sm-build.lock env SWIFT_FLAGS="-j 3" smp test
# Android
lockf -k ~/Library/Caches/sm-build.lock env SWIFT_FLAGS="-j 3" smp android build
# Linux, in a Docker container: build (the default), test, shot or shell
platform/linux/docker-build.sh
# iPhone, iPad, Apple TV, Mac: after a change in project.yml, make the Xcode project again, then build it in Xcode
cd platform/ios && xcodegen generate
```

The logic tests leave out every `ui` folder and `CoreUI`: build for a platform to check screens.

## Code

- One job per file; name it for what's in it. Ported from Kotlin: the same file name with `.swift`, and keep comments that still hold.
- Properties and constants at the top of a type or file, before any function.
- No functions inside functions. Descriptive names, never one or two letters.
- Stages are enums with associated values, not flags and optionals that can contradict each other.
- Structs for data, `Equatable, Sendable`. What other modules need is `public` with a `public init`.
- Dependencies by SafeDI (`@Instantiable`, `@Received`).
- Time is `Duration` and injected clocks or closures, so tests can set it.
- Platform and render by compile conditions or folders (platform: `android`, `apple`, `linux`, `windows`; render: `ui`, `terminal`), never run-time checks. Everything must compile for Android,
  Apple and Linux: Foundation only where the module already uses it, no one-platform API outside those folders.
- HTTP only through `SwiftMultiplatformHttp`. `ApiResult` calls never throw; store and account calls are `async throws`.
- Stream URLs carry the server's own identity headers (Jellyfin's `AuthorizationHeaderBuilder`,
  Plex's `requestHeaders()`); never put tokens in URLs or logs.
  (In Swift, Jellyfin's is `requestHeaders(accessToken:)`.) Picture URLs carry no token either.
- Keys and secrets: never read, print or copy `local.properties`. The repo is public: no keys, tokens, email addresses, real server
  addresses or people's names in code, tests, logs or commit messages (tests use made-up values like `media.example`).

## Screens and presenters

- A presenter's `present(navigator:)` runs in the UI's composition and returns `Screen(state, eventSink)`. The screen draws the state and
  sends what the user does to `eventSink`.
- State is only data: no closures, no pictures made for drawing. What belongs together is one struct; work out the next one with a
  `copy`-style function and set it where the event is handled. Don't make two streams that must be read together.
- Lifetimes: while shown (`StartedEffect`, `StartedOnceEffect`, `WhileSetEffect`) or the back-stack entry (`rememberRetained`). An
  effect keeps the closure from when its key was last set: what it captures is part of its key.
- `observe…` functions return an `AsyncStream` whose first element is the current value.
- Repositories finish their own saves, so leaving a screen never cancels one.
- Presenters make the text, loading words included (`LoadingPhrases`); screens only draw it.

## UI

How it should look is in [DESIGN.md](DESIGN.md); how focus works, in `docs/focus-and-glass.md` (both written for the Kotlin app; the
looks and the rules hold). For a slow screen, use the swift-multiplatform-performance skill.

- Two layouts, chosen in one place (`LocalLayoutStyle`): phone (a narrow window that isn't a TV) and TV (a TV, tablet, Mac, wide
  window). `LocalDeviceKind` and `LocalInputStyle` only choose sizes and focus or touch.
- A press is shown by `pressIndication()` passed as `indication:`. Never make a modifier come and go, or change, with the pressed state,
  and keep a modifier chain's shape between recompositions.
- Read what moves (animation, scroll, playback position) where it's drawn, not in a composable's body.
- Lazy items: a stable `key` and a `contentType`, always.
- `FlowRow` with a `for` loop draws nothing; `Row` and `Column` with `for` and `key(...)` work. No weights inside `horizontalScroll`.
- Icons are drawn (Canvas paths), as `GlassIcons.swift` does.

## Tests

- Port the Kotlin tests and test every behaviour. Screens are not tested here, so keep logic out of `ui`.
- The shell's features share fakes in `tests/shell-fakes` (`FeatureShellFakes`).
- Never rely on one fixed pause for something that should happen: wait for the condition (`state(where:)`, `settle(until:)`,
  `waitUntil`). A pause is only for asserting that something did not happen.

## Working on this repo

- **Don't drive the SHIELD** (its address is `shield.address` in local.properties): no launching, key presses or screenshots unless
  asked at that moment. Installing builds and reading logcat / `dumpsys` is fine. The emulator
  (emulator-5554) can be driven for testing.
- Commit only when asked.
