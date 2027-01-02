import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// How far one Up or Down press scrolls the license text.
private let scrollStep: CGFloat = 160
/// The list's width on a television; elsewhere the TV layout is read closer.
private let televisionListWidth: CGFloat = 460
private let windowListWidth: CGFloat = 300
private let paneShape = Shape.rounded(24)

/// The list of `credits` and, beside it, the text for the one focused (or picked) last: the TV
/// style, and what every form without its own version draws.
@Composable
func CreditPane(_ credits: [Credit], hazeState: HazeState) {
    let current = remember { mutableStateOf(0) }
    let textRequester = remember { FocusRequester() }
    let width = LocalDeviceKind.current == .tv ? televisionListWidth : windowListWidth
    Row(Modifier.empty.fillMaxSize(), spacing: 24) {
        LazyColumn(Modifier.empty.width(width).fillMaxHeight(), verticalArrangement: .spacedBy(4)) {
            list in
            list.itemsIndexed(
                credits,
                key: { _, credit in credit.name },
                contentType: { _, _ in "credit" },
            ) { index, credit in
                CreditRow(
                    credit,
                    hazeState: hazeState,
                    selected: index == current.value,
                    modifier: .empty,
                    onFocused: { current.value = index },
                    onClick: {
                        current.value = index
                        textRequester.requestFocus()
                    },
                )
            }
        }
        if !credits.isEmpty {
            let shown = credits[min(current.value, credits.count - 1)]
            // A new entry's text starts at its top.
            Box(Modifier.empty.weight(1).fillMaxHeight()) {
                key(shown.name) {
                    CreditText(shown, hazeState: hazeState, requester: textRequester)
                }
            }
        }
    }
}

/// The entry's text on glass: focusable, Up and Down scroll it; Left is left alone so it returns to
/// the list.
@Composable
private func CreditText(_ credit: Credit, hazeState: HazeState, requester: FocusRequester) {
    let colors = LocalGlassColors.current
    let listState = rememberLazyListState()
    let scope = rememberCoroutineScope()
    let focused = remember { mutableStateOf(false) }
    let lines = remember(credit.name) { paragraphs(of: credit.notice) }
    LazyColumn(
        Modifier.empty
            .fillMaxSize()
            .clip(paneShape)
            .hourGlass(
                hazeState,
                shape: paneShape,
                tint: colors.tint(colors.isDark ? 0.14 : 0.3),
                blurRadius: 12,
                borderAlpha: focused.value ? 0.55 : 0.2,
            )
            .focusRequester(requester)
            .onFocusChanged { focused.value = $0.isFocused }
            .onPreviewKeyEvent { event in
                scrolls(event, list: listState, scope: scope)
            }
            .focusable(),
        state: listState,
        contentPadding: EdgeInsets(left: 28, top: 28, right: 28, bottom: 28),
        verticalArrangement: .spacedBy(8),
    ) { list in
        list.item(key: "heading", contentType: "heading") {
            Column(spacing: 8) { CreditHeading(credit) }
        }
        list.itemsIndexed(lines, key: { index, _ in index }, contentType: { _, _ in "paragraph" }) {
            _,
            paragraph in
            NoticeParagraph(paragraph)
        }
    }
}

/// Up and Down scroll the text while there is more of it that way.
private func scrolls(_ event: KeyEvent, list: LazyListState, scope: TaskScope) -> Bool {
    if event.type != .KeyDown { return false }
    let down = event.key == Key.DirectionDown && list.canScrollForward
    let up = event.key == Key.DirectionUp && list.canScrollBackward
    if !down && !up { return false }
    let step = down ? scrollStep : -scrollStep
    scope.launch { await list.animateScrollBy(step) }
    return true
}
