import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

let commonSenseHint = "Pick any title to add or fix its review, or to set its age yourself"
private let emptyLibrary = "Your movies and shows show here after a sync"

/// Where the A–Z rail asked the list to go (`number` counts the asks, so the same letter jumps
/// again).
struct ListJump: Hashable {
    var index = 0
    var number = 0
}

/// The list's place of the first of every title: after `leading` lines, Sync now, Couldn't find,
/// and its heading.
func allTitlesStart(_ state: CommonSenseState, leading: Int) -> Int {
    leading + 1 + (state.couldNotFind.isEmpty ? 0 : 1 + state.couldNotFind.count) + 1
}

/// All / Movies / Shows.
@Composable
func KindFilter(
    _ picked: TitleKind,
    hazeState: HazeState,
    onEvent: @escaping (CommonSenseEvent) -> Void,
) {
    let kinds = TitleKind.allCases
    PlatformSegmented(
        kinds.map(\.label),
        selected: kinds.firstIndex(of: picked) ?? 0,
        onSelect: { onEvent(.kindPicked(kinds[$0])) },
    ) { placed in
        ToggleGroup(
            kinds.enumerated()
                .map { index, kind in
                    Toggle(label: kind.label, key: index, selected: kind == picked)
                },
            hazeState: hazeState,
            onClick: { onEvent(.kindPicked(kinds[$0.key])) },
            modifier: placed,
        )
    }
}

/// Sync now, the titles not found, then every title.
func titleItems(
    _ list: LazyListScope,
    state: CommonSenseState,
    lineModifier: Modifier,
    first: FocusRequester,
    onEvent: @escaping (CommonSenseEvent) -> Void,
) {
    list.item(key: "sync", contentType: "line") {
        Line(
            "Sync now",
            detail: state.syncDetail,
            onClick: { onEvent(.syncClicked) },
            modifier: lineModifier.focusRequester(first),
        )
    }
    titleSection(
        list,
        section: "not-found",
        heading: "Couldn't find (\(state.couldNotFind.count))",
        titles: state.couldNotFind,
        lineModifier: lineModifier,
        onEvent: onEvent,
    )
    if state.allTitles.isEmpty {
        let empty =
            state.query.allSatisfy(\.isWhitespace)
            ? emptyLibrary : "Nothing matches \"\(state.query)\""
        list.item(key: "empty", contentType: "heading") { Heading(empty) }
    } else {
        titleSection(
            list,
            section: "all",
            heading: "Every title (\(state.allTitles.count))",
            titles: state.allTitles,
            lineModifier: lineModifier,
            onEvent: onEvent,
        )
    }
}

/// A heading and its titles (nothing when there are none). Keys are prefixed with `section`: a
/// title can be in two.
private func titleSection(
    _ list: LazyListScope,
    section: String,
    heading: String,
    titles: [TitleLine],
    lineModifier: Modifier,
    onEvent: @escaping (CommonSenseEvent) -> Void,
) {
    if titles.isEmpty { return }
    list.item(key: "\(section)-heading", contentType: "heading") { Heading(heading) }
    list.itemsIndexed(
        titles,
        key: { _, line in "\(section)-\(line.itemId)" },
        contentType: { _, _ in "line" },
    ) { _, line in
        Line(
            line.title,
            detail: line.detail,
            onClick: { onEvent(.titleClicked(line.itemId)) },
            modifier: lineModifier,
            age: line.age,
            isOwnAge: line.isOwnAge,
        )
    }
}

@Composable
private func Heading(_ text: String) {
    OnBackgroundText(
        text,
        ink: rememberOnBackgroundColor(),
        style: LocalAppTypography.current.titleMedium,
        modifier: Modifier.empty.padding(start: 4, top: 16),
        alpha: 0.8,
    )
}

/// One line: `label` over `detail`, and the badge with `age` at the end when it has one (red when
/// it's your own).
@Composable
private func Line(
    _ label: String,
    detail: String?,
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
    age: Int? = nil,
    isOwnAge: Bool = false,
) {
    HourGlassRow(onClick: onClick, modifier: modifier) { ink in
        let typography = LocalAppTypography.current
        Row(Modifier.empty.fillMaxWidth(), verticalAlignment: .center) {
            Column(Modifier.empty.weight(1), spacing: 4) {
                BasicText(
                    label,
                    style: typography.titleMedium.copy(color: ink),
                    overflow: .ellipsis,
                    maxLines: 1,
                )
                if let detail {
                    BasicText(
                        detail,
                        style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.8)),
                        overflow: .ellipsis,
                        maxLines: 2,
                    )
                }
            }
            if let age {
                Row(
                    Modifier.empty.padding(start: 12),
                    horizontalArrangement: .spacedBy(6),
                    verticalAlignment: .center,
                ) {
                    CommonSenseMark(
                        checkColor: ink,
                        ringColor: isOwnAge ? ownAgeRed : commonSenseGreen,
                    )
                    BasicText("\(age)+", style: typography.titleMedium.copy(color: ink))
                }
            }
        }
    }
}
