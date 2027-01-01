import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let intro = "Art and open-source software used by this app, with their licenses."
/// How far one Up or Down press scrolls the license text.
private let scrollStep: CGFloat = 160
/// The list's width on a television; elsewhere the TV layout is read closer.
private let televisionListWidth: CGFloat = 460
private let windowListWidth: CGFloat = 300
private let paneShape = Shape.rounded(24)
private let lineShape = Shape.rounded(14)

/// Two tabs, Art and Open source. In the TV style each is a list on the left and the focused entry's license or attribution text on the
/// right; in the phone style the list alone, and a tap opens the text in a sheet.
///
/// D-pad: Up/Down moves through the list and the right pane follows. OK (or Right) moves into the text, where Up/Down scroll it. Left
/// goes back to the list.
@Composable
public func AttributionsScreen(art: [Credit], openSource: [Credit], onBack: @escaping () -> Void) {
    let tab = rememberSaveable { mutableStateOf(0) }
    let phone = LocalLayoutStyle.current == .phone
    let credits = tab.value == 0 ? art : openSource
    let tabs = [Toggle(label: "Art (\(art.count))", key: 0, selected: tab.value == 0),
                Toggle(label: "Open source (\(openSource.count))", key: 1, selected: tab.value == 1)]
    GeometricBackground(modifier: underPlatformTopBar()) { hazeState in
        if phone {
            ProvideTopBarScroll {
                Box(Modifier.empty.fillMaxSize()) {
                    AttributionsContent(tabs, credits: credits, top: glassTopBarHeight(), hazeState: hazeState,
                                        onTab: { tab.value = $0 })
                    GlassTopBar("Attributions", hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
                        TopBarBackButton(hazeState: hazeState, onClick: onBack)
                    })
                }
            }
        } else {
            Scaffold(topBar: {
                CoreUI.TopAppBar(title: { AttributionsTitle() }, navigationIcon: {
                    GlassBackButton(hazeState: hazeState, onClick: onBack)
                })
            }) { insets in
                AttributionsContent(tabs, credits: credits, top: insets.top, hazeState: hazeState, onTab: { tab.value = $0 })
            }
        }
    }
}

@Composable
private func AttributionsTitle() {
    BasicText("Attributions", style: LocalAppTypography.current.titleLarge.copy(color: LocalGlassColors.current.onGlass))
}

@Composable
private func AttributionsContent(_ tabs: [Toggle], credits: [Credit], top: CGFloat, hazeState: HazeState,
                                 onTab: @escaping (Int) -> Void) {
    let side = screenSidePadding()
    let ink = LocalGlassColors.current.onGlass
    let selected = tabs.first(where: \.selected)?.key ?? 0
    Column(Modifier.empty
        .fillMaxSize()
        .windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
        .padding(start: side, top: top, end: side, bottom: 12), spacing: 16) {
        BasicText(intro, style: LocalAppTypography.current.bodyMedium.copy(color: ink.copy(alpha: 0.75)))
        ToggleGroup(tabs, hazeState: hazeState, onClick: { onTab($0.key) }, requestInitialFocus: true)
        // Keyed on the tab, so switching tabs starts the list and the text at the top.
        key(selected) {
            Box(Modifier.empty.fillMaxWidth().weight(1)) {
                if LocalLayoutStyle.current == .phone {
                    CreditList(credits, hazeState: hazeState)
                } else {
                    CreditBrowser(credits, hazeState: hazeState)
                }
            }
        }
    }
}

/// The phone's list; a tap shows the entry's text in a sheet.
@Composable
private func CreditList(_ credits: [Credit], hazeState: HazeState) {
    let opened = remember { mutableStateOf(Credit?.none) }
    LazyColumn(Modifier.empty.fillMaxSize(), verticalArrangement: .spacedBy(4)) { list in
        list.itemsIndexed(credits, key: { _, credit in credit.name }, contentType: { _, _ in "credit" }) { _, credit in
            CreditRow(credit, hazeState: hazeState, selected: false, modifier: .empty, onFocused: {},
                      onClick: { opened.value = credit })
        }
    }
    if let credit = opened.value {
        HourGlassSheet(onDismiss: { opened.value = nil }, spacing: 8) {
            CreditHeading(credit)
            for (index, paragraph) in paragraphs(of: credit.notice).enumerated() {
                key(index) { NoticeParagraph(paragraph) }
            }
        }
    }
}

