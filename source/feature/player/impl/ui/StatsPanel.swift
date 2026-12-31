import CoreUI
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// "Stats for nerds": a see-through panel at the top left over the video, read once a second. Only it is drawn again.

private let panelWidth: CGFloat = 420
private let statsEveryMillis: UInt64 = 1000
private let statsTextSize: CGFloat = 12
private let statsLineHeight: CGFloat = 15

/// The panel, `top` from the top (below the title while that shows). Nothing but its two buttons takes a click.
@Composable
func StatsPanel(_ facts: StatsFacts, engine: any VideoEngine, top: CGFloat, onClose: @escaping () -> Void) {
    let lines = remember { mutableStateOf([String]()) }
    let history = remember { mutableStateOf(StatsHistory()) }
    let room = remember { mutableStateOf(StatsScreen?.none) }
    let shownFacts = rememberUpdatedState(facts)
    let density = Double(LocalDensity.current.density)
    let copier = platformTextCopier()
    let copied = remember { mutableStateOf("Copy") }

    LaunchedEffect(ObjectIdentifier(engine)) { _ in
        while !Task.isCancelled {
            let stats = engine.stats
            history.value.add(stats)
            lines.value = statsLines(shownFacts.value, stats: stats, history: history.value, screen: room.value)
            try? await Task.sleep(nanoseconds: statsEveryMillis * 1_000_000)
        }
    }

    Box(Modifier.empty.fillMaxSize().onSizeChanged {
        room.value = StatsScreen(width: Double($0.width), height: Double($0.height), pixelRatio: density)
    }) {
        Column(Modifier.empty.align(.topStart).padding(start: 16, top: top, end: 16).width(panelWidth)
                   .background(Color(0, 0, 0, 0.72), shape: .rounded(8)).padding(10)) {
            Row(horizontalArrangement: .spacedBy(16), verticalAlignment: .center) {
                StatsText("Stats for nerds")
                if let copier {
                    StatsButton(copied.value) {
                        copier.copy(lines.value.joined(separator: "\n")) { copied.value = $0 ? "Copied" : "Not copied" }
                    }
                }
                StatsButton("Close", onClick: onClose)
            }
            for (index, line) in lines.value.enumerated() {
                key(index) { StatsText(line) }
            }
        }
    }
}

/// Every character as wide as the next, so that nothing jumps as the numbers change.
@Composable
private func StatsText(_ text: String, modifier: Modifier = .empty) {
    BasicText(text, modifier: modifier,
              style: LocalAppTypography.current.labelSmall.copy(color: Color(0xFFFFFFFF), fontSize: statsTextSize.sp,
                                                                fontFamily: .Monospace, lineHeight: statsLineHeight.sp))
}

@Composable
private func StatsButton(_ label: String, onClick: @escaping () -> Void) {
    StatsText(label, modifier: Modifier.empty.clickable { onClick() }.background(Color(1, 1, 1, 0.18), shape: .rounded(4))
                  .padding(horizontal: 8, vertical: 4))
}
