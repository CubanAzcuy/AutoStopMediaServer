import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// How much of what's showing one Up or Down moves: some of it stays, to keep your place.
private let scrollStep: CGFloat = 0.6

extension Modifier {
    /// Long text read with the remote: focusable, and Up and Down scroll it by `scrollState`. A
    /// plain `verticalScroll` doesn't move for the D-pad. At the top or bottom the key is left
    /// alone, so focus can move on. Put a focusRequester before it.
    @Composable
    public func dpadScrollable(_ scrollState: ScrollState) -> Modifier {
        let scope = rememberCoroutineScope()
        let value =
            self
            .onPreviewKeyEvent { event in
                if event.type != .KeyDown { return false }
                let down = event.key == Key.DirectionDown && scrollState.canScrollForward
                let up = event.key == Key.DirectionUp && scrollState.canScrollBackward
                if !down && !up { return false }
                let direction: CGFloat = down ? 1 : -1
                scope.launch {
                    _ = await scrollState.animateScrollBy(
                        direction * scrollState.viewportSize * scrollStep
                    )
                }
                return true
            }
            .focusable()
            .verticalScroll(scrollState)
        return value
    }
}
