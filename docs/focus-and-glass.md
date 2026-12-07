# Focus, the D-pad, and Glass on Android TV

How the remote moves focus around a Compose TV screen, why the tray behaved the way it did,
and how the glass effect is drawn on each Android version.

---

## 1. The remote is just arrow keys

A TV remote has no pointer. It sends key events:

```
            ┌─────┐
            │ UP  │
     ┌──────┼─────┼──────┐
     │ LEFT │ OK  │RIGHT │      OK   = DPAD_CENTER (or ENTER)
     └──────┼─────┼──────┘      BACK = system back
            │DOWN │
            └─────┘
```

Exactly **one** node on screen has focus at a time. Arrow keys ask Compose to
*move* focus, OK "clicks" the focused node, BACK goes to the `BackHandler`.

```
  key press ──► focused node gets onKeyEvent first
                   │ not handled
                   ▼
              FocusManager.moveFocus(direction)
                   │
                   ▼
              2D search for the best candidate in that direction
                   │
                   ▼
              old node: onFocusChanged(isFocused=false)
              new node: onFocusChanged(isFocused=true)
```

---

## 1b. The general Android TV picture (Views and Compose)

Android has always had D-pad focus, long before Compose. The model is the same in both:

```
  Remote ──IR/BT──► Linux input ──► InputDispatcher ──► the focused WINDOW
                                                          │
                                         ViewRootImpl gets KeyEvent(DPAD_RIGHT)
                                                          │
                     ┌────────────────────────────────────┴──────────────┐
                     │ 1. IME first (if a keyboard is up, it may eat it) │
                     │ 2. the focused View / Compose node: onKeyEvent    │
                     │ 3. unhandled? ─► focus search in that direction   │
                     └───────────────────────────────────────────────────┘
```

**Exactly one thing is focused per window.** "Focus search" answers one question:
*from the focused thing's rectangle, which focusable rectangle is "best" in direction D?*

### How it knows up from down: it is geometry, not order

There is no list. Every focusable item is a rectangle on screen. For RIGHT:

```
            candidates must be to the RIGHT of the focused rect's right edge
                                 │
   ┌───────┐                     ▼
   │ FOCUS │──────────►  ┌─────┐            ┌─────┐
   └───────┘   beam      │  A  │            │  B  │      A wins: in the beam, closest
     ║║║║║║║ (the        └─────┘            └─────┘
     ║║║║║║║  focused                 ┌─────┐
     ║║║║║║║  rect's                  │  C  │            C is right-ish but outside the
               height                 └─────┘            beam → loses to anything in it
```

The rule (`FocusFinder` in Views, `TwoDimensionalFocusSearch` in Compose):
1. Keep only candidates that lie **in the direction** (RIGHT: their left ≥ my right, roughly).
2. Prefer candidates that **overlap the "beam"**: the band you get by extending the
   focused rect in that direction (for LEFT/RIGHT, its vertical span; for UP/DOWN, its horizontal span).
3. Among those, the smallest **major-axis distance** (how far along the direction) wins,
   with **minor-axis offset** (how far off-centre) as a weighted tie-breaker.

UP and DOWN are the same thing rotated 90°. So "focus jumped somewhere weird" is nearly
always a geometry question: something invisible but focusable, two targets stacked,
or the item you wanted is not in the beam.

### Overriding the geometry

| Need                               | Views                         | Compose                                  |
|------------------------------------|-------------------------------|------------------------------------------|
| Grab focus in code                 | `view.requestFocus()`         | `FocusRequester` + `.focusRequester(r)`, then `r.requestFocus()` |
| Force "RIGHT from here goes to X"  | `android:nextFocusRight="@id/x"` | `focusProperties { right = xRequester }` |
| Choose child when entering a group | `ViewGroup.onRequestFocusInDescendants` / `focusSearch` override | `focusProperties { onEnter = { … } }` |
| Remember last child in a group     | Leanback `BrowseFrameLayout` tricks | `focusRestorer()`                    |
| Keep focus inside (dialogs, panels)| `descendantFocusability`, `focusSearch` override | `focusProperties { onExit = { cancelFocusChange() } }` |
| Not focusable                      | `focusable=false`             | `focusProperties { canFocus = false }`   |

### What a `FocusRequester` actually is

A remote control for **one** focus target. It has no position and no look; it is a handle:

```
  val r = FocusRequester()           // a handle, not yet attached

  Modifier
    .focusRequester(r)               // attach: "r means the next focus target below me"
    .clickable { }                   // ◄── the focus target r now points at

  r.requestFocus()                   // "move focus there now" (from code, not from the D-pad)
```

