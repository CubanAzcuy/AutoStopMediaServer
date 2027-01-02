import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let posterSeeds: [Int32] = [1, 4, 8]
private let pictureSources = ["Generated", "Poster 1", "Poster 2", "Poster 3"]
private let backgroundModes = ["Picture", "Colour field"]
private let glassSizes = ["Glass card", "Full-screen glass"]
private let cardShape = Shape.rounded(24)

/// What the backdrop demo has been set to.
private struct BackdropDemoState: DemoState {
    var source = 1
    var mode = 0
    var fullScreen = 0
    var blur: Float = 12
}

/// BackgroundImage with a stand-in for a server image: made-up colour posters (ColorPosters) go
/// through exactly the path a downloaded movie or show image will take.
@Composable
func BackdropDemo(onBack: @escaping () -> Void) {
    let state = remember { mutableStateOf(BackdropDemoState()) }
    let posters = remember { posterSeeds.map { posterBitmap(ColorPosters.make(seed: $0)) } }
    let generated = remember { mutableStateOf(ImageBitmap?.none) }
    let seed = LocalBackgroundSeed.current
    let window = LocalWindowInfo.current.containerSize
    let tall = window.height > window.width
    LaunchedEffect(seed, tall) { _ in
        generated.value = await GeometricImages.image(seed: seed, palette: .purple, tall: tall)
    }
    let source = state.value.source
    let image = source == 0 ? generated.value : posters[source - 1]
    if let image {
        // Picture: the image itself. Colour field: only its 5x5 colours, stretched smooth.
        if state.value.mode == 0 {
            BackgroundImage(image, modifier: underPlatformTopBar()) { hazeState in
                BackdropBody(
                    state: state.value,
                    update: { change in state.value = change(state.value) },
                    image: image,
                    hazeState: hazeState,
                    onBack: onBack,
                )
            }
        } else {
            let colors = remember(ObjectIdentifier(image)) { image.sampleColors() }
            ColorFieldBackground(colors, modifier: underPlatformTopBar()) { hazeState in
                BackdropBody(
                    state: state.value,
                    update: { change in state.value = change(state.value) },
                    image: image,
                    hazeState: hazeState,
                    onBack: onBack,
                )
            }
        }
    }
}

/// Full-screen glass: one glass layer over the whole background, blurred by the slider. The
/// controls sit on it, so their glass frosts the blurred layer (on every Android version).
@Composable
private func BackdropBody(
    state: BackdropDemoState,
    update: @escaping Update<BackdropDemoState>,
    image: ImageBitmap,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
    if state.fullScreen == 1 {
        FullScreenGlass(
            hazeState,
            blurRadius: CGFloat(state.blur),
            tint: LocalGlassColors.current.tint(0.10),
        ) { layer in
            BackdropControls(
                state: state,
                update: update,
                image: image,
                hazeState: layer,
                onBack: onBack,
            )
        }
    } else {
        BackdropControls(
            state: state,
            update: update,
            image: image,
            hazeState: hazeState,
            onBack: onBack,
        )
    }
}

@Composable
private func BackdropControls(
    state: BackdropDemoState,
    update: @escaping Update<BackdropDemoState>,
    image: ImageBitmap,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
    DemoPage(.backdrop, hazeState: hazeState, onBack: onBack, spacing: 20) {
        ToggleGroup(
            demoToggles(pictureSources, selected: state.source),
            hazeState: hazeState,
            onClick: { toggle in update { $0.with { next in next.source = toggle.key } } },
        )
        ToggleGroup(
            demoToggles(backgroundModes, selected: state.mode),
            hazeState: hazeState,
            onClick: { toggle in update { $0.with { next in next.mode = toggle.key } } },
        )
        ToggleGroup(
            demoToggles(glassSizes, selected: state.fullScreen),
            hazeState: hazeState,
            onClick: { toggle in update { $0.with { next in next.fullScreen = toggle.key } } },
        )
        DemoRow(spacing: 20) {
            GlassSlider(
                value: state.blur,
                onValueChange: { blur in update { $0.with { next in next.blur = blur } } },
                hazeState: hazeState,
                modifier: Modifier.empty.width(220),
                range: 0...40,
                step: 1,
            )
            Readout("Glass blur \(Int(state.blur))dp")
        }
        // Glass card: a big card whose blurRadius is the slider (with full-screen glass, it's
        // plain).
        BackdropCard(settings: state, image: image, hazeState: hazeState)
    }
}

@Composable
private func BackdropCard(settings: BackdropDemoState, image: ImageBitmap, hazeState: HazeState) {
    if settings.fullScreen == 1 {
        Box(Modifier.empty.padding(28)) { ColorSwatches(image: image) }
    } else {
        HourGlassCard(
            hazeState: hazeState,
            contentPadding: 28,
            tintAlpha: 0.14,
            blurRadius: CGFloat(settings.blur),
            borderAlpha: 0.3,
            shape: cardShape,
        ) {
            ColorSwatches(image: image)
        }
    }
}

/// What sampleColors() found: the average colour, the 5x5 grid, and whether it counts as dark.
@Composable
private func ColorSwatches(image: ImageBitmap) {
    let colors = remember(ObjectIdentifier(image)) { image.sampleColors() }
    DemoRow(spacing: 24) {
        Box(Modifier.empty.size(72).clip(.rounded(12)).background(Color(colors.average))) {}
        Column(spacing: 2) {
            for row in 0..<PictureColors.gridSide {
                key(row) {
                    Row(spacing: 2) {
                        for column in 0..<PictureColors.gridSide {
                            key(column) {
                                Box(
                                    Modifier.empty.size(13)
                                        .background(
                                            Color(
                                                RGBColor(
                                                    argb: colors.grid[
                                                        row * PictureColors.gridSide + column
                                                    ]
                                                )
                                            )
                                        )
                                ) {}
                            }
                        }
                    }
                }
            }
        }
        Readout(
            """
            average  ·  5×5 grid  ·  \
            \(colors.isDark ? "dark → light glass" : "light → dark glass")
            """
        )
    }
}
