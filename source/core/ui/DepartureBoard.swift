import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// A departure board like the ones on Tokyo train platforms (laid out after the "発車ごあんない" board
// watch, lettered like the old split-flap boards): a light or glass frame, and a dark panel with
// "行先: destination" over a message line. The changing text flips to new text character by
// character, drawn as black-and-white split-flap tiles or as LED dots (`BoardStyle`). The fixed
// text is in the accent, the server's colour.

private let frameColor = Color(0xFFE6_E4EA)
private let frameEdge = Color(0xFF8C_8794)
private let panelColor = Color(0xFF15_1515)
private let tileColor = Color(0xFF2E_2E2E)
private let tileText = Color(0xFFDA_DADA)
private let tileSplit = Color(0xFF0E_0E0E)
private let ledPanel = Color(0xFF12_0D10)
private let ledOrange = Color(0xFFFF_8A1F)
private let ledRed = Color(0xFFFF_2D2D)
private let white = Color(0xFFFF_FFFF)
private let clear = Color(0x0000_0000)

/// The board: "行先: destination" on the first line, the message under it. Both flip to new text
/// whenever they change, in `style`. It scales to the width it's given (designed at 760), so it
/// works as a small corner indicator too. `frame` glass needs `hazeState`. `size` caps how wide it
/// gets; padding in `modifier` stays outside that cap.
@Composable
public func DepartureBoard(
    destination: String,
    message: String,
    accent: Color,
    modifier: Modifier = .empty,
    size: BoardSize = .fill,
    style: BoardStyle = .flap,
    frame: BoardFrame = .solid,
    badge: BadgeStyle = .filled,
    platform: String = "1",
    text: BoardText = .japanese,
    hazeState: HazeState? = nil,
) {
    let sized =
        size.maxWidth.map { modifier.widthIn(max: CGFloat($0)) } ?? modifier.widthIn(max: .infinity)
    let fontScale = Double(LocalDensity.current.fontScale)
    let glassColors = LocalGlassColors.current
    BoxWithConstraints(sized) { constraints in
        let available =
            constraints.maxWidth.isFinite ? Double(constraints.maxWidth) : BoardLayout.designWidth
        let layout = BoardLayout(
            width: available,
            style: style,
            wideCells: text.wideCells,
            labelCells: text.destinationLabel.count,
            fontScale: fontScale,
        )
        let unit = CGFloat(layout.scale)
        let shape = Shape.rounded(10 * unit)
        let framed: Modifier =
            if frame == .glass, let hazeState {
                Modifier.empty.width(CGFloat(layout.width)).clip(shape)
                    .hourGlass(
                        hazeState,
                        shape: shape,
                        tint: glassColors.tint(0.18),
                        blurRadius: 16,
                        borderAlpha: 0.35,
                    )
            } else {
                Modifier.empty.width(CGFloat(layout.width)).clip(shape).background(frameColor)
                    .border(3 * unit, frameEdge, shape: shape)
            }
        let look = BoardLook(layout: layout, style: style, accent: accent, text: text)
        Column(framed.padding(horizontal: 22 * unit, vertical: 16 * unit), spacing: 12 * unit) {
            // [1] 発車ごあんない
            Row(spacing: 10 * unit, verticalAlignment: .center) {
                PlatformBadge(number: platform, style: badge, accent: accent, unit: unit)
                BoardLetters(text.header, color: accent, fontSize: 28 * unit, weight: .Bold)
            }
            BoardPanel(destination: destination, message: message, look: look)
        }
    }
}

/// What both rows of the dark panel are drawn with.
private struct BoardLook {
    let layout: BoardLayout
    let style: BoardStyle
    let accent: Color
    let text: BoardText
}

/// The dark panel: 行先 and the destination, then the message.
@Composable
private func BoardPanel(destination: String, message: String, look: BoardLook) {
    let unit = CGFloat(look.layout.scale)
    let led = look.style == .led
    Column(
        Modifier.empty.fillMaxWidth().clip(.rounded(4 * unit))
            .background(led ? ledPanel : panelColor)
            .padding(horizontal: 16 * unit, vertical: 14 * unit),
        spacing: 10 * unit,
    ) {
        // Both rows use the same tile size, so the tiles line up in one grid.
        DestinationRow(destination, look: look)
        FlapText(
            message,
            fontSize: 30 * unit,
            modifier: Modifier.empty.fillMaxWidth(),
            style: look.style,
            color: led ? ledRed : tileText,
            gap: 3 * unit,
            ledPitch: 3 * unit,
            wide: look.text.wideCells,
            cells: look.layout.rowCells,
        )
    }
}