/// The list of `credits` and, beside it, the text for the one focused (or picked) last.
@Composable
private func CreditBrowser(_ credits: [Credit], hazeState: HazeState) {
    let current = remember { mutableStateOf(0) }
    let textRequester = remember { FocusRequester() }
    let width = LocalDeviceKind.current == .tv ? televisionListWidth : windowListWidth
    Row(Modifier.empty.fillMaxSize(), spacing: 24) {
        LazyColumn(Modifier.empty.width(width).fillMaxHeight(), verticalArrangement: .spacedBy(4)) { list in
            list.itemsIndexed(credits, key: { _, credit in credit.name }, contentType: { _, _ in "credit" }) { index, credit in
                CreditRow(credit, hazeState: hazeState, selected: index == current.value, modifier: .empty,
                          onFocused: { current.value = index },
                          onClick: {
                              current.value = index
                              textRequester.requestFocus()
                          })
            }
        }
        if !credits.isEmpty {
            let shown = credits[min(current.value, credits.count - 1)]
            // A new entry's text starts at its top.
            Box(Modifier.empty.weight(1).fillMaxHeight()) {
                key(shown.name) { CreditText(shown, hazeState: hazeState, requester: textRequester) }
            }
        }
    }
}

/// The entry's text on glass: focusable, Up and Down scroll it; Left is left alone so it returns to the list.
@Composable
private func CreditText(_ credit: Credit, hazeState: HazeState, requester: FocusRequester) {
    let colors = LocalGlassColors.current
    let listState = rememberLazyListState()
    let scope = rememberCoroutineScope()
    let focused = remember { mutableStateOf(false) }
    let lines = remember(credit.name) { paragraphs(of: credit.notice) }
    LazyColumn(Modifier.empty
        .fillMaxSize()
        .clip(paneShape)
        .hourGlass(hazeState, shape: paneShape, tint: colors.tint(colors.isDark ? 0.14 : 0.3), blurRadius: 12,
                   borderAlpha: focused.value ? 0.55 : 0.2)
        .focusRequester(requester)
        .onFocusChanged { focused.value = $0.isFocused }
        .onPreviewKeyEvent { event in
            if event.type != .KeyDown { return false }
            let down = event.key == Key.DirectionDown && listState.canScrollForward
            let up = event.key == Key.DirectionUp && listState.canScrollBackward
            if !down && !up { return false }
            let step = down ? scrollStep : -scrollStep
            scope.launch { await listState.animateScrollBy(step) }
            return true
        }
        .focusable(), state: listState, contentPadding: EdgeInsets(left: 28, top: 28, right: 28, bottom: 28),
               verticalArrangement: .spacedBy(8)) { list in
        list.item(key: "heading", contentType: "heading") {
            Column(spacing: 8) { CreditHeading(credit) }
        }
        list.itemsIndexed(lines, key: { index, _ in index }, contentType: { _, _ in "paragraph" }) { _, paragraph in
            NoticeParagraph(paragraph)
        }
    }
}

/// Name, detail and address, one under the other. Call it inside a column.
@Composable
private func CreditHeading(_ credit: Credit) {
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    BasicText(credit.name, style: typography.titleLarge.copy(color: ink))
    if !credit.detail.isEmpty {
        BasicText(credit.detail, style: typography.bodySmall.copy(color: ink.copy(alpha: 0.75)))
    }
    if let url = credit.url {
        BasicText(url, style: typography.bodySmall.copy(color: ink.copy(alpha: 0.75)))
    }
}

@Composable
private func NoticeParagraph(_ text: String) {
    BasicText(text, style: LocalAppTypography.current.bodyMedium.copy(color: LocalGlassColors.current.onGlass))
}

@Composable
private func CreditRow(_ credit: Credit, hazeState: HazeState, selected: Bool, modifier: Modifier,
                       onFocused: @escaping () -> Void, onClick: @escaping () -> Void) {
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    Column(modifier
        .fillMaxWidth()
        .clip(lineShape)
        .onFocusChanged { if $0.isFocused { onFocused() } }
        .clickable(interactionSource: source, indication: pressIndication(), role: .button, onClick: onClick)
        .glassPill(hazeState, selected: selected, focused: lit, shape: lineShape)
        .padding(horizontal: 18, vertical: 10)) {
        BasicText(credit.name, style: typography.titleSmall.copy(color: ink), overflow: .ellipsis, maxLines: 1)
        if !credit.detail.isEmpty {
            BasicText(credit.detail, style: typography.bodySmall.copy(color: ink.copy(alpha: 0.7)), overflow: .ellipsis, maxLines: 1)
        }
    }
}
