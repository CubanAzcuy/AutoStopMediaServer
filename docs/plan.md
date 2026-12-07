# Looking Glass TV plan

Living plan for the Android TV client. Newest decisions first in each section.

---

## Done

- Module layout: `feature:*:api` / `feature:*:impl`, `:sdk` facade over `:server:jellyfin` and `:server:plex`, `:support:*`.
- Presenters (Molecule, Cash App style) with unit tests on every screen; Paparazzi screenshots.
- Glass UI kit (`:core:glass` drawing, `core/ui/components/.../ui/glass` components), tab tray with search wipe and voice.
- **Dependency injection: Metro 1.5.2.**
  - `AppGraph` (`androidTvApp/.../di/AppGraph.kt`), built once in `LookingGlassApplication`.
  - Presenters contribute themselves: `@ContributesIntoMap(AppScope::class) @ClassKey(X::class) @Inject`.
    `Presenter` carries `@DefaultBinding<Presenter<*, *>>`, so no `binding<>()` boilerplate.
  - Routes: `rememberPresenter<XPresenter>()` (via `LocalPresenterFactory`). Tests still construct presenters directly.
  - `MediaSdkFactory` is bound with `@ContributesBinding`; the add-server presenters take it instead of a lambda.
  - Metro must be applied **after** the Android plugin in each `plugins {}` block (AGP 9 built-in Kotlin).

---

## Roadmap: major features still to build

Status today: Server Add is a real screen (used as the glass test bed); Home, Movies, Shows, Music and Search
are 10-line stubs; Server Select and User Select are placeholders. Nothing talks to a real server from the UI yet.

| # | Feature | What it means | Depends on |
|---|---|---|---|
| 1 | **Accounts & persistence** | Real connect, Quick Connect / Plex PIN, save servers + tokens, user select with avatars, switch server/user | — |
| 2 | **Images** | Coil 3 on our OkHttp client, server image URLs (poster, backdrop, logo, thumb), blurhash placeholders, memory/disk cache; screens show server backdrops with `BackgroundImage(bitmap)` | 1 |
| 3 | **Browse** | Home rows (Continue Watching, Next Up, Latest per library), library grids with paging, sort/filter | 1, 2 |
| 4 | **Item detail** | Movie and series pages, seasons/episodes, cast, versions, watched/favourite | 3 |
| 5 | **Playback** | Multi-engine player + selector (section 3), resume points, progress reporting to the server, skip intro/credits, next-up, trickplay | 4 |
| 6 | **Search** | Real search across libraries (the tray field + voice already exist) | 1, 2 |
| 7 | **Preferences** | Record plays, turn on the regression, per-category/per-film defaults incl. engine (section 4) | 5 |
| 8 | **Settings** | Servers, users, playback defaults, engine, subtitles style, about | 1 |
| 9 | **Music** | Albums/artists/tracks, background audio via Media3 `MediaSessionService`, mini player | 2, 5 |
| 10 | **Trakt** | Scrobble and sync watched (`:integrations:trakt` exists; Seerr dropped 2026-11-22) | 4, 5 |
| 11 | **Voice commands** | Parser on top of the recogniser: "play X with English subs" (section 5) | 5, 6 |
| 12 | **Release engineering** | Signing, ABI splits, baseline profile, crash reporting, app updates for sideloaded installs; remove the placeholder posters in `core/ui/glass/res/drawable-nodpi`; every bundled asset gets an `ArtCredits` entry | — |

Suggested order: 1 → 2 → 3 → 4 → 5, then 6 and 8 in parallel, then 7, 9, 10, 11. 12 runs alongside from 5 on.

### UI elements: have vs need

Have (in `core/ui/glass`): tab tray with selected/focused pills (`ToggleGroup`, `TabTray`, `glassPill`),
search field with voice + glow, `GlassButton`, `CircleGlassButton` + icons, `SidePanel` (4 sizes),
`PlaybackBar` (morphing play/pause), `ToggleGroup` (the tray without search, used for any set of tabs), `BackgroundImage` / `GeometricBackground`, `GlassSlider`.

Need, by feature:

