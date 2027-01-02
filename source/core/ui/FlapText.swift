import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The split-flap letters: a line of them, and the board shown while something loads.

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
