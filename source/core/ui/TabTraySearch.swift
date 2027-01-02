import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The search side of the tab tray.

/// What the tray's search field reports.
struct TraySearchCalls {
    let onSearchActiveChange: (Bool) -> Void
    let onQueryChange: (String) -> Void
    let onSearch: (String) -> Void
    let onMic: () -> Void
}

/// The search field shows only on Search's side of the wipe edge.
@Composable
func TraySearchArea(
    _ tray: TabTrayState,
    hazeState: HazeState,
    edge: TabsEdge,
    calls: TraySearchCalls,
    listening: Bool,
    showsMic: Bool,
) {
    Box(
        Modifier.empty.matchParentSize().then(searchClip(atEnd: edge.atEnd, wipe: edge.wipe)),
        contentAlignment: .centerStart,
    ) {
        TraySearch(
            tray,
            hazeState: hazeState,
            calls: calls,
            listening: listening,
            showsMic: showsMic,
        )
    }
}

/// The search field in the tray's place.
@Composable
private func TraySearch(
    _ tray: TabTrayState,
    hazeState: HazeState,
    calls: TraySearchCalls,
    listening: Bool,
    showsMic: Bool,
) {
    HourGlassSearchField(
        hazeState: hazeState,
        query: tray.query,
        onQueryChange: { text in
            tray.query = text
            calls.onQueryChange(text)
        },
        // Same size as the tray's glass bar: the tray's area minus the room ToggleGroup keeps
        // around the bar. The field fills it.
        modifier: Modifier.empty.padding(
            horizontal: LocalWindowClass.current == .compact ? 0 : traySideRoom,
            vertical: 4,
        ),
        onVoiceClick: calls.onMic,
        onSubmit: calls.onSearch,
        startExpanded: true,
        onClose: {
            tray.closeSearch()
            calls.onSearchActiveChange(false)
        },
        listening: listening,
        expandedWidth: nil,
        height: nil,
        showsMic: showsMic,
    )
}

/// The size the tabs measure, kept for the tray once only the search field is in it.
func keepsSize(_ tray: TabTrayState, tabsShown: @escaping () -> Bool) -> Modifier {
    Modifier.empty.layout { child, constraints in
        var measured = constraints
        let shown = tabsShown()
        if !shown {
            measured.minW = min(max(tray.trayWidth, constraints.minW), constraints.maxW)
            measured.minH = min(max(tray.trayHeight, constraints.minH), constraints.maxH)
        }
        let placeable = child.measure(measured)
        if shown {
            // The area stays this size once only the search field remains.
            tray.trayWidth = placeable.width
            tray.trayHeight = placeable.height
        }
        return SwiftMultiplatform.layout(placeable.width, placeable.height) { _ in
            placeable.place(x: 0, y: 0)
        }
    }
}

func tabsClip(atEnd: Bool, wipe: @escaping () -> Float) -> Modifier {
    Modifier.empty.drawWithContent { draw in
        let edge = draw.size.width * CGFloat(wipe())
        if atEnd {
            draw.clipRect(right: draw.size.width - edge) { draw.drawContent() }
        } else {
            draw.clipRect(left: edge) { draw.drawContent() }
        }
    }
}

/// Only the wipe's edge is clipped, and only while wiping: once open, nothing is, so the voice glow
/// spills past every side.
private func searchClip(atEnd: Bool, wipe: @escaping () -> Float) -> Modifier {
    Modifier.empty.drawWithContent { draw in
        let bleed = draw.size.height
        let edge = draw.size.width * CGFloat(wipe())
        let open = wipe() >= 1
        if atEnd {
            draw.clipRect(
                left: open ? -bleed : draw.size.width - edge,
                top: -bleed,
                right: draw.size.width + bleed,
                bottom: draw.size.height + bleed,
            ) { draw.drawContent() }
        } else {
            draw.clipRect(
                left: -bleed,
                top: -bleed,
                right: open ? draw.size.width + bleed : edge,
                bottom: draw.size.height + bleed,
            ) { draw.drawContent() }
        }
    }
}
