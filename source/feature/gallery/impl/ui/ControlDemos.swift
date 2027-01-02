import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let demoIcons: [(name: String, icon: CircleIcon)] = [
    ("Menu", .menu), ("Previous", .previous), ("PlayPause", .playPause), ("Next", .next),
    ("Search", .search), ("Mic", .mic),
    ("Settings", .settings), ("Home", .home), ("Movies", .movies), ("Shows", .shows),
    ("Person", .person),
]
private let iconTileShape = Shape.rounded(16)
private let threeLabels = ["Movies", "Shows", "Music"]
private let twoLabels = ["Grid", "List"]
private let panelSizes: [(name: String, size: PanelSize)] = [
    ("Small", .small), ("Medium", .medium), ("Large", .large),
    ("ExtraLarge", .extraLarge),
]

/// Where the step dots are.
private struct StepDemoState: Equatable {
    var step = 0
    var count = 3
}

@Composable
func StepDotsDemo(onBack: @escaping () -> Void) {
    let state = remember { mutableStateOf(StepDemoState()) }
    let steps = state.value
    DemoScreen(.stepDots, onBack: onBack, spacing: 32) { hazeState in
        StepDots(count: steps.count, current: steps.step)
        DemoRow {
            HourGlassButton(
                "Back",
                hazeState: hazeState,
                onClick: { state.value.step = max(state.value.step - 1, 0) },
            )
            HourGlassButton(
                "Next",
                hazeState: hazeState,
                onClick: { state.value.step = min(state.value.step + 1, state.value.count - 1) },
            )
            HourGlassButton(
                "Steps: \(steps.count)",
                hazeState: hazeState,
                onClick: {
                    let count = state.value.count >= 6 ? 2 : state.value.count + 1
                    state.value = StepDemoState(
                        step: min(state.value.step, count - 1),
                        count: count,
                    )
                },
            )
        }
        Readout("Step \(steps.step + 1) of \(steps.count)")
    }
}

@Composable
func ButtonsDemo(onBack: @escaping () -> Void) {
    let lastClicked = remember { mutableStateOf("nothing yet") }
    DemoScreen(.buttons, onBack: onBack, spacing: 32) { hazeState in
        GlassButtons(hazeState: hazeState, onClicked: { lastClicked.value = $0 })
        CircleButtons(hazeState: hazeState, onClicked: { lastClicked.value = $0 })
        LabelledButtons(hazeState: hazeState, onClicked: { lastClicked.value = $0 })
        Readout("Last clicked: \(lastClicked.value)")
    }
}

/// Buttons with words.
@Composable
private func GlassButtons(hazeState: HazeState, onClicked: @escaping (String) -> Void) {
    DemoRow(spacing: 24) {
        HourGlassButton(
            "Glass button",
            hazeState: hazeState,
            onClick: { onClicked("Glass button") },
        )
        HourGlassButton(
            "Another one",
            hazeState: hazeState,
            onClick: { onClicked("Another one") },
        )
        HourGlassButton("Disabled", hazeState: hazeState, onClick: {}, enabled: false)
    }
}

/// A round button for each icon.
@Composable
private func CircleButtons(hazeState: HazeState, onClicked: @escaping (String) -> Void) {
    DemoRow {
        for (name, icon) in demoIcons {
            key(name) {
                HourGlassCircleButton(
                    label: name,
                    hazeState: hazeState,
                    onClick: { onClicked("Circle \(name)") },
                ) {
                    Glyph(icon)
                }
            }
        }
    }
}

/// Labels before the icon, and none.
@Composable
private func LabelledButtons(hazeState: HazeState, onClicked: @escaping (String) -> Void) {
    DemoRow {
        HourGlassCircleButton(
            label: "Label before icon",
            hazeState: hazeState,
            onClick: { onClicked("Label before") },
            labelBeforeIcon: true,
        ) {
            GearIcon()
        }
        SettingsAction(hazeState: hazeState, onClick: { onClicked("Settings") })
        HourGlassCircleButton(
            label: "",
            hazeState: hazeState,
            onClick: { onClicked("No label") },
        ) {
            MenuIcon()
        }
    }
}

@Composable
func IconsDemo(onBack: @escaping () -> Void) {
    let playing = remember { mutableStateOf(false) }
    let morph = animateFloatState(
        playing.value ? 1 : 0,
        animationSpec: .tween(durationMillis: 300),
    )
    DemoScreen(.icons, onBack: onBack) { hazeState in
        DemoRow(spacing: 28) {
            for (name, icon) in demoIcons {
                key(name) {
                    IconTile(
                        name: name,
                        icon: icon,
                        hazeState: hazeState,
                        morph: { CGFloat(morph.value) },
                        onClick: { if icon == .playPause { playing.value.toggle() } },
                    )
                }
            }
        }
    }
}