The D-pad never uses requesters; it uses geometry. Requesters are for *code* deciding where
focus goes: on screen open, when entering a group (`onEnter`), after closing a panel,
or when restoring (`focusRestorer(fallback)`).

---

## 2. Focus targets: what can receive focus

A **focus target** is a node in the modifier chain that can hold focus. These create one:

| Modifier            | Creates a focus target? |
|---------------------|-------------------------|
| `.focusable()`      | yes                     |
| `.clickable {}`     | **yes** (on TV / with a keyboard) |
| `.focusGroup()`     | no, groups children (see §4) |
| `.focusRequester()` | no, it is a *handle* to the next target below it |
| `.onFocusChanged {}`| no, it *observes* the next target below it |

Modifiers read top to bottom. `focusRequester` and `onFocusChanged` attach to
the **first focus target that comes after them** in the chain.

### The bug we had: two targets per tab

```kotlin
Box(
  Modifier
    .onFocusChanged { ... }     // observes ─┐
    .clickable { onClick() }    // target A ◄┘   ← clickable is focusable already
    .focusRequester(req)        // handle ──┐
    .focusable()                // target B ◄┘   ← second, invisible stop
)
```

```
 Tray, as the D-pad saw it:

 ┌──────────────────────────────────────────────────────────┐
 │ [A1][B1]  [A2][B2]  [A3][B3]  [A4][B4]  [A5][B5]  [AS][BS]│
 └──────────────────────────────────────────────────────────┘
   ▲    ▲
   │    └─ requester + nothing visible lit up
   └────── onFocusChanged (the highlight)

 RIGHT, RIGHT, RIGHT ...  visits 12 stops for 6 tabs
 ⇒ "needs extra presses to reach Search"
 ⇒ highlight (A) and restore/select (B) pointed at different stops ⇒ "off by one"
```

**Fix:** one target per tab. `clickable` alone, with the requester and observer above it:

```kotlin
Modifier
  .focusRequester(requesters[index])   // handle  ──┐
  .onFocusChanged { focused = it.isFocused } // obs ┤
  .clickable { onClick() }             // the one target ◄┘
```

The same duplicate was removed from `GlassButton` and `CircleGlassButton`.

### Second bug: adding/removing a requester on selection

Previously only the *selected* tab had `.focusRequester(...)`, added with `conditional(isSelected)`.
When selection changed, the modifier chain changed shape, Compose re-attached the tab's focus
node, and focus slid to a neighbour. Now every tab always has its own requester:

```
requesters = [r0, r1, r2, r3, r4, r5]     // stable, one per tab
selected   =  0                           // only OK changes this
```

---

## 3. How the 2D search picks "the next one"

When you press RIGHT, Compose looks at every focus target's **bounds** and picks the
closest one whose bounds lie to the right and overlap vertically:

```
  focused
 ┌───────┐        ┌───────┐   ┌───────┐
 │Test 2 │ ─────► │Test 3 │   │Test 4 │     RIGHT → Test 3 (nearest)
 └───────┘        └───────┘   └───────┘
     │
     │ DOWN
     ▼
            ┌──────────────┐
            │ Jellyfin btn │                 DOWN → whatever is below and nearest
            └──────────────┘
```

Things that confuse it:
- Two targets with the same bounds (the duplicate bug above).
- `graphicsLayer { scale }` does not change layout, but focus search measures on-screen bounds, which include the scale. Small scales (the 1.03× lift, the 0.94× tray) never change the winner.
- Off-screen or zero-size targets still count if composed.

---

## 4. Groups: entering and leaving the tray

`focusGroup()` makes the tray one unit for the search: from outside, the tray is a single
candidate, and `focusProperties { onEnter }` decides which child gets focus on the way in.

```
                    ┌──────────── focusGroup (tray) ──────────────┐
   (from below) UP  │                                             │
   ───────────────► │ onEnter = requesters[selected].requestFocus()│
                    │                                             │
                    │  Search  Test1  Test2  [Test3]  Test4  Test5│
                    └───────────────────────▲─────────────────────┘
                                          └── lands here (selected), not the
                                              tab that happens to be nearest
```

Inside the group, LEFT/RIGHT move tab to tab; DOWN leaves the group; selection is untouched.

---

## 5. Focus vs. selection (two separate states)

| State        | Means                         | Changed by          | Look                          |
|--------------|-------------------------------|---------------------|-------------------------------|
| **Selected** | the chosen tab (the content)  | OK / click only     | soft pill + brighter outline, semibold label |
| **Focused**  | where the remote "is"         | arrow keys          | faint fill, no outline, slight lift |

