import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The component test screens as rows of buttons under the top bar: the TV style, and what every
/// form without its own version draws.
@Composable
func GalleryList(
    hazeState: HazeState,
    lastOpened: Int,
    onOpen: @escaping (Demo) -> Void,
    onBack: @escaping () -> Void,
) {
    ProvideTopBarScroll {
        Scaffold(topBar: {
            Box {
                if showsBackButton(
                    layout: LocalLayoutStyle.current,
                    input: LocalInputStyle.current,
                ) {
                    BarGlass(hazeState: hazeState)
                }
                CoreUI.TopAppBar(
                    title: { GalleryTitle() },
                    navigationIcon: { GlassBackButton(hazeState: hazeState, onClick: onBack) },
                )
            }
        }) { insets in
            // What the bar's glass blurs as the buttons scroll under it.
            Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)) {
                DemoButtons(
                    hazeState: hazeState,
                    top: insets.top,
                    lastOpened: lastOpened,
                    onOpen: onOpen,
                )
            }
        }
    }
}

@Composable
private func GalleryTitle() {
    BasicText(
        "Components",
        style: LocalAppTypography.current.titleLarge.copy(color: LocalGlassColors.current.onGlass),
    )
}

@Composable
private func DemoButtons(
    hazeState: HazeState,
    top: CGFloat,
    lastOpened: Int,
    onOpen: @escaping (Demo) -> Void,
) {
    let scroll = rememberScrollState()
    let first = remember { FocusRequester() }
    let rows = galleryRows(
        Demo.allCases,
        of: galleryButtonsPerRow(window: LocalWindowClass.current),
    )
    let ink = LocalGlassColors.current.onGlass
    TopBarFollowsColumn(scroll)
    Box(Modifier.empty.fillMaxSize(), contentAlignment: .center) {
        Column(
            Modifier.empty
                .fillMaxWidth()
                .verticalScroll(scroll)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
                .padding(top: top, bottom: 24),
            spacing: 24,
            horizontalAlignment: .center,
        ) {
            BasicText(
                galleryIntro + " BACK returns here.",
                style: LocalAppTypography.current.bodyMedium.copy(color: ink.copy(alpha: 0.75)),
            )
            DemoRows(
                rows,
                hazeState: hazeState,
                lastOpened: lastOpened,
                first: first,
                onOpen: onOpen,
            )
        }
    }
    // Refused in touch mode, so nothing is lit under a finger.
    LaunchedEffect(runOnce) { _ in _ = await first.requestWhenReady() }
}

@Composable
private func DemoRows(
    _ rows: [[Demo]],
    hazeState: HazeState,
    lastOpened: Int,
    first: FocusRequester,
    onOpen: @escaping (Demo) -> Void,
) {
    for (index, demos) in rows.enumerated() {
        key(index) {
            Row(spacing: 24) {
                for demo in demos {
                    key(demo) {
                        let place = Demo.allCases.firstIndex(of: demo) ?? 0
                        HourGlassButton(
                            demo.title,
                            hazeState: hazeState,
                            onClick: { onOpen(demo) },
                            modifier: place == lastOpened
                                ? Modifier.empty.focusRequester(first) : .empty,
                        )
                    }
                }
            }
        }
    }
}
