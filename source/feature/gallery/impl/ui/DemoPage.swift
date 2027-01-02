import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// A demo's page over the drawn background.
@Composable
func DemoScreen(
    _ demo: Demo,
    onBack: @escaping () -> Void,
    spacing: CGFloat = 24,
    overlay: @escaping (HazeState) -> Void = { _ in },
    content: @escaping (HazeState) -> Void,
) {
    GeometricBackground(modifier: underPlatformTopBar()) { hazeState in
        DemoPage(
            demo,
            hazeState: hazeState,
            onBack: onBack,
            spacing: spacing,
            overlay: { overlay(hazeState) },
            content: { content(hazeState) },
        )
    }
}

/// A demo's title, hint and `content` in the middle, scrolling when it is taller than the screen;
/// `overlay` is drawn over the whole screen. In the TV style the first control takes the focus; in
/// the phone style the title is in a top bar with Back: `DemoPageBody` is the one for the form now
/// (the general one beside this file, the phone's in the folder `phone`; the build writes the
/// chooser).
@Composable
func DemoPage(
    _ demo: Demo,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
    spacing: CGFloat = 24,
    overlay: @escaping () -> Void = {},
    content: @escaping () -> Void,
) {
    // The sheets blur the page they open over.
    CompositionLocalProvider(LocalHazeState.provides(hazeState)) {
        DemoPageBody(
            demo,
            hazeState: hazeState,
            onBack: onBack,
            spacing: spacing,
            overlay: overlay,
            content: content,
        )
    }
}

/// A line of read-out text under a demo, showing what the component reported.
@Composable
func Readout(_ text: String) {
    BasicText(
        text,
        style: LocalAppTypography.current.bodyLarge.copy(color: LocalGlassColors.current.onGlass),
    )
}

/// A row of a demo's controls, which scrolls sideways where the screen is too narrow for it.
@Composable
func DemoRow(
    spacing: CGFloat = 16,
    verticalAlignment: VAlign = .center,
    content: @escaping () -> Void,
) {
    Row(
        Modifier.empty.horizontalScroll(rememberScrollState()).padding(8),
        spacing: spacing,
        verticalAlignment: verticalAlignment,
    ) {
        content()
    }
}
