import CorePresenter
import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The typed line's text, on its white bar.
private let highlightInk = Color(0xFF3A_1F86)
private let cursorBlinkMillis = 450

/// The boot log's sizes: the TV's for three metres, smaller in a hand so the longest line fits a
/// narrow phone.
private struct BootSizes {
    var font: CGFloat
    var lineHeight: CGFloat
    var cursorWidth: CGFloat
    var cursorHeight: CGFloat

    static let television = BootSizes(font: 18, lineHeight: 28, cursorWidth: 11, cursorHeight: 20)
    static let hand = BootSizes(font: 13, lineHeight: 22, cursorWidth: 8, cursorHeight: 15)
}

/// The start screen: the boot log over the blurred background. Presentational only:
/// `StartPresenter` drives the typing and decides where to go next. OK, Enter, a tap or a click is
/// `StartEvent.skip`.
/// composelint:ignore ModifierMissing - a whole screen
@Composable
public func StartScreen(screen: Screen<StartState, StartEvent>) {
    let state = screen.state
    let focus = remember { FocusRequester() }
    let source = remember { MutableInteractionSource() }
    let hazeState = LocalHazeState.current

    LaunchedEffect(runOnce) { _ in _ = await focus.requestWhenReady() }

    Box(
        Modifier.empty.fillMaxSize()
            .focusRequester(focus)
            .clickable(interactionSource: source, indication: nil) { screen.eventSink(.skip) }
    ) {
        BootScreen(lines: state.lines, done: state.done, typed: state.typed, hazeState: hazeState)
    }
}

/// What the start screen draws, given how far the log has got: `done` lines typed, plus `typed`
/// characters of the next one (shown in the highlight bar with a blinking cursor).
@Composable
private func BootScreen(lines: [String], done: Int, typed: Int, hazeState: HazeState) {
    let television = LocalDeviceKind.current == .tv
    let sizes = television ? BootSizes.television : BootSizes.hand
    // The background, blurred: one glass layer over the whole screen.
    FullScreenGlass(hazeState, blurRadius: 10, tint: LocalGlassColors.current.tint(0.06)) { _ in
        Box(
            Modifier.empty.fillMaxSize().safeDrawingPadding(),
            contentAlignment: television ? .centerStart : .center,
        ) {
            // Every line takes its space from the start (lines not reached yet are invisible), so
            // the block stays put while the lines fill in top to bottom.
            Column(
                television
                    ? Modifier.empty.padding(start: 96)
                    : Modifier.empty.widthIn(max: 420).fillMaxWidth().padding(horizontal: 16),
                spacing: 10,
            ) {
                for (index, line) in lines.enumerated() {
                    key(index) {
                        if index < done {
                            BootLine(line, sizes: sizes, highlighted: false)
                        } else if index == done {
                            BootLine(
                                String(line.prefix(typed)),
                                sizes: sizes,
                                highlighted: true,
                                cursor: true,
                            )
                        } else {
                            BootLine(
                                line,
                                sizes: sizes,
                                highlighted: false,
                                modifier: Modifier.empty.alpha(0),
                            )
                        }
                    }
                }
            }
        }
    }
}

/// One log line, always the same height, so nothing moves as lines fill in. The line being typed is
/// drawn inverted (purple text on a white bar) with a blinking block cursor: drawn, not a
/// character, and only its alpha changes, in the draw phase.
@Composable
private func BootLine(
    _ text: String,
    sizes: BootSizes,
    highlighted: Bool,
    modifier: Modifier = .empty,
    cursor: Bool = false,
) {
    let ink = highlighted ? highlightInk : Color(0xFFFF_FFFF)
    let style = TextStyle(
        color: ink,
        fontSize: .sp(sizes.font),
        fontWeight: .Bold,
        fontFamily: FontFamily.Monospace,
        letterSpacing: .sp(1),
    )
    Row(
        modifier
            .height(sizes.lineHeight)
            .background(highlighted ? Color(0xFFFF_FFFF) : Color(0x0000_0000))
            .padding(horizontal: 6),
        verticalAlignment: .center,
    ) {
        BasicText(text, style: style, softWrap: false, maxLines: 1)
        if cursor { BlinkingCursor(color: ink, sizes: sizes) }
    }
}

/// A block the size of a character, on and off.
@Composable
private func BlinkingCursor(color: Color, sizes: BootSizes) {
    let blink = rememberInfiniteTransition(label: "BootCursor")
        .animateFloat(
            initialValue: 1,
            targetValue: 0,
            animationSpec: infiniteRepeatable(
                .tween(durationMillis: cursorBlinkMillis),
                repeatMode: .reverse,
            ),
            label: "BootCursorBlink",
        )
    Box(
        Modifier.empty
            .size(sizes.cursorWidth, sizes.cursorHeight)
            .graphicsLayer { $0.alpha = blink.value > 0.5 ? 1 : 0 }
            .background(color)
    )
}
