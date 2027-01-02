import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The widest the rows get.
private let rowsWidth: CGFloat = 560

/// The component test screens in the phone style: a list under a bar with Back.
@Composable
func GalleryListPhone(
    hazeState: HazeState,
    lastOpened: MutableState<Int>,
    onOpen: @escaping (Demo) -> Void,
    onBack: @escaping () -> Void,
) {
    ProvideTopBarScroll {
        Box(Modifier.empty.fillMaxSize()) {
            // What the bar's glass blurs as the buttons scroll under it.
            Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)) {
                DemoList(
                    hazeState: hazeState,
                    top: glassTopBarHeight(),
                    lastOpened: lastOpened,
                    onOpen: onOpen,
                )
            }
            GlassTopBar(
                "Components",
                hazeState: hazeState,
                modifier: Modifier.empty.align(.topCenter),
                start: {
                    TopBarBackButton(hazeState: hazeState, onClick: onBack)
                },
            )
        }
    }
}

@Composable
private func DemoList(
    hazeState: HazeState,
    top: CGFloat,
    lastOpened: MutableState<Int>,
    onOpen: @escaping (Demo) -> Void,
) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let first = remember { FocusRequester() }
    let typography = LocalAppTypography.current
    let ink = onBackgroundColor()
    Column(Modifier.empty.fillMaxSize().verticalScroll(scroll), horizontalAlignment: .center) {
        Column(
            Modifier.empty
                .widthIn(max: rowsWidth)
                .fillMaxWidth()
                .windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
                .padding(start: side, top: top, end: side, bottom: 12),
            spacing: 12,
        ) {
            BasicText(
                galleryIntro,
                style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.75)),
            )
            for (index, demo) in Demo.allCases.enumerated() {
                key(demo) {
                    HourGlassRow(
                        onClick: {
                            lastOpened.value = index
                            onOpen(demo)
                        },
                        modifier: (index == lastOpened.value
                            ? Modifier.empty.focusRequester(first) : .empty)
                            .fillMaxWidth(),
                    ) { rowInk in
                        BasicText(demo.title, style: typography.labelLarge.copy(color: rowInk))
                    }
                }
            }
        }
    }
    LaunchedEffect(runOnce) { _ in _ = await first.requestWhenReady() }
}