| Element | For | Notes |
|---|---|---|
| Poster card (2:3) | grids, rows | focus lift + glass title plate, watched tick, progress bar |
| Landscape card (16:9) | Continue Watching, episodes | progress bar, "S2 · E5", time left |
| Row (shelf) with header | Home, detail | `LazyRow`, `focusRestorer` per row, pivot scrolling so focus stays put |
| Grid | libraries | `LazyVerticalGrid`, paging, keeps focus on return from detail |
| Hero banner | Home, detail | backdrop + logo crossfading with the focused item |
| Badges / chips | detail, cards | 4K, DV, HDR10, Atmos, rating, year, runtime |
| Detail action row | detail | Play / Resume / Restart / Trailer / Watched / Favourite (`GlassButton` variants) |
| Season tabs + episode list | series | season `ToggleGroup`, episode landscape cards |
| Version / track picker | detail, player | `SidePanel` list with `glassPill` rows |
| Player overlay | player | seek bar with trickplay thumbnails, times, title, `PlaybackBar`, buffering, error card |
| Skip intro / next-up card | player | timed glass card, countdown |
| Avatar tile | user select | image or initials, focus ring |
| Code / PIN display | sign-in | big Quick Connect / Plex PIN code, QR to the link |
| Settings rows | settings | label + value, switch, choice → `SidePanel` |
| Dialog | everywhere | glass confirm dialog, focus trapped (`onExit = cancelFocusChange`) |
| Loading / empty / error states | everywhere | shimmer placeholders, empty message, retry button |
| Toast | everywhere | short glass message (e.g. "Saved for Movies") |
| Mini player | music | glass bar with art, title, play/pause |
| Track row | music | number, title, duration, focused highlight |

---

## 1. Backend parity (next)

Wire Server Add to real `connect`, then Quick Connect (Jellyfin) / PIN (Plex), then users and libraries.
Test against a real server of each kind. Move `PreferenceRepository` / SQLDelight / WorkManager into the graph.

## 2. Real screens

Library grids, search results, item detail, and a version picker that reads `MediaVersion`.

## 3. Playback: multi-engine with a provider selector  ← new

### Goal

Play every item with the best engine for it, let the user pick an engine per item/category, and switch
engines mid-stream without losing position. Built the same way as every other screen: **presenter + Compose,
engines injected by Metro**.

### Engines and the libraries behind them (verified on Maven, 2026-11-10)

| Engine | Use it for | Library | Version | Notes |
|---|---|---|---|---|
| `EXO` | Default. Hardware decode, Dolby Vision, HDR, passthrough | `androidx.media3:media3-exoplayer` (+ `-ui`, `-datasource-okhttp`) | 1.11.1 | Google Maven |
| `EXO` + FFmpeg audio | DTS / TrueHD / AC3 when the TV can't decode them | `org.jellyfin.media3:media3-ffmpeg-decoder` | 1.9.0+1 | Jellyfin's prebuilt. **Must match the Media3 minor version**, so pin Media3 to 1.9.x while using it, or wait for a 1.11 build |
| `EXO_ASS` | Styled ASS/SSA subtitles (anime) on ExoPlayer | `io.github.peerless2012:ass-media` | 0.5.1 | libass for Media3, replaces any hand-written JNI/overlay |
| `MPV` | Exotic containers/codecs, perfect ASS, power users | `dev.jdtech.mpv:libmpv` | 1.0.0 | Findroid's libmpv build (a Jellyfin client). FFmpeg + libass inside |
| `VLC` | Fallback for anything the others fail on | `org.videolan.android:libvlc-all` | 3.7.7 | 4.0 is still EAP; stay on 3.x |

Dropped from the pasted research, with reasons:
- **FFmpegKit**: retired; the artifacts were removed from Maven Central (404). The "extract subs first" job is
  not needed: `ass-media` and mpv both read embedded ASS tracks directly.
- **ijkplayer** (any fork): unmaintained (newest releases 2021–2024). mpv already *is* an FFmpeg player.
- **`mpvKt` artifact**: does not exist on Maven; mpvKt is an app, not a library.
- A separate **FFmpeg engine**: covered by mpv (and by the FFmpeg audio decoder inside Exo).

Licensing: libmpv and libvlc are LGPL/GPL builds, libass is ISC. Fine for a personal/sideloaded app;
review before any store release.

### Modules

```
:player:api            PlaybackEngine, PlayerEngine (contract), PlayerState, EngineCapabilities
:player:exo            ExoEngine (+ ffmpeg audio, + ass-media)        @ContributesIntoMap
:player:mpv            MpvEngine                                       @ContributesIntoMap
:player:vlc            VlcEngine                                       @ContributesIntoMap
:feature:player:api    Player(itemId, versionId) NavKey
:feature:player:impl   PlayerPresenter, EngineSelectorPresenter, PlayerScreen, EngineSelector (glass)
```