@Composable
private func IconTile(
    name: String,
    icon: CircleIcon,
    hazeState: HazeState,
    morph: @escaping () -> CGFloat,
    onClick: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    Column(
        Modifier.empty
            .clip(iconTileShape)
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                role: .button,
                onClick: onClick,
            )
            .glassPill(hazeState, selected: false, focused: lit, shape: iconTileShape)
            .padding(16),
        spacing: 12,
        horizontalAlignment: .center,
    ) {
        Glyph(icon)
        if icon == .playPause {
            PlayPauseIcon(morph: morph, modifier: Modifier.empty.size(56))
        } else {
            Glyph(icon, size: 56)
        }
        BasicText(
            name,
            style: LocalAppTypography.current.labelSmall.copy(
                color: LocalGlassColors.current.onGlass
            ),
        )
    }
}

@Composable
func ToggleGroupDemo(onBack: @escaping () -> Void) {
    let three = remember { mutableStateOf(0) }
    let two = remember { mutableStateOf(0) }
    DemoScreen(.toggleGroup, onBack: onBack, spacing: 32) { hazeState in
        ToggleGroup(
            demoToggles(threeLabels, selected: three.value),
            hazeState: hazeState,
            onClick: { three.value = $0.key },
        )
        ToggleGroup(
            demoToggles(twoLabels, selected: two.value),
            hazeState: hazeState,
            onClick: { two.value = $0.key },
        )
        Readout("Selected: \(threeLabels[three.value]) / \(twoLabels[two.value])")
    }
}

/// `labels` as tabs, keyed by place.
func demoToggles(_ labels: [String], selected: Int) -> [Toggle] {
    labels.enumerated()
        .map { Toggle(label: $0.element, key: $0.offset, selected: $0.offset == selected) }
}

/// Which panels are open and how wide they are.
private struct PanelDemoState: Equatable {
    var leftOpen = false
    var rightOpen = false
    var size = 1
}

@Composable
func PanelsDemo(onBack: @escaping () -> Void) {
    let state = remember { mutableStateOf(PanelDemoState()) }
    let panels = state.value
    let size = panelSizes[panels.size]
    BackHandler(enabled: panels.leftOpen || panels.rightOpen) {
        state.value.leftOpen = false
        state.value.rightOpen = false
    }
    DemoScreen(
        .panels,
        onBack: onBack,
        overlay: { hazeState in
            SidePanels(panels, size: size.size, hazeState: hazeState)
        },
    ) { hazeState in
        DemoRow(spacing: 24) {
            HourGlassButton(
                "Left panel",
                hazeState: hazeState,
                onClick: { state.value.leftOpen.toggle() },
            )
            HourGlassButton(
                "Width: \(size.name)",
                hazeState: hazeState,
                onClick: { state.value.size = (state.value.size + 1) % panelSizes.count },
            )
            HourGlassButton(
                "Right panel",
                hazeState: hazeState,
                onClick: { state.value.rightOpen.toggle() },
            )
        }
    }
}

@Composable
private func SidePanels(_ panels: PanelDemoState, size: PanelSize, hazeState: HazeState) {
    Box(Modifier.empty.fillMaxSize()) {
        HourGlassSidePanel(
            visible: panels.leftOpen,
            side: .start,
            hazeState: hazeState,
            modifier: Modifier.empty.align(.centerStart),
            size: size,
        ) { PanelOptions() }
        HourGlassSidePanel(
            visible: panels.rightOpen,
            side: .end,
            hazeState: hazeState,
            modifier: Modifier.empty.align(.centerEnd),
            size: size,
        ) { PanelOptions() }
    }
}

@Composable
private func PanelOptions() {
    let style = LocalAppTypography.current.titleMedium.copy(color: LocalGlassColors.current.onGlass)
    for option in ["Option A", "Option B", "Option C"] {
        key(option) { BasicText(option, style: style) }
    }
}

/// What the playback bar last reported.
private struct PlaybackDemoState: Equatable {
    var playing = false
    var lastAction = "nothing yet"
}

@Composable
func PlaybackDemo(onBack: @escaping () -> Void) {
    let state = remember { mutableStateOf(PlaybackDemoState()) }
    let playback = state.value
    DemoScreen(.playback, onBack: onBack, spacing: 32) { hazeState in
        Readout("Last action: \(playback.lastAction)   playing: \(playback.playing)")
        DemoRow {
            PlaybackBar(
                hazeState: hazeState,
                onPrevious: { state.value.lastAction = "Previous" },
                onPlayPause: {
                    state.value = PlaybackDemoState(
                        playing: !state.value.playing,
                        lastAction: state.value.playing ? "Pause" : "Play",
                    )
                },
                onNext: { state.value.lastAction = "Next" },
                isPlaying: playback.playing,
                onPreviousChapter: { state.value.lastAction = "Previous chapter" },
                onNextChapter: { state.value.lastAction = "Next chapter" },
            )
        }
    }
}