Focused *and* selected shows the selected pill.

```
 Start:  selected = Test 1, focus = Test 1
 ┌──────────────────────────────────────────────────┐
 │ Search  (Test 1)  Test 2   Test 3   Test 4  Test 5│   (…) = selected pill
 └──────────────────────────────────────────────────┘

 RIGHT, RIGHT:  focus moves, selection stays
 ┌──────────────────────────────────────────────────┐
 │ Search  (Test 1)  Test 2  ░Test 3░  Test 4  Test 5│   ░…░ focused (faint fill)
 └──────────────────────────────────────────────────┘

 OK:  selection jumps to focus
 ┌──────────────────────────────────────────────────┐
 │ Search   Test 1   Test 2  (Test 3)  Test 4  Test 5│
 └──────────────────────────────────────────────────┘

 DOWN then UP:  focus leaves, comes back to the *selected* tab (onEnter)
```

### A trap: the "no focus" blip between siblings

When focus moves from one child of a group to another, the group's `onFocusChanged`
fires **twice**: once with `hasFocus = false` (old child left), then `hasFocus = true`
(new child arrived), in the same frame:

```
 fieldBox  Active ─► Inactive
 group     Active ─► Inactive   ◄── looks like "focus left the search field!"
 mic       Inactive ─► Active
 group     Inactive ─► Active
```

The search field used to collapse on that first `false`, so moving to the mic closed search.
It now waits one frame (`withFrameNanos {}`) and only collapses if the group still has no focus.

---

## 5b. The tray component: `TabTray` and its API

The tray is now a reusable component in `:core:ui`. You pass only your content tabs;
Search is added as the leftmost tab.

```kotlin
val tray = rememberTabTrayState()          // hoisted, saveable

TabTray(
    tabs = myTabs,                         // List<Toggle>
    onTabSelected = { selected = it.key },
    hazeState = hazeState,
    state = tray,
    onSearch = { query -> /* run search */ },
)

BackHandler(tray.isSearchActive) { tray.closeSearch() }   // wipe back to the tabs
tray.query                 // the text (voice results land here too)
```

Search is entered only from its tab; there is no global "jump to search" entry point.

When focus is outside the tray it shrinks to 94% and grows back to 100% when focus enters.

### Voice listening glow

```
      ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░   ◄ red bloom, breathes (700 ms)
    ░░┌──────────────────────────────────────┐░░
    ░░│ (●)  🔍                               │░░   ● mic fills red and pulses
    ░░└──────────────────────────────────────┘░░     red outline on the field
      ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░
  OK on mic ─► glow fades in ─► listening (no system UI) ─► words appear ─► final / OK again / silence ─► glow fades out
```

The glow is ten stacked translucent rounded rects drawn behind the field (cheap on the SHIELD;
no blur shader needed). The wipe's clip only cuts on the right, so the glow can spill out.

### The wipe

```
 t = 0          ┌[Search][Test 1][Test 2][Test 3][Test 4][Test 5]┐
 t = 0.4        ┌[🎤 🔍 ▏        ]│[Test 3][Test 4][Test 5]┐   ◄ edge sweeps →
 t = 1          ┌[🎤 🔍 ▏                                 ]   ┐
                 └── search clip: x < edge   tabs clip: x > edge ──┘
```

Both layers are drawn with `clipRect` from one animated `wipe` value (0→1, 420 ms).
The tabs leave the composition once the wipe finishes, and the box keeps their last
measured size so the area does not collapse.

### Search field, keyboard and mic

On a TV, **while the on-screen keyboard is up, the D-pad drives the keyboard**, not the app.
That is why the mic could not be reached: opening search focused the text field, which
popped the keyboard, which swallowed LEFT. (It is also why BACK first only closed the keyboard.)

```
  ┌───────────────────── search field (focusGroup) ─────────────────────┐
  │  (🎤)   🔍   [ field box ······························· ]          │
  │   ▲               ▲                                                  │
  │   │ LEFT          │ opens here: focused, NO keyboard                 │
  │   └───────────────┤                                                  │
  │      RIGHT ──────►│ OK ─► start typing: inner text field takes focus,│
  │                   │       keyboard shows                             │
  └──────────────────────────────────────────────────────────────────────┘
   OK on 🎤 ─► SpeechRecognizer (in-app, no overlay) ─► partial words ─► tray.query (live)
                                                    └► final text ─► tray.query + onSearch
```