@Composable
private func DestinationRow(_ destination: String, look: BoardLook) {
    let unit = CGFloat(look.layout.scale)
    Row(Modifier.empty.fillMaxWidth(), spacing: 3 * unit, verticalAlignment: .center) {
        // 行先: on its own tiles in the accent colour; it never changes.
        FlapText(
            look.text.destinationLabel,
            fontSize: 30 * unit,
            style: look.style,
            color: look.accent,
            gap: 3 * unit,
            ledPitch: 3 * unit,
            wide: look.text.wideCells,
        )
        FlapText(
            destination,
            fontSize: 30 * unit,
            modifier: Modifier.empty.weight(1),
            style: look.style,
            color: look.style == .led ? ledOrange : tileText,
            gap: 3 * unit,
            ledPitch: 3 * unit,
            wide: look.text.wideCells,
            cells: look.layout.destinationCells,
        )
    }
}

/// The board's lettering: the app's type, at a size and weight of the board's own.
@Composable
private func BoardLetters(
    _ text: String,
    color: Color,
    fontSize: CGFloat,
    weight: FontWeight,
    modifier: Modifier = .empty,
) {
    let size = max(fontSize, 1)
    BasicText(
        text,
        modifier: modifier,
        style: LocalAppTypography.current.labelLarge.copy(
            fontWeight: weight,
            color: color,
            fontSize: .sp(size),
            letterSpacing: .sp(0),
            lineHeight: .sp(size * 1.2),
        ),
        softWrap: false,
        maxLines: 1,
    )
}

/// The platform number, in `style`.
@Composable
private func PlatformBadge(number: String, style: BadgeStyle, accent: Color, unit: CGFloat) {
    let shape = Shape.rounded(4 * unit)
    Box(
        Modifier.empty.size(32 * unit).clip(shape).background(style == .filled ? accent : clear)
            .border(2.5 * unit, style == .outline ? accent : clear, shape: shape),
        contentAlignment: .center,
    ) {
        BoardLetters(
            number,
            color: style == .filled ? white : accent,
            fontSize: 22 * unit,
            weight: .Bold,
        )
    }
}

/// A `DepartureBoard` that loops through `phrases` on the message line. The destination flips
/// whenever it changes.
@Composable
public func LoadingBoard(
    destination: String,
    phrases: [String],
    accent: Color,
    modifier: Modifier = .empty,
    size: BoardSize = .fill,
    style: BoardStyle? = nil,
    frame: BoardFrame = .solid,
    badge: BadgeStyle = .filled,
    text: BoardText = .japanese,
    hazeState: HazeState? = nil,
    intervalMillis: Int = Flaps.phraseMillis,
) {
    let picked = style ?? LocalBoardStyle.current
    let index = remember(phrases) { mutableStateOf(0) }
    LaunchedEffect(phrases) { _ in
        if phrases.count < 2 { return }
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: UInt64(intervalMillis) * 1_000_000)
            if !Task.isCancelled { index.value = (index.value + 1) % phrases.count }
        }
    }
    DepartureBoard(
        destination: destination,
        message: phrases.indices.contains(index.value) ? phrases[index.value] : "",
        accent: accent,
        modifier: modifier,
        size: size,
        style: picked,
        frame: frame,
        badge: badge,
        text: text,
        hazeState: hazeState,
    )
}

