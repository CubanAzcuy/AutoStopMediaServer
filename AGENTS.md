# Hour Glass TV: notes for coding agents

An Android TV app (Compose for TV) for Jellyfin and Plex. Package `gives.robert.lgtv`. It was called Looking Glass TV: the package,
`LookingGlassDatabase`, `looking_glass.db` and Plex's client id keep that name, since they hold people's data and sign-ins.
Stack: Compose TV, Metro DI, Circuit-style composable presenters (Molecule only in tests), Navigation3, Jellyfin SDK, our own
Plex client (`sdk/plex`, Ktor), Media3 ExoPlayer, Glide, Haze.

Follow what's here; when unsure, copy how the movie details feature (`feature/moviedetails`) does it.

## Modules

| Folder | What's in it | Package |
|---|---|---|
| `sdk/api` | The server contract: `ApiResult`, `ApiError` at the root; `library/` (`LibraryApi` + its models), `server/`, `user/` | `…lgtv.sdk.api`, `.library`, `.server`, `.user` |
| `core/network` | The app's HTTP, provided by Metro (`NetworkProviders`): one `OkHttpClient`, one Ktor `HttpClient` for JSON APIs | `…lgtv.network` |
| `sdk/jellyfin`, `sdk/plex` | Each server's implementation (`sdk/plex` includes our Plex HTTP client, `…sdk.plex.http`) | `…lgtv.sdk.jellyfin`, `…lgtv.sdk.plex` |
| `data/library` (`api` / `impl`) | `LibraryRepository`: the only way presenters reach titles (the server's `LibraryApi` stays inside it); every list runs through the same rules (`rules/`: age, time; `watching/`: whose resume points). `WatchClock` (`session: StateFlow<WatchSession>`), `EndingReports` | `…lgtv.data.library.api` / `.impl` |
| `sdk/session` | The signed-in user: `SignInManager`, `SessionGraph`, `AccountSession` (who's signed in: inject it), `MediaApis` | `…lgtv.sdk.session` |
| `core/ui/components` | Reusable composables (shelves, boards, glass controls, playback UI) | `…lgtv.ui` |
| `core/ui/glass`, `core/ui/loading` | Glass effects; the loading words (`LoadingPhrases`) | `…lgtv.ui.glass`, `…lgtv.ui.loading` |
| `integrations/trakt` (`api` / `impl`) | Trakt per account: `TraktAccounts` (the link, a state machine: NotLinked → Waiting(code) → Linked; Parental links sub accounts) and `TraktSync` (scrobbles, watched marks, reading watched back; the library's `TraktStep` calls it). Impl: the Ktor client, tokens, `DefaultTrakt`. Key: `trakt.clientId` in local.properties (new Trakt apps have no secret; device-code sign-in sends the id only) | `…lgtv.trakt.api` / `.impl` |
| `integrations/commonsense` (`api` / `impl`) | Common Sense Media ratings: `CommonSenseReview`, `CommonSenseSync`, `CommonSenseRatings`; impl has the typed Apify client and the WorkManager worker (`CommonSenseWorker`: one Apify run for the library, checked every minute). Token: `apify.token` in local.properties | `…lgtv.commonsense.api` / `.impl` |
| `core/ai` (`api` / `impl`) | `LanguageModel` to ask questions; Gemini, Gemma, llama.cpp, downloads in impl | `…lgtv.ai.api` / `.impl` |
| `core/storage` (`api` / `impl`) | `ServerStore` and its models; the SQLDelight database in impl | `…lgtv.storage.api` / `.impl` |
| `core/*` | App plumbing: presenter, navigation, testing | `…lgtv.<name>` |
| `feature/*/api`, `feature/*/impl` | Screens: the route key, then the presenter and screen | `…lgtv.feature.<name>` |

**An outside service is one `integrations/<name>` module pair:** its client, its rules and its
storage use all live there (Common Sense, Trakt), not split into `data/`. `data/` is for the app's
own data (the library, accounts, email).

**api / impl wherever we can.** A module others use is two: `api` (the interfaces and models
they need, nothing else) and `impl` (how it's done, internal where possible). Others depend on
`:x:api`; only the app module depends on `:x:impl` (its Metro bindings). Features already work
this way; so do ai, storage and the integrations.

## File and class layout

- **Variables at the top.** In a class, every property (`val` / `var`, including `by lazy`) goes at the top, right after the constructor, before any
  function. Never declare a property between or after functions.
- **Constants in a `companion object`**, at the top of the class (before its properties):
  `private const val TAG = "…"`, limits, sizes, `listOf(…)` lookups the class uses.
- **Files without a class** (top-level composables and helpers): their constants and values go at
  the top of the file, right after the imports (after the file's `//` intro comment, if any).
- Public constants shared across modules (e.g. `PLEX_TV_BASE`) stay top-level, at the top of the file.
- **Descriptive names, never one or two letters.** Lambda parameters, locals, loop counters and
  drawing math say what they hold (`session`, `server`, `item`, `corner`, `pointX`), not `s`, `e`,
  `t`, `x`, `w`, `hd`. Implicit `it` only in a one-line lambda where the type is obvious. A name
  says what the thing is (not `apiForSession` for "make a client").
- **A folder per presenter.** A module with more than one presenter puts each one's files in its
  own sub-package (moviedetails `details/` + `overview/`); what they share stays at the top.
- **Time is `kotlin.time`.** No `clock: () -> Long` parameters or `System.currentTimeMillis()`.
  A saved timestamp: an injected `kotlin.time.Clock` (default `Clock.System`; tests `TestClock`).
  Elapsed time: `TimeSource.Monotonic` marks or `measureTimedValue` (tests `TestTimeSource`, or
  the test scheduler's `timeSource`).
- **One job per file.** Don't pile setup, error mapping and model conversions into a `…Client.kt`;
  split them (`…Errors.kt`, `…MediaItems.kt`, …) and name files for what's in them.

## Screens

- **`Screen(state, eventSink)`.** A presenter's `present(key, navigator)` returns a `Screen<XState, XEvent>`
  and `XScreen(screen, …)` takes it: draw `screen.state`, send what the user does with
  `screen.eventSink(XEvent.BackPressed)`. Smaller composables get only the state they use, and
  plain `onClick` parameters (or the `eventSink`).
- **State is only data**: no lambdas, no `R.drawable`, no `InteractiveMediaItem`. The screen makes
  those (`rememberInteractive(items) { … }`, an icon for a `DetailsAction`). A line or button whose
  OK is one fixed event may hold that event (`ParentalLine.onOk`). The one exception is the video
  player's handle in `NowPlaying`.
- **One `when` at the top**, like `MovieDetailsScreen`:
  ```kotlin
  when {
      content != null -> XContent(content)
      error != null -> ScreenError("Couldn't load: $error")
      loading != null -> ScreenLoading(loading, hazeState)
  }
  ```
  Loading text comes from the presenter (`LoadingMessage`, null once loaded), always built from
  the injected `LoadingPhrases` (core/ui/loading):
  `phrases.message(Destination.Movies, active.kind.boardAccent())`. Never hard-code loading
  words; add a `Destination` (with its English and Japanese names) for a new screen.
  `ScreenLoading` / `ScreenError` are in core/ui/components `ScreenStatus.kt`; every loading board sits 12dp
  in from the bottom-right corner (`ScreenLoading` does this, don't re-place it).
- **Small, focused composables** (one job each), reusable pieces in core/ui/components. Long screen
  functions are not OK.
- Fonts follow the typography table in `AppTypography.kt` (buttons font for options and labels,
  metadata font for secondary lines).

## Presenters and state

- **A presenter is a composable** (`Presenter<XEvent, XState>`, like Slack's Circuit; full guide in
  `tools/remote/docs/presenters.html`). It runs in the UI's composition: kept values, collected
  flows, effects, `rememberEventSink`, then `return Screen(…)`. No `Internal` class, no `toUiState`.
- **Four lifetimes.** Shown: `StartedEffect`, `StartedOnceEffect`, `WhileSetEffect`,
  `collectAsStateWithLifecycle()`. Back-stack entry: `rememberRetained`, `rememberRetainedScope()`.
  Session: `@SessionCoroutineScope`. App: `@AppCoroutineScope`. Presenters use only the first two.
- **Repositories finish their own saves** in the session's scope (`launchToFinish` when it must land
  even at sign-out), so leaving a screen never cancels one.
- **Change a value, not a job**: `LaunchedEffect(words)` and `StartedEffect(step)` cancel the old work
  themselves. No `Work` enums.
- **Share with** a `remember…` helper (`rememberWatchTime`, `rememberTrackPicks`), or a use case class
  for several calls at once (`LoadDetails`, `FindTitles`); not for a single repository call.
- **Threads** come from `AppDispatchers` (tests: `TestDispatchers`).
- **Tests**: `runPresenter(presenter, navigator, key)` then `running.send(event)` / `running.state`;
  `TestEntry` to cover, show and pop.
- **State is a state machine, wherever it can be.** A thing with stages is a `sealed interface` of
  its states, each holding only what that stage has (`WatchSession.Active(minutesLeft)` /
  `Ended(reason)`; `Loading` / `Failed(message)` / `Loaded(item)`), not flags and nullables that
  can contradict each other (`loading = true` with an `error` set). One `StateFlow` of it, never
  two streams that have to be read together; moves between states happen in one place.
- **What belongs together is one data class, changed with `.copy(…)`** (`ParentalPresenter`'s `Progress`), and the
  screen's state is made from it. No functions inside `present` that pass state around from the side: work out
  what's next in a private function that returns it, and set it where the event is handled. What it returns is plain data
  (`AnswerResult`), without lambdas. A small function for
  one button (`toggleFavorite`) is fine.
- **State grouped into sections** (data classes like `MovieItemInfo`, `DetailsActions`,
  `DetailsSheet`), not one flat list of fields. Remove fields nothing uses.
- **Keyed groups are typealiased Maps with enum keys** (e.g. `DetailsShelves = Map<DetailsShelf, …>`);
  the screen localizes the key.
- **Presenters make the text** (durations via `ui/format/DurationText.kt`: `hoursAndMinutes()`,
  `clock()`; facts and badges via `CardFacts`); screens only draw it.
- Tab presenters under Main are typed `SharedEvents`; tab events extend it.

## Server APIs (`sdk/jellyfin`, `sdk/plex`)

- Every signed-in call goes through the class's `run` helper:
  ```kotlin
  override suspend fun details(itemId: String): ApiResult<MediaItem> = run { session -> … }
  ```
  `run` (one line per API class) calls `JellyfinClient.run` / `PlexClient.run`: reads the session,
  runs on the right thread, turns failures into `ApiError`. Don't write
  `with(client) { val s = sessionProvider(); call(s.baseUrl) { … } }`. Calls before sign-in (the
  `ServerApi`s) use `call(address) { … }`.
- Parse Jellyfin ids with `String.toUUID()` (sdk/api `Ids.kt`).
- **All HTTP comes from core/network, through Metro:** inject `OkHttpClient` (one for the whole app:
  one connection pool and one set of threads for the servers, Trakt, Gemini, downloads, the
  player and Glide) or `HttpClient` (the one Ktor client for JSON APIs; typed `@Serializable`
  request/response classes). Other settings? `okHttp.newBuilder()…build()` (it shares the pool).
  Code built outside the graph takes them as constructor parameters. Never `OkHttpClient()`,
  `HttpClient(OkHttp)` (except core/network's `jsonApiClient` / `downloadClient`), `HttpURLConnection`
  or hand-built JSON. The pool is cleared when the user changes (`SignInManager`).
- Stream URLs carry the server's own identity headers (Jellyfin's `AuthorizationHeaderBuilder`,
  Plex's `requestHeaders()`); never put tokens in URLs or logs.

## Compose: do and don't

How it should look is in [DESIGN.md](DESIGN.md); how focus works, in `docs/focus-and-glass.md`. For a slow screen, use the
jetpack-compose-performance skill.

| Do | Don't |
|---|---|
| Keep state in the presenter, as one data class for what belongs together, changed with `.copy` | Put lambdas, colours or drawables in state |
| Change state in event handlers and coroutines | Change state while composing, or write what was read earlier in the same pass |
| Read what moves (animation, scroll, playback position) where it's drawn: `graphicsLayer { }`, `offset { }`, `drawBehind { }`, or passed on as `() -> Float` / `State<T>` | Read it in a composable's body: that runs it again on every frame |
| Text on the background: `OnBackgroundText` with `rememberOnBackgroundColor()` wherever cards recolour it | `onBackgroundColor()` on a screen with cards: the 450 ms fade recomposes it every frame |
| Lazy items: a primitive `key` and a `contentType`, always | An index or `hashCode()` as key (a row that loops is the exception) |
| Read `LocalContext` and `LocalDensity` once per row | Read them in every item; `BoxWithConstraints` in a list |
| `SideEffect(keys)` for what doesn't wait, `LaunchedEffect` for what suspends | `LaunchedEffect` around a plain call |
| `drawWithCache` for brushes, paths and shaders | Make them on every draw, or add a `Canvas` for decoration |
| Pictures through `RemoteImage` / `rememberRemoteBitmap`, at the size they're shown | `painterResource` for photos |
| Give each composable only what it uses; take `modifier` as the first optional parameter | Pass a whole state down, or write a long screen function |

- **`@Stable`, `@Immutable`, `ImmutableList`:** don't add them. A data class compares its values already, and a list that is the same object is skipped.
- **Fewer recompositions isn't the goal**, smooth frames are. Measure the `benchmark` build, never a debug one.
- Focus requests inside lazy items wait a frame (`withFrameNanos { }`) first.

**What to use**

| For | Use |
|---|---|
| Controls and text | `androidx.tv.material3` and core/ui/components, never the phone's `androidx.compose.material3` |
| Glass | `hazeGlass` and `GlassStyle` from core/ui/glass, or a ready part (`GlassButton`, `GlassCard`, `GlassSheet`, `TabTray`) |
| Screens and moving between them | `Presenter`, `Screen` and `Navigator`, over Navigation3 |
| Dependencies, HTTP, database | Metro, the shared Ktor / OkHttp clients, SQLDelight |
| Video | Media3 ExoPlayer |

## Working on this repo

- Build and install on both devices after each change: `./gradlew :androidTvApp:installDebug`
  (one APK per CPU type: armeabi-v7a, arm64-v8a, x86_64 for the emulator).
- **Don't drive the SHIELD** (its address is `shield.address` in local.properties): no launching, key presses or screenshots unless
  asked at that moment. Installing builds and reading logcat / `dumpsys` is fine. The emulator
  (emulator-5554) can be driven for testing.
- Commit only when asked.
- `core/ai` builds llama.cpp from a git submodule (`core/ai/impl/src/main/cpp/llama.cpp`, pinned to a
  release tag). After cloning: `git submodule update --init`. Its native code is always built
  optimised (a debug llama.cpp is unusably slow).
- **Tests use the shared fakes** in `core/testing` (`testImplementation(project(":core:testing"))`):
  `FakeLibraryRepository(FakeLibraryApi(details = …, home = …))`, `TestSession`, `FakeWatchClock`.
  Set only the answers a test needs (unset calls fail the test); never write another library fake
  in a feature.