- The inner `BasicTextField` has `focusProperties { canFocus = editing }`, so the D-pad never
  lands in it by accident.
- While typing with the keyboard hidden, LEFT at the start of the text jumps to the mic.
- Voice goes through `rememberVoiceInput` (`VoiceInput.kt`). It listens with `SpeechRecognizer`
  and partial results on, so there's no system voice dialog and the query fills in word by word,
  like Netflix. To update results as words arrive, search on changes to `tray.query`.
  OK on the mic while listening stops early and keeps what was heard.
- The first press asks for the microphone permission (one-time system prompt). Devices with no
  recognition service fall back to the old system voice dialog.
- In previews and Paparazzi tests there is no Activity, so voice is a no-op.

### Position

The tray screens place the tray themselves now (there's no wallpaper card edge to sit on).

---

## 6. Glass: how it is drawn

### The layers

```
  ┌─────────────────────────────── screen ───────────────────────────────┐
  │  BackgroundImage(image)   the picture, sharp, cropped to fill         │
  │   ▲                       (GeometricBackground = generated picture)   │
  │   │ hazeSource on the picture ONLY (glass beside it, not inside it)  │
  │                                                                      │
  │        ┌──────── tray: hazeGlass ─────────┐                          │
  │        │  pill: hazeGlass                 │  ← the ONLY blur: glass   │
  │        └──────────────────────────────────┘    blurs what's under it  │
  └──────────────────────────────────────────────────────────────────────┘
```

### One API, two paths: `:core:glass`, the Haze compat library

```
 Modifier.hazeGlass(input, GlassStyle.regular.then { shape; tint; blurRadius; border })
                 │
        HazeGlassSupported?  (Android 13, API 33: Haze's glass shader exists)
           │ yes                                   │ no  (SHIELD, Android 9)
           ▼                                       ▼
  Haze glass shader                       frostedGlass
  ─ blurs the real pixels behind it,      ─ draws its patch of the background picture
    live, by blurRadius                     blurred by the same blurRadius
  ─ then our tint + border on top         ─ tint + border on top
```

Android 12 and older can't blur views live, so the fallback needs the picture itself.
`BackgroundImage` hands it over with `ProvideGlassBackground(image)`, which also samples the
picture's colours (`LocalGlassColors`: dark picture → light glass). Blurred copies are made once
per radius and shared by every glass element on the screen.

`hazeSource` is also wrapped: below Android 13 it is a no-op, because nothing samples it and
recording the whole screen into an extra layer just costs GPU time on the SHIELD.

### Why the glass is hard to see sometimes

1. **Smooth backgrounds hide refraction.** Glass bends what is behind it. Behind the tray is
   a soft colour gradient, so bent gradient ≈ the same gradient. It shows best over detail
   (posters, text, edges).
2. **Tint hides glass.** The more opaque the tint, the less of the blurred background shows.
   Highlight tints are now 0.12–0.22 alpha so the glass reads through.
3. **The emulator's GPU.** `emulator-5554` was running on **SwiftShader** (a CPU renderer):
   frames took seconds and the AGSL shader looked flat. Start it on the Mac's GPU:

   ```
   emulator -avd KmpTv_TV_API36 -gpu host
   adb shell dumpsys SurfaceFlinger | grep GLES   # should say Apple M…, not SwiftShader
   ```
4. **The SHIELD (API 28) never runs the real shader.** It shows the fallback, which is frosted,
   not refractive. API 33+ devices (or the emulator) show the full Haze effect.

---

## 7. Measuring performance on the TV

Debug builds of Compose are much slower than release: debuggable ART, no R8.
Measure with the `benchmark` build type (R8 on, not debuggable, debug-signed):

```
./gradlew :androidTvApp:assembleBenchmark
adb -s 192.168.0.98:5555 install -r androidTvApp/build/outputs/apk/benchmark/androidTvApp-benchmark.apk
adb shell dumpsys gfxinfo gives.robert.lgtv.tv reset
#  …press keys…
adb shell dumpsys gfxinfo gives.robert.lgtv.tv | grep -E "Janky|percentile"
```

SHIELD, moving through the tray:

| Build      | Janky frames | 50th  | 90th  | avg frame |
|------------|--------------|-------|-------|-----------|
| debug      | ~92%         | –     | 73 ms | 31 ms     |
| benchmark  | ~26%         | 14 ms | 25 ms | 17 ms     |

Next gains if needed: a Baseline Profile (removes first-run JIT jank), and fewer
simultaneous glass layers on the fallback path.