Engines are separate modules so the heavy native libraries (mpv, VLC) can be left out of a build
(product flavor `lite` = Exo only, `full` = all) without touching feature code: the graph simply has fewer
map entries, and the selector only lists what is bound.

### The engine contract (`:player:api`)

```kotlin
enum class PlaybackEngine { EXO, EXO_ASS, MPV, VLC }

interface PlayerEngine {
    val kind: PlaybackEngine
    val state: StateFlow<PlayerState>          // position, duration, buffering, playing, tracks, error
    suspend fun prepare(source: PlaybackSource) // url, headers, start position, chosen tracks
    fun play(); fun pause(); fun seekTo(ms: Long)
    fun selectAudio(id: String?); fun selectSubtitle(id: String?)
    fun release()

    /** The engine's own video view (SurfaceView, VLCVideoLayout, mpv surface). Compose hosts it with AndroidView. */
    fun createVideoView(context: Context): View
}

fun interface PlayerEngineFactory { fun create(): PlayerEngine }

/** What an engine can do, so the presenter can pick one automatically. */
data class EngineCapabilities(val dolbyVision: Boolean, val assSubtitles: Boolean, val audioPassthrough: Boolean, ...)
```

Each engine module contributes a factory:

```kotlin
@ContributesIntoMap(AppScope::class)
@EngineKey(PlaybackEngine.MPV)          // @MapKey enum key
@Inject
class MpvEngineFactory(private val app: Application) : PlayerEngineFactory { ... }
```

and the player feature injects `Map<PlaybackEngine, PlayerEngineFactory>`.

### Choosing the engine (pure Kotlin, unit-tested)

`EngineChooser.choose(item, version, prefs, available)` in order:
1. **User override** for this item (from the selector).
2. **Per-film**, then **per-category** saved preference (new `engine` column in the SQLDelight prefs tables;
   same override rules as audio/subtitles today).
3. **Auto rule:**
   - Dolby Vision or HDR10+ version → `EXO` (MediaCodec is the only path that keeps DV on the SHIELD).
   - ASS/SSA subtitle chosen → `EXO_ASS`, or `MPV` if the container/codec is not Exo-playable.
   - Codec/container Exo can't play (from `DeviceVideoCaps` + the version's codecs) → `MPV`, then `VLC`.
   - Otherwise → `EXO`.
4. Only engines present in the map are considered.

### Presenters

**`PlayerPresenter`** (`Presenter<PlayerEvent, PlayerUiState>`)
- Inputs: `MediaSdk` (stream URL + headers for the version), `EngineChooser`, engine factory map,
  `PreferenceRepository`, a `ThroughputMonitor`.
- State machine:

```
 Idle ─► Resolving (stream URL, tracks) ─► Preparing(engine) ─► Ready ─► Playing ⇄ Paused
                                              │                                │
                                              └──── Failed(reason) ◄───────────┘
 SwitchEngine(new): capture position ─► release old ─► Preparing(new) at position ─► Ready
```

- Events: `Play`, `Pause`, `Seek`, `SelectAudio`, `SelectSubtitle`, `OpenEngineSelector`, `SwitchEngine(engine, remember: Scope)`, `Back`.
- On failure while preparing, it tries the next engine from the chooser once (Exo → MPV → VLC) and says so in the UI.
- On completion it calls `PlaybackRecorder.onFilmCompleted` (feeds the preference regression, section 4).

**Preparation budget** (from the pasted "buffer time" idea, adjusted):
- Engines that need setup time (mpv cache, track probing) get a deadline: `withTimeout(budget)`.
- `budget` comes from **measured throughput** (Media3 `DefaultBandwidthMeter` / bytes per second over the first
  request), not `linkDownstreamBandwidthKbps`, which is unreliable over Ethernet on TVs.
- `budget = clamp(bufferTargetBytes / throughput × 0.8, 0.8 s, 5 s)`. On timeout: fall back to the next engine.

**`EngineSelectorPresenter`**
- Lists bound engines with: available yes/no, why it's recommended ("Dolby Vision", "styled subtitles"), current.
- Lets the user pick **for this item** / **for this category** / **just this time**; saves through `PreferenceRepository`.
- Emits the choice to `PlayerPresenter` as `SwitchEngine`.

### Compose