/// Flipping text on a row of `cells` equal-width cells, one character each (as many as `text` has,
/// unless told otherwise): text longer than that is cut off, and cells past its end stay blank.
/// When `text` changes, every changed cell folds shut, shows a couple of random characters and
/// lands on the new one, staggered left to right.
///
/// Flap: `color` letters on dark split-flap tiles, `gap` apart. LED: `color` letters broken into
/// dots `ledPitch` apart, no tiles.
@Composable
public func FlapText(
    _ text: String,
    fontSize: CGFloat,
    modifier: Modifier = .empty,
    style: BoardStyle = .flap,
    color: Color? = nil,
    gap: CGFloat = 3,
    ledPitch: CGFloat = 3,
    wide: Bool = true,
    cells: Int? = nil,
) {
    let led = style == .led
    let ink = color ?? (led ? ledOrange : tileText)
    let letterSize = fontSize * LocalDensity.current.fontScale
    let cellWidth = CGFloat(
        BoardLayout.cellWidth(letterSize: Double(letterSize), led: led, wide: wide)
    )
    let characters = Flaps.cells(text, count: cells ?? text.count)
    Box(modifier) {
        Row(
            Modifier.empty.ledDots(pitch: led ? ledPitch : 0),
            spacing: led ? 0 : gap,
            verticalAlignment: .center,
        ) {
            for (index, character) in characters.enumerated() {
                key(index) {
                    FlapCell(
                        target: character,
                        fontSize: fontSize,
                        width: cellWidth,
                        height: letterSize * 1.35,
                        delayMillis: index * Flaps.staggerMillis,
                        tiles: !led,
                        color: ink,
                    )
                }
            }
        }
    }
}

/// One cell. With `tiles`, a dark tile with a split line across the middle behind the character.
/// The fold is read only while drawing.
@Composable
private func FlapCell(
    target: Character,
    fontSize: CGFloat,
    width: CGFloat,
    height: CGFloat,
    delayMillis: Int,
    tiles: Bool,
    color: Color,
) {
    let shown = remember { mutableStateOf(target) }
    let fold = remember { Animatable(Float(1)) }
    LaunchedEffect(target) { _ in
        await flip(to: target, shown: shown, fold: fold, delayMillis: delayMillis)
    }
    Box(
        Modifier.empty.width(width).height(height).clip(.rounded(3))
            .background(tiles ? tileColor : clear)
            .drawWithContent { scope in
                scope.drawContent()
                // The split between the top and bottom flap, drawn over the character.
                if tiles {
                    let middle = scope.size.height / 2
                    scope.drawLine(
                        tileSplit,
                        start: CGPoint(x: 0, y: middle),
                        end: CGPoint(x: scope.size.width, y: middle),
                        strokeWidth: 1.5,
                    )
                }
            },
        contentAlignment: .center,
    ) {
        BoardLetters(
            String(shown.value),
            color: color,
            fontSize: fontSize,
            weight: tiles ? .Medium : .Bold,
            modifier: Modifier.empty.graphicsLayer { $0.scaleY = CGFloat(fold.value) },
        )
    }
}

extension Modifier {
    /// Makes text look like an LED dot matrix: draws a fine grid of the panel colour over it, so
    /// strokes break into dots. `pitch` is the dot spacing; 0 draws no grid.
    public __consuming func ledDots(pitch: CGFloat = 3) -> Modifier {
        drawWithContent { scope in
            scope.drawContent()
            if pitch <= 0 { return }
            let gap = pitch * 0.38
            for x in stride(from: 0, to: scope.size.width, by: pitch) {
                scope.drawLine(
                    ledPanel,
                    start: CGPoint(x: x, y: 0),
                    end: CGPoint(x: x, y: scope.size.height),
                    strokeWidth: gap,
                )
            }
            for y in stride(from: 0, to: scope.size.height, by: pitch) {
                scope.drawLine(
                    ledPanel,
                    start: CGPoint(x: 0, y: y),
                    end: CGPoint(x: scope.size.width, y: y),
                    strokeWidth: gap,
                )
            }
        }
    }
}

/// Flips through the characters from the one shown to `target`.
@MainActor
private func flip(
    to target: Character,
    shown: MutableState<Character>,
    fold: Animatable<Float>,
    delayMillis: Int,
) async {
    // Flips cut short leave the flap part shut: it opens again even when there is nothing left to
    // change.
    if shown.value == target {
        await fold.animateTo(1, animationSpec: .tween(durationMillis: Flaps.openMillis))
        return
    }
    try? await Task.sleep(nanoseconds: UInt64(delayMillis) * 1_000_000)
    for character in Flaps.sequence(from: shown.value, to: target) {
        if Task.isCancelled { return }
        await fold.animateTo(
            0,
            animationSpec: .tween(
                durationMillis: Flaps.closeMillis,
                easing: FastOutLinearInEasing,
            ),
        )
        if Task.isCancelled { return }
        shown.value = character
        await fold.animateTo(
            1,
            animationSpec: .tween(durationMillis: Flaps.openMillis, easing: LinearOutSlowInEasing),
        )
    }
}
