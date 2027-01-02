import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let dotSize: CGFloat = 8
private let currentWidth: CGFloat = 24
private let spacing: CGFloat = 8
private let changeMillis = 260

/// Where you are in a short flow: one dot per step. Done steps are solid, the current one stretches
/// into a pill, and steps still to come are faint. Not focusable; it only shows progress.
@Composable
public func StepDots(count: Int, current: Int, modifier: Modifier = .empty) {
    Row(
        modifier.semantics { $0.contentDescription = "Step \(current + 1) of \(count)" },
        spacing: spacing,
        verticalAlignment: .center,
    ) {
        for index in 0..<count {
            key(index) { StepDot(index: index, current: current) }
        }
    }
}

/// One dot, a composable of its own so a step change redraws only the dots.
@Composable
private func StepDot(index: Int, current: Int) {
    let ink = LocalGlassColors.current.onGlass
    let width = animateDpAsState(
        index == current ? currentWidth : dotSize,
        animationSpec: .tween(durationMillis: changeMillis),
    )
    let color = animateColorAsState(
        index == current ? ink : ink.copy(alpha: index < current ? 0.7 : 0.25),
        animationSpec: .tween(durationMillis: changeMillis),
    )
    Box(Modifier.empty.width(width).height(dotSize).background(color, shape: .circle)) {}
}
