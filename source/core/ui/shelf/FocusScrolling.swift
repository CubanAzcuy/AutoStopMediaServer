import SwiftMultiplatform
import SwiftMultiplatformRuntime

// Rules for how far a list scrolls when focus moves to something in it. The list asks the rule in
// LocalBringIntoViewSpec ("how far should I scroll?"); TV's default stops the focused item 30% in.
// Provide one around a list: CompositionLocalProvider(LocalBringIntoViewSpec.provides(centerOnFocus)) { … }

private struct CenterOnFocus: BringIntoViewSpec {
    func calculateScrollDistance(offset: CGFloat, size: CGFloat, containerSize: CGFloat) -> CGFloat {
        offset - (containerSize - size) / 2
    }
}

private struct ScrollOnlyIfNeeded: BringIntoViewSpec {
    func calculateScrollDistance(offset: CGFloat, size: CGFloat, containerSize: CGFloat) -> CGFloat {
        if offset >= 0 && offset + size <= containerSize { return 0 }
        if offset < 0 || size > containerSize { return offset }
        return offset + size - containerSize
    }
}

private struct NoScroll: BringIntoViewSpec {
    func calculateScrollDistance(offset: CGFloat, size: CGFloat, containerSize: CGFloat) -> CGFloat { 0 }
}

private struct PeekOnFocus: BringIntoViewSpec {
    let lead: CGFloat

    // offset = the card's leading edge now; move it to lead.
    func calculateScrollDistance(offset: CGFloat, size: CGFloat, containerSize: CGFloat) -> CGFloat { offset - lead }
}

/// The focused card stops in the middle of the row.
public var centerOnFocus: any BringIntoViewSpec { CenterOnFocus() }

/// No scrolling if the focused item is already fully in view; otherwise just far enough to show it.
public var scrollOnlyIfNeeded: any BringIntoViewSpec { ScrollOnlyIfNeeded() }

/// Never scrolls for focus. For a page that scrolls by whole sections instead: each section scrolls itself into place with `scrollsTo`. Put
/// a row rule (e.g. `peekOnFocus`) back inside rows.
public var noScroll: any BringIntoViewSpec { NoScroll() }

/// The focused card stops with its leading edge `lead` from the row's, so the card before it still peeks in.
public func peekOnFocus(_ lead: CGFloat) -> any BringIntoViewSpec { PeekOnFocus(lead: lead) }

extension Modifier {
    /// When focus comes into this section, scroll `listState` so item `index` is at the top.
    public __consuming func scrollsTo(_ listState: LazyListState, index: Int) -> Modifier {
        onFocusChanged { state in
            if state.hasFocus { Task { @MainActor in await listState.animateScrollToItem(index) } }
        }
    }
}
