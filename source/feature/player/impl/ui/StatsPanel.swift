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
    let room = remember { mutableStateOf(StatsScreen?.none) }
    let density = Double(LocalDensity.current.density)
    let inside = remember { mutableStateOf(CGSize.zero) }
    let size = statsPanelSize(
        television: LocalDeviceKind.current == .tv,
        sidePadding: screenSidePadding(),
        top: top,
        inside: inside.value,
    )
    let lines = rememberStatsLines(facts, engine: engine, screen: room.readOnly)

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
            StatsLines(
                lines.value,
                size: size,
                onClose: onClose,
                modifier: Modifier.empty.align(.topStart),
            )
        }
    }
}

/// Where the panel goes and what fits in it.
private struct StatsPanelSize: Equatable {
    var television: Bool
    var textSize: CGFloat
    var lineHeight: CGFloat
    var side: CGFloat
    var above: CGFloat
    var width: CGFloat
    var rows: Int
    var columns: Int
}

private func statsPanelSize(television: Bool, sidePadding: CGFloat, top: CGFloat, inside: CGSize)
    -> StatsPanelSize
{
    // From across a room: the theme's television sizes. Else small, and as wide as the video
    // leaves.
    let metrics = TextRole.bodyLarge.metrics(for: .tv)
    let textSize = television ? CGFloat(metrics.size) : statsTextSize
    let lineHeight = television ? CGFloat(metrics.lineHeight) : statsLineHeight
    let side = television ? sidePadding : panelEdge
    let below = television ? televisionMargin : panelEdge
    let above = television ? max(top, televisionMargin) : top
    let width = min(
        television ? televisionPanelWidth : panelWidth,
        max(0, inside.width - side - panelEdge),
    )
    let rows = Int(
        max(0, inside.height - above - below - panelPadding * 2 - headerHeight) / lineHeight
    )
    let columns = Int(max(0, width - panelPadding * 2) / (textSize * characterWidth))
    return StatsPanelSize(
        television: television,
        textSize: textSize,
        lineHeight: lineHeight,
        side: side,
        above: above,
        width: width,
        rows: rows,
        columns: columns,
    )
}

/// The lines of the panel, made anew every second.
@Composable
private func rememberStatsLines(
    _ facts: StatsFacts,
    engine: any VideoEngine,
    screen: ReadState<StatsScreen?>,
) -> ReadState<[String]> {
    let lines = remember { mutableStateOf([String]()) }
    let history = remember { mutableStateOf(StatsHistory()) }
    let shownFacts = rememberUpdatedState(facts)
    LaunchedEffect(ObjectIdentifier(engine)) { _ in
        while !Task.isCancelled {
            let stats = engine.stats
            history.value.add(stats)
            lines.value = statsLines(
                shownFacts.value,
                stats: stats,
                history: history.value,
                screen: screen.value,
            )
            try? await Task.sleep(nanoseconds: statsEveryMillis * 1_000_000)
        }
    }
    return lines.readOnly
}

/// The title and buttons, then the lines that fit.
@Composable
private func StatsLines(
    _ lines: [String],
    size: StatsPanelSize,
    onClose: @escaping () -> Void,
    modifier: Modifier = .empty,
) {
    Column(
        modifier.padding(start: size.side, top: size.above).width(size.width)
            .background(Color(0, 0, 0, 0.72), shape: .rounded(8)).padding(panelPadding)
    ) {
        StatsHeader(lines, size: size, onClose: onClose)
        for (index, line) in statsThatFit(lines, rows: size.rows, columns: size.columns)
            .enumerated()
        {
            key(index) { StatsText(line, size: size.textSize, lineHeight: size.lineHeight) }
        }
    }
}

@Composable
private func StatsHeader(_ lines: [String], size: StatsPanelSize, onClose: @escaping () -> Void) {
    let copier = platformTextCopier()
    let copied = remember { mutableStateOf("Copy") }
    Row(horizontalArrangement: .spacedBy(16), verticalAlignment: .center) {
        StatsText("Stats for nerds", size: size.textSize, lineHeight: size.lineHeight)
        if !size.television {
            if let copier {
                StatsButton(copied.value) {
                    copier.copy(lines.joined(separator: "\n")) {
                        copied.value = $0 ? "Copied" : "Not copied"
                    }
                }
            }
            StatsButton("Close", onClick: onClose)
        }
    }
}

/// Every character as wide as the next, so that nothing jumps as the numbers change.
@Composable
private func StatsText(
    _ text: String,
    modifier: Modifier = .empty,
    size: CGFloat = statsTextSize,
    lineHeight: CGFloat = statsLineHeight,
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
    ) { placed in
        StatsText(
            label,
            modifier: placed.clickable { onClick() }
                .background(Color(1, 1, 1, 0.18), shape: .rounded(4))
                .padding(horizontal: 8, vertical: 4),
        )
    }
}
