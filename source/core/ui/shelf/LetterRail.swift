import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The A–Z rail at the end of a long A–Z list: '#' then A to Z, always all of them. OK on one
// jumps the list to where that letter starts.

private let spotWidth = CGFloat(railSpotWidth)
private let spotHeight = CGFloat(railSpotHeight)
private let spotShape = Shape.rounded(4)

/// How faint a letter no title starts with is (it still jumps, to the next letter that has some).
private let emptyLetterAlpha: Float = 0.35

/// Every spot in `letters`, top to bottom. OK on one calls `onJump` with the list index it starts
/// at.
@Composable
public func LetterRail(
    _ letters: LetterIndex,
    onJump: @escaping (Int) -> Void,
    modifier: Modifier = .empty,
) {
    let ink = rememberOnBackgroundColor()
    Column(modifier.fillMaxHeight(), verticalArrangement: .center, horizontalAlignment: .center) {
        for letter in railLetters {
            key(String(letter)) {
                if let start = letters[letter] {
                    RailSpot(letter, start, ink: ink, onJump: onJump)
                }
            }
        }
    }
}

/// One letter: on white when focused, faint when no title starts with it.
@Composable
private func RailSpot(
    _ letter: Character,
    _ start: LetterStart,
    ink: MutableState<Color>,
    onJump: @escaping (Int) -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    let lift = animateFloatState(lit ? 1.3 : 1)
    Box(
        Modifier.empty
            .size(spotWidth, spotHeight)
            .graphicsLayer {
                $0.scaleX = CGFloat(lift.value)
                $0.scaleY = CGFloat(lift.value)
            }
            .clip(spotShape)
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                role: .button,
                onClick: { onJump(start.index) },
            )
            .background(lit ? Color(1, 1, 1) : Color(1, 1, 1, 0), in: spotShape),
        contentAlignment: .center,
    ) {
        // Read while drawing: focus moving over the grid fades it, which would otherwise recompose
        // all 27 letters every frame.
        BasicText(
            String(letter),
            style: LocalAppTypography.current.labelSmall,
            maxLines: 1,
            color: {
                lit ? Color(0, 0, 0) : ink.value.copy(alpha: start.hasItems ? 1 : emptyLetterAlpha)
            },
        )
    }
}
