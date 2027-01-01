import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let intro = "Test screens for each UI component."
/// The widest the phone's rows get.
private let rowsWidth: CGFloat = 560

/// Lists the component test screens. `onOpen` opens one. In the TV style rows of buttons, in the phone style a list under a bar with Back.
@Composable
public func ComponentGalleryScreen(onOpen: @escaping (Demo) -> Void, onBack: @escaping () -> Void) {
    // The demo opened last, so Back lands on it instead of the first button.
    let lastOpened = rememberSaveable { mutableStateOf(0) }
    GeometricBackground(modifier: underPlatformTopBar()) { hazeState in
        if LocalLayoutStyle.current == .phone {
            ProvideTopBarScroll {
                Box(Modifier.empty.fillMaxSize()) {
                    // What the bar's glass blurs as the buttons scroll under it.
                    Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)) {
                        DemoList(hazeState: hazeState, top: glassTopBarHeight(), lastOpened: lastOpened, onOpen: onOpen)
                    }
                    GlassTopBar("Components", hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
                        TopBarBackButton(hazeState: hazeState, onClick: onBack)
                    })
                }
            }
        } else {
            ProvideTopBarScroll {
                Scaffold(topBar: {
                    Box {
                        if showsBackButton(layout: LocalLayoutStyle.current, input: LocalInputStyle.current) {
                            BarGlass(hazeState: hazeState)
                        }
                        CoreUI.TopAppBar(title: { GalleryTitle() },
                                         navigationIcon: { GlassBackButton(hazeState: hazeState, onClick: onBack) })
                    }
                }) { insets in
                    // What the bar's glass blurs as the buttons scroll under it.
                    Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)) {
                        DemoButtons(hazeState: hazeState, top: insets.top, lastOpened: lastOpened, onOpen: onOpen)
                    }
                }
            }
        }
    }
}

@Composable
private func GalleryTitle() {
    BasicText("Components", style: LocalAppTypography.current.titleLarge.copy(color: LocalGlassColors.current.onGlass))
}

@Composable
private func DemoButtons(hazeState: HazeState, top: CGFloat, lastOpened: MutableState<Int>, onOpen: @escaping (Demo) -> Void) {
    let scroll = rememberScrollState()
    let first = remember { FocusRequester() }
    let rows = galleryRows(Demo.allCases, of: galleryButtonsPerRow(window: LocalWindowClass.current))
    let ink = LocalGlassColors.current.onGlass
    TopBarFollowsColumn(scroll)
    Box(Modifier.empty.fillMaxSize(), contentAlignment: .center) {
        Column(Modifier.empty
            .fillMaxWidth()
            .verticalScroll(scroll)
            .windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
            .padding(top: top, bottom: 24), spacing: 24, horizontalAlignment: .center) {
            BasicText(intro + " BACK returns here.", style: LocalAppTypography.current.bodyMedium.copy(color: ink.copy(alpha: 0.75)))
            for (index, demos) in rows.enumerated() {
                key(index) {
                    Row(spacing: 24) {
                        for demo in demos {
                            key(demo) {
                                let place = Demo.allCases.firstIndex(of: demo) ?? 0
                                HourGlassButton(demo.title, hazeState: hazeState,
                                                onClick: {
                                                    lastOpened.value = place
                                                    onOpen(demo)
                                                },
                                                modifier: place == lastOpened.value ? Modifier.empty.focusRequester(first) : .empty)
                            }
                        }
                    }
                }
            }
        }
    }
    // Refused in touch mode, so nothing is lit under a finger.
    LaunchedEffect(true) { _ in _ = await first.requestWhenReady() }
}

@Composable
private func DemoList(hazeState: HazeState, top: CGFloat, lastOpened: MutableState<Int>, onOpen: @escaping (Demo) -> Void) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let first = remember { FocusRequester() }
    let typography = LocalAppTypography.current
    let ink = onBackgroundColor()
    Column(Modifier.empty.fillMaxSize().verticalScroll(scroll), horizontalAlignment: .center) {
        Column(Modifier.empty
            .widthIn(max: rowsWidth)
            .fillMaxWidth()
            .windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
            .padding(start: side, top: top, end: side, bottom: 12), spacing: 12) {
            BasicText(intro, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.75)))
            for (index, demo) in Demo.allCases.enumerated() {
                key(demo) {
                    HourGlassRow(onClick: {
                        lastOpened.value = index
                        onOpen(demo)
                    }, modifier: (index == lastOpened.value ? Modifier.empty.focusRequester(first) : .empty).fillMaxWidth()) { rowInk in
                        BasicText(demo.title, style: typography.labelLarge.copy(color: rowInk))
                    }
                }
            }
        }
    }
    LaunchedEffect(true) { _ in _ = await first.requestWhenReady() }
}
