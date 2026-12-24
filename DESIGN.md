# Design

Hour Glass is a TV app: seen from the sofa and moved through with a remote. It has a look of its own, glass over the
colours of what's on screen, but it behaves as an Android TV app does. The details of focus and glass are in
[docs/focus-and-glass.md](docs/focus-and-glass.md).

## Behave like Android TV

- **Focus is the pointer.** Exactly one thing has it, and it can always be seen: white edge, white fill or a small lift.
- **A screen opens with something focused**, and coming back puts focus where it was.
- **The remote does what it does everywhere:** OK picks, BACK goes one step back or closes what's open, arrows only move.
- **Focused isn't selected.** Moving over a tab doesn't open it; OK does.
- **Stay off the edges:** 48dp at the sides. Rows may run out of the screen, their first card may not.
- **Use the system's own** keyboard, voice, permission questions and media keys.
- **Text for three metres away:** few words, large, one idea per line. No tooltips, long presses or swipes.

## Glass

Glass is for what floats over the picture. The picture is the content.

| Glass | Not glass |
|---|---|
| The tab tray, buttons, player controls | Posters, tapes and other content |
| Sheets and panels | Whole screens or backgrounds |
| The small title panel on a focused card | Glass on glass (a selected pill in the tray is the exception) |

- **One way to draw it:** `hazeGlass` with a `GlassStyle`. It's live on Android 13 and up. On older ones, like the SHIELD, it's a blurred copy of
  the picture. Check both.
- **Tints come from the picture:** `LocalGlassColors.current.tint(…)` for controls, `.shade(…)` under text. No fixed greys.
- **Text on glass** is `onGlass`. Text straight on the background is `OnBackgroundText`, which turns black on a light picture.
- **Keep it light:** thin tints (0.12 to 0.22 for highlights), one source (`hazeSource`) per picture, and no live glass on every card in a row.

## Colour, type, shape

- **The background follows the focused title**, after focus has rested on it for 200 ms. Nothing else on screen should compete with it.
- **Fonts by job**, from `AppTypography.kt`: title, subtitle, body, buttons, metadata. Don't set a font or a size on a screen.
- **Corners:** 8dp for cards, 10dp for grid tiles, 12dp for list lines. Tapes and badges are drawn objects with their own shapes.
- **Playful parts** (the departure board, VHS tapes, the boot screen) are for browsing and waiting. Settings and forms stay plain.

## Motion

- Short, and only to explain: focus lifts by 3 to 6 %, fades take 150 to 450 ms.
- Nothing moves on its own beside text someone is reading, and nothing makes the remote wait.

## Before it's done

- It works with the arrow keys alone, both ways, and with BACK.
- It reads well on a dark and on a light picture.
- It's smooth on the SHIELD, in the `benchmark` build.
- Loading, empty and error each have a look: `ScreenLoading`, `ScreenError`, one line of text.
