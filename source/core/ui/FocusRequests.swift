import SwiftMultiplatform
import SwiftMultiplatformRuntime

// Asking for focus on something that may not be there yet (a lazy item, a sheet that's opening).
// Call these from a `LaunchedEffect` keyed on what says which thing is wanted.

/// How many frames `requestWhenReady` waits for its target before giving up.
public let focusFrames = 5

extension FocusRequester {
    /// Requests focus once the target is there: after a frame, and again for a few more while it
    /// isn't attached. False: it never was.
    @MainActor
    public func requestWhenReady(maxFrames: Int = focusFrames) async -> Bool {
        for _ in 0..<maxFrames {
            _ = try? await withFrameNanos { _ in }
            if Task.isCancelled { return false }
            if requestFocus() { return true }
        }
        return false
    }
}

extension LazyListState {
    /// Scrolls to item `index` when it isn't on screen: a lazy item that isn't can't take focus.
    /// Grids have the same state.
    @MainActor
    public func showItem(_ index: Int) async {
        _ = try? await withFrameNanos { _ in }  // the list's first layout
        if !layoutInfo.visibleItemsInfo.contains(where: { $0.index == index }) {
            scrollToItem(index)
        }
    }
}
