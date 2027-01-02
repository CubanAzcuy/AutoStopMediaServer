import CoreUI
import CoreUILogic
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// "Stats for nerds": a see-through panel at the top left over the video, read once a second. Only
// it is drawn again.

private let panelWidth: CGFloat = 420
private let televisionPanelWidth: CGFloat = 640
private let panelPadding: CGFloat = 10
private let panelEdge: CGFloat = 16
/// A television may cut off this much at the top and bottom.
private let televisionMargin: CGFloat = 27
/// The title and buttons above the lines.
private let headerHeight: CGFloat = 28
/// A monospace character against the size of its text.
private let characterWidth: CGFloat = 0.6
private let statsEveryMillis: UInt64 = 1000
private let statsTextSize: CGFloat = 12
private let statsLineHeight: CGFloat = 15

/// The engine's stats are gathered only while the panel or the playback menu reads them.
@Composable
func WatchStats(_ engine: any VideoEngine, _ watched: Bool) {
    LaunchedEffect(ObjectIdentifier(engine), watched) { _ in engine.setStatsWatched(watched) }
}

/// The panel, `top` from the top (below the title while that shows), inside the safe area. Nothing
/// but its buttons takes a click; on a television it has none and takes no focus, and closes by the
/// same row of the menu that opened it.
@Composable
func StatsPanel(
    _ facts: StatsFacts,
    engine: any VideoEngine,
    top: CGFloat,
    onClose: @escaping () -> Void,
) {
    let lines = remember { mutableStateOf([String]()) }
    let history = remember { mutableStateOf(StatsHistory()) }
    let room = remember { mutableStateOf(StatsScreen?.none) }
    let shownFacts = rememberUpdatedState(facts)
    let density = Double(LocalDensity.current.density)
    let copier = platformTextCopier()
    let copied = remember { mutableStateOf("Copy") }
    let inside = remember { mutableStateOf(CGSize.zero) }
    let television = LocalDeviceKind.current == .tv
    // From across a room: the theme's television sizes. Else small, and as wide as the video
    // leaves.
    let metrics = TextRole.bodyLarge.metrics(for: .tv)
    let textSize = television ? CGFloat(metrics.size) : statsTextSize
    let lineHeight = television ? CGFloat(metrics.lineHeight) : statsLineHeight
    let side = television ? screenSidePadding() : panelEdge
    let below = television ? televisionMargin : panelEdge
    let above = television ? max(top, televisionMargin) : top
    let width = min(
        television ? televisionPanelWidth : panelWidth,
        max(0, inside.value.width - side - panelEdge),
    )
    let rows = Int(
        max(0, inside.value.height - above - below - panelPadding * 2 - headerHeight) / lineHeight
    )
    let columns = Int(max(0, width - panelPadding * 2) / (textSize * characterWidth))

    LaunchedEffect(ObjectIdentifier(engine)) { _ in
        while !Task.isCancelled {
            let stats = engine.stats
            history.value.add(stats)
            lines.value = statsLines(
                shownFacts.value,
                stats: stats,
                history: history.value,
                screen: room.value,
            )
            try? await Task.sleep(nanoseconds: statsEveryMillis * 1_000_000)
        }
    }

    Box(
        Modifier.empty.fillMaxSize()
            .onSizeChanged {
                room.value = StatsScreen(
                    width: Double($0.width),
                    height: Double($0.height),
                    pixelRatio: density,
                )
            }
    ) {
        Box(Modifier.empty.fillMaxSize().safeDrawingPadding().onSizeChanged { inside.value = $0 }) {
            Column(
                Modifier.empty.align(.topStart).padding(start: side, top: above).width(width)
                    .background(Color(0, 0, 0, 0.72), shape: .rounded(8)).padding(panelPadding)
            ) {
                Row(horizontalArrangement: .spacedBy(16), verticalAlignment: .center) {
                    StatsText("Stats for nerds", size: textSize, lineHeight: lineHeight)
                    if !television {
                        if let copier {
                            StatsButton(copied.value) {
                                copier.copy(lines.value.joined(separator: "\n")) {
                                    copied.value = $0 ? "Copied" : "Not copied"
                                }
                            }
                        }
                        StatsButton("Close", onClick: onClose)
                    }
                }
                for (index, line) in statsThatFit(lines.value, rows: rows, columns: columns)
                    .enumerated()
                {
                    key(index) { StatsText(line, size: textSize, lineHeight: lineHeight) }
                }
            }
        }
    }
}

/// Every character as wide as the next, so that nothing jumps as the numbers change.
@Composable
private func StatsText(
    _ text: String,
    size: CGFloat = statsTextSize,
    lineHeight: CGFloat = statsLineHeight,
    modifier: Modifier = .empty,
    color: Color = Color(0xFFFF_FFFF),
) {
    BasicText(
        text,
        modifier: modifier,
        style: LocalAppTypography.current.labelSmall.copy(
            color: color,
            fontSize: size.sp,
            fontFamily: .Monospace,
            lineHeight: lineHeight.sp,
        ),
    )
}

@Composable
private func StatsButton(_ label: String, onClick: @escaping () -> Void) {
    PlatformChipButton(
        onClick: onClick,
        enabled: true,
        content: { ink in StatsText(label, color: ink) },
    ) {
        StatsText(
            label,
            modifier: Modifier.empty.clickable { onClick() }
                .background(Color(1, 1, 1, 0.18), shape: .rounded(4))
                .padding(horizontal: 8, vertical: 4),
        )
    }
}
