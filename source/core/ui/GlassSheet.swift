import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let sheetCorner: CGFloat = 28
/// The most of the window's height a sheet from the bottom or in the middle takes.
private let sheetHeightShare: CGFloat = 0.85

/// A sheet in its own window: options to pick from, the full text of something, details. Show it
/// with `if open { … }`; it's gone when `onDismiss` runs, which Back and a tap outside call. It is
/// a panel at the `side` in the TV style, a sheet from the bottom in the phone style
/// (`LayoutStyle`).
///
/// `spacing` is between the items; the Kotlin sheets have none and space with `Spacer`s.
///
/// Its own window keeps the focus inside and gives it back when it closes. Focus starts nowhere in
/// a new window: give the first item a `FocusRequester` and call `requestWhenReady` in a
/// `LaunchedEffect`.
@Composable
public func HourGlassSheet(
    onDismiss: @escaping () -> Void,
    side: PanelSide = .end,
    size: PanelSize = .large,
    spacing: CGFloat = 0,
    content: @escaping () -> Void,
) {
    ReturnsFocusOnClose()
    PlatformSheet(onDismiss: onDismiss, spacing: spacing, content: content) {
        OwnSheet(onDismiss: onDismiss, side: side, size: size, spacing: spacing, content: content)
    }
}

/// The app's own sheet.
@Composable
private func OwnSheet(
    onDismiss: @escaping () -> Void,
    side: PanelSide,
    size: PanelSize,
    spacing: CGFloat,
    content: @escaping () -> Void,
) {
    // Read here, so the sheet's colour is that of the screen it opens over.
    let placement = sheetPlacement(
        device: LocalDeviceKind.current,
        window: LocalWindowClass.current,
    )
    // A bottom or centred sheet lies over the page's text: glass over that page, blurred, and
    // darker than a side panel.
    let shade = LocalGlassColors.current.shade(placement == .side ? 0.75 : 0.8)
    // The page's own glass source. The sheet's window is another, and not every device blurs behind
    // a window.
    let hazeState = LocalHazeState.current
    var properties = DialogProperties(
        usePlatformDefaultWidth: false,
        decorFitsSystemWindows: false,
        scrimAlpha: 0.35,
    )
    properties.blurBehindRadius = 24  // Android 12 and up blur the screen behind
    Dialog(onDismissRequest: onDismiss, properties: properties) {
        SheetWindow(
            placement: placement,
            fromStart: side == .start,
            size: size,
            spacing: spacing,
            shade: shade,
            hazeState: hazeState,
            onDismiss: onDismiss,
            content: content,
        )
    }
}

/// The dialog's window: a tap outside the sheet closes it, and the sheet slides in once.
@Composable
private func SheetWindow(
    placement: SheetPlacement,
    fromStart: Bool,
    size: PanelSize,
    spacing: CGFloat,
    shade: Color,
    hazeState: HazeState,
    onDismiss: @escaping () -> Void,
    content: @escaping () -> Void,
) {
    let outside = remember { MutableInteractionSource() }
    let shown = remember { MutableTransitionState(false) }
    let windowHeight = LocalWindowInfo.current.containerSize.height
    shown.targetState = true
    Box(Modifier.empty.fillMaxSize()) {
        Box(
            Modifier.empty.fillMaxSize()
                .focusProperties { $0.canFocus = false }
                .clickable(interactionSource: outside, indication: nil, onClick: onDismiss)
        ) {}
        // A panel in the middle stays clear of the system's bars as a whole; one that touches an edge
        // keeps only its content clear.
        Box(
            placement == .center
                ? Modifier.empty.fillMaxSize().safeDrawingPadding() : Modifier.empty.fillMaxSize(),
            contentAlignment: sheetAlignment(placement, fromStart: fromStart),
        ) {
            AnimatedVisibility(
                visibleState: shown,
                enter: sheetEnter(placement, fromStart: fromStart),
            ) { _ in
                SheetColumn(
                    placement: placement,
                    fromStart: fromStart,
                    size: size,
                    spacing: spacing,
                    shade: shade,
                    hazeState: hazeState,
                    maxHeight: windowHeight * sheetHeightShare,
                    content: content,
                )
            }
        }
    }
}

private func sheetAlignment(_ placement: SheetPlacement, fromStart: Bool) -> Alignment {
    switch placement {
        case .bottom: .bottomCenter
        case .center: .center
        default: fromStart ? .centerStart : .centerEnd
    }
}

private func sheetEnter(_ placement: SheetPlacement, fromStart: Bool) -> EnterTransition {
    switch placement {
        case .side: slideInHorizontally { fromStart ? -$0 : $0 } + fadeIn()
        case .bottom: slideInVertically { $0 } + fadeIn()
        case .center: scaleIn(initialScale: 0.92) + fadeIn()
    }
}

private func sheetShape(_ placement: SheetPlacement, fromStart: Bool) -> Shape {
    switch placement {
        case .side:
            fromStart
                // swiftlint:disable:next void_function_in_ternary - the branches are values
                ? .rounded(topEnd: sheetCorner, bottomEnd: sheetCorner)
                : .rounded(topStart: sheetCorner, bottomStart: sheetCorner)
        case .bottom: .rounded(topStart: sheetCorner, topEnd: sheetCorner)
        case .center: .rounded(sheetCorner)
    }
}

/// The sheet itself: dark glass, rounded on the edges that don't touch the window's.
@Composable
private func SheetColumn(
    placement: SheetPlacement,
    fromStart: Bool,
    size: PanelSize,
    spacing: CGFloat,
    shade: Color,
    hazeState: HazeState,
    maxHeight: CGFloat,
    content: @escaping () -> Void,
) {
    let shape = sheetShape(placement, fromStart: fromStart)
    let absorbing = remember { MutableInteractionSource() }
    let scroll = rememberScrollState()
    let sized: Modifier =
        switch placement {
            case .side: Modifier.empty.fillMaxHeight().padding(vertical: 8).width(size.rawValue)
            case .bottom: Modifier.empty.fillMaxWidth().heightIn(max: maxHeight)
            case .center:
                Modifier.empty.padding(24).widthIn(max: size.rawValue).fillMaxWidth()
                    .heightIn(max: maxHeight)
        }
    let insets: Modifier =
        switch placement {
            case .side: Modifier.empty.safeDrawingPadding()
            case .bottom: Modifier.empty.windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
            case .center: Modifier.empty
        }
    Column(
        sized
            .clip(shape)
            .hourGlass(hazeState, shape: shape, tint: shade, blurRadius: 32, solidBlur: true)
            .border(1, Color(1, 1, 1, 0.2), shape: shape)
            // Taps on the sheet stop here.
            .focusProperties { $0.canFocus = false }
            .clickable(interactionSource: absorbing, indication: nil, onClick: {})
            .then(insets)
            .verticalScroll(scroll)
            .padding(24),
        spacing: spacing,
    ) {
        content()
    }
}
