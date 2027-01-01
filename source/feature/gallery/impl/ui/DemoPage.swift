import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A demo's page over the drawn background.
@Composable
func DemoScreen(_ demo: Demo, onBack: @escaping () -> Void, spacing: CGFloat = 24, overlay: @escaping (HazeState) -> Void = { _ in },
                content: @escaping (HazeState) -> Void) {
    GeometricBackground(modifier: underPlatformTopBar()) { hazeState in
        DemoPage(demo, hazeState: hazeState, onBack: onBack, spacing: spacing, overlay: { overlay(hazeState) }, content: { content(hazeState) })
    }
}

/// A demo's title, hint and `content` in the middle, scrolling when it is taller than the screen; `overlay` is drawn over the whole screen.
/// In the TV style the first control takes the focus; in the phone style the title is in a top bar with Back.
@Composable
func DemoPage(_ demo: Demo, hazeState: HazeState, onBack: @escaping () -> Void, spacing: CGFloat = 24, overlay: @escaping () -> Void = {},
              content: @escaping () -> Void) {
    // The sheets blur the page they open over.
    CompositionLocalProvider(LocalHazeState.provides(hazeState)) {
        if LocalLayoutStyle.current == .phone {
            PhoneDemoPage(demo, hazeState: hazeState, onBack: onBack, spacing: spacing, overlay: overlay, content: content)
        } else {
            WideDemoPage(demo, hazeState: hazeState, onBack: onBack, spacing: spacing, overlay: overlay, content: content)
        }
    }
}

@Composable
private func PhoneDemoPage(_ demo: Demo, hazeState: HazeState, onBack: @escaping () -> Void, spacing: CGFloat,
                           overlay: @escaping () -> Void, content: @escaping () -> Void) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let ink = onBackgroundColor()
    ProvideTopBarScroll {
        Box(Modifier.empty.fillMaxSize()) {
            TopBarFollowsColumn(scroll)
            Column(Modifier.empty
                .fillMaxSize()
                .glassSource(hazeState, zIndex: 1)
                .verticalScroll(scroll)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
                .padding(start: side, top: glassTopBarHeight(), end: side, bottom: 16), spacing: spacing, horizontalAlignment: .center) {
                BasicText(demo.hint, modifier: Modifier.empty.fillMaxWidth(),
                          style: LocalAppTypography.current.bodyMedium.copy(color: ink.copy(alpha: 0.75)))
                content()
            }
            overlay()
            GlassTopBar(demo.title, hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
                TopBarBackButton(hazeState: hazeState, onClick: onBack)
            })
        }
    }
}

@Composable
private func WideDemoPage(_ demo: Demo, hazeState: HazeState, onBack: @escaping () -> Void, spacing: CGFloat,
                          overlay: @escaping () -> Void, content: @escaping () -> Void) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let first = remember { FocusRequester() }
    Box(Modifier.empty.fillMaxSize()) {
        BackBar(hazeState: hazeState, onBack: onBack, modifier: Modifier.empty.zIndex(1))
        Column(Modifier.empty.fillMaxSize().windowInsetsPadding(.safeDrawing).padding(bottom: 16)) {
            ScreenHeader(demo.title, hint: demo.hint, top: 24, back: { BackButtonRoom() })
            BoxWithConstraints(Modifier.empty.fillMaxWidth().weight(1)) { constraints in
                Column(Modifier.empty.fillMaxSize().verticalScroll(scroll)) {
                    // In the middle while it fits.
                    Box(Modifier.empty.fillMaxWidth().heightIn(min: constraints.maxHeight), contentAlignment: .center) {
                        Column(Modifier.empty
                            .padding(horizontal: side, vertical: 12)
                            .focusRequester(first)
                            .focusGroup(), spacing: spacing, horizontalAlignment: .center) {
                            content()
                        }
                    }
                }
            }
        }
        overlay()
    }
    LaunchedEffect(true) { _ in _ = await first.requestWhenReady() }
}

/// A line of read-out text under a demo, showing what the component reported.
@Composable
func Readout(_ text: String) {
    BasicText(text, style: LocalAppTypography.current.bodyLarge.copy(color: LocalGlassColors.current.onGlass))
}

/// A row of a demo's controls, which scrolls sideways where the screen is too narrow for it.
@Composable
func DemoRow(spacing: CGFloat = 16, verticalAlignment: VAlign = .center, content: @escaping () -> Void) {
    Row(Modifier.empty.horizontalScroll(rememberScrollState()).padding(8), spacing: spacing, verticalAlignment: verticalAlignment) {
        content()
    }
}
