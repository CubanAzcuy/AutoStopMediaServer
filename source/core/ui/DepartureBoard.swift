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
let tileColor = Color(0xFF2E_2E2E)
let tileText = Color(0xFFDA_DADA)
let tileSplit = Color(0xFF0E_0E0E)
let ledPanel = Color(0xFF12_0D10)
let ledOrange = Color(0xFFFF_8A1F)
private let ledRed = Color(0xFFFF_2D2D)
private let white = Color(0xFFFF_FFFF)
let clear = Color(0x0000_0000)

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
func BoardLetters(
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