- `PlayerRoute` → `rememberPresenter<PlayerPresenter>()`, as for every screen.
- `PlayerScreen(state, sink)`:
  - Video: `AndroidView(factory = { engine.createVideoView(it) })`, keyed on the engine so a switch rebuilds it.
  - Loading: glass card over black with the step ("Finding stream", "Starting mpv"), cross-fades to video.
  - Controls: the existing `PlaybackBar` (morphing play/pause), seek bar, and a **glass side panel** (`SidePanel`)
    for audio, subtitles and **Engine** (the selector), using `glassPill` for selected/focused rows.
  - D-pad: OK toggles controls; LEFT/RIGHT seek when controls are hidden; BACK closes the panel, then controls, then exits.
- Paparazzi: selector panel (each engine state), loading, error. Presenter tests with a `FakePlayerEngine`.

### Steps

1. `:player:api` + `EngineChooser` + tests (no native code yet).
2. `:player:exo` with Media3 1.11.1; `PlayerPresenter` + `PlayerScreen` end-to-end on Exo only.
3. Engine selector panel + per-item/per-category saving (SQLDelight migration adds `engine`).
4. `:player:mpv` (`dev.jdtech.mpv:libmpv`), then `:player:vlc` (`libvlc-all` 3.7.7).
5. `EXO_ASS` via `ass-media`; FFmpeg audio via Jellyfin's decoder (resolve the Media3 version pin first).
6. Engine switch mid-stream, auto-fallback, throughput budget.
7. ABI filters (`arm64-v8a`, `armeabi-v7a`), per-ABI + universal APKs, optional `lite` / `full` flavors.
   Test on one box of each ABI (SHIELD for arm64; a Google TV Streamer, Onn or Fire TV for 32-bit).

### Target devices and ABIs

Android TV / Google TV / Fire TV boxes split into two ABIs. Most run a **32-bit system on 64-bit chips**,
so a 64-bit-only build would not install on them.

| ABI | Devices (examples) |
|---|---|
| `arm64-v8a` | NVIDIA SHIELD TV Pro, Ugoos AM9 Pro, BuzzTV PowerStation 6 |
| `armeabi-v7a` | Google TV Streamer, Fire TV Cube 3 / Stick 4K Plus, Onn 4K / 4K Pro, Mi Box S 2, Homatics R 4K Plus, TiVo Stream 4K, Formuler Z12 |

(Apple TV and Roku are not Android; out of scope.) Our emulators are `arm64-v8a`; no x86 build is needed.

Every engine library ships both ABIs (checked inside the AARs, 2026-11-10). Native size per ABI:

| Library | arm64-v8a | armeabi-v7a |
|---|---|---|
| libVLC 3.7.7 | 52.7 MB | 38.6 MB |
| libmpv 1.0.0 | 23.8 MB | 21.6 MB |
| ass-media 0.5.1 | 4.1 MB | 2.8 MB |
| Jellyfin FFmpeg decoder 1.9.0+1 | 1.4 MB | 1.3 MB |
| **All engines (in the APK, compressed)** | **~36 MB** | **~32 MB** |

Build setup:
- `ndk { abiFilters += listOf("arm64-v8a", "armeabi-v7a") }`: drops the x86 libraries the AARs also carry.
- ABI splits for sideloading: one APK per ABI (~40 MB each with all engines) plus a universal APK (~75 MB)
  for "just install it". An App Bundle does the split automatically if we ever publish to a store.
- A 64-bit chip running a 32-bit system reports only `armeabi-v7a` in `ro.product.cpu.abilist`; install the
  v7a or universal APK there.
- The 32-bit boxes are mostly Amlogic S905X4 / MediaTek class: decode through MediaCodec (Exo) by default and
  treat mpv/VLC software decoding as a fallback, not the default, on those.
- libVLC is the biggest piece; if size matters, `lite` = Exo + ass-media + FFmpeg audio (~8 MB native),
  `full` adds mpv and VLC.

### Open questions

- Dolby Vision P7 → P8.1 conversion (existing stub) only applies to the Exo path; do we hide DV versions when
  another engine is forced?
- Do we want `full` as the only build (simpler) or keep `lite` for the emulator / quick installs?

## 4. Preferences

Call `PlaybackRecorder.onFilmCompleted` at the end of playback, then turn on the regression. Per-category and
per-film settings already exist in the database; the engine choice joins them (section 3).

## 5. Voice

Phase 1: `SpeechRecognizer` (done in search) + a command parser. Phase 2: Vosk offline. Phase 3: optional companion-phone LLM.
