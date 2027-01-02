import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// Search's own working view: where the results will appear, three dots breathing in turn and what
// it's doing ("Searching for “dune”…"). Small and in place, not a full loading board.

private let dotSize: CGFloat = 10
/// How long one dot takes to brighten, and how far apart the three start.
private let dotPulseMs = 500
private let dotStagger: Float = 0.33

/// `text` after three breathing dots.
@Composable
func SearchWorking(_ text: String, modifier: Modifier = .empty) {
    Row(modifier, horizontalArrangement: .spacedBy(14), verticalAlignment: .center) {
        BreathingDots()
        BasicText(
            text,
            style: LocalAppTypography.current.titleMedium.copy(color: onBackgroundColor()),
        )
    }
}

/// Three dots brightening one after another; the animation is read only while drawing.
@Composable
private func BreathingDots() {
    let color = onBackgroundColor()
    let phase = rememberInfiniteTransition(label: "SearchWorking")
        .animateFloat(
            initialValue: 0,
            targetValue: 1,
            animationSpec: infiniteRepeatable(
                tween(durationMillis: dotPulseMs * 3),
                repeatMode: .restart,
            ),
        )
    Row(horizontalArrangement: .spacedBy(6)) {
        for index in 0..<3 {
            key(index) {
                Box(
                    Modifier.empty
                        .size(dotSize)
                        .graphicsLayer {
                            $0.alpha = CGFloat(dotAlpha(phase: phase.value, index: index))
                        }
                        .background(color, shape: .circle)
                ) {}
            }
        }
    }
}

/// Each dot's own place in the cycle: bright at its turn, dim the rest.
private func dotAlpha(phase: Float, index: Int) -> Float {
    let local: Float = (phase - Float(index) * dotStagger + 1).truncatingRemainder(dividingBy: 1)
    let near: Float = 1 - abs(local * 2 - 1)
    return 0.25 + 0.75 * near
}
