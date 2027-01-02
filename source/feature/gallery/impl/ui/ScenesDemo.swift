import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The drawn parts: both servers' backgrounds, the departure board in both styles, the marks and
/// the man on the sofa.
@Composable
func ScenesDemo(onBack: @escaping () -> Void) {
    let plex = remember { mutableStateOf(false) }
    PrepareScene(.plex)
    GeometricBackground(modifier: underPlatformTopBar(), palette: plex.value ? .plex : .purple) {
        hazeState in
        DemoPage(.scenes, hazeState: hazeState, onBack: onBack) {
            HourGlassButton(
                plex.value ? "Jellyfin colours" : "Plex colours",
                hazeState: hazeState,
                onClick: { plex.value.toggle() },
            )
            SceneBoards(hazeState: hazeState)
            SceneMarks()
            ManOnSofa(modifier: Modifier.empty.widthIn(max: 420).fillMaxWidth())
        }
    }
}

@Composable
private func SceneBoards(hazeState: HazeState) {
    let lines = remember { DefaultLoadingPhrases().phrases(.japanese) }
    let english = remember { DefaultLoadingPhrases().phrases(.english) }
    Column(spacing: 24, horizontalAlignment: .center) {
        LoadingBoard(
            destination: "映画",
            phrases: lines,
            accent: LoadingAccent.jellyfin.color,
            size: .medium,
            frame: .glass,
            hazeState: hazeState,
        )
        LoadingBoard(
            destination: "Shows",
            phrases: english,
            accent: LoadingAccent.plex.color,
            size: .medium,
            style: .led,
            text: .english,
        )
    }
}

@Composable
private func SceneMarks() {
    let ink = LocalGlassColors.current.onGlass
    Row(spacing: 16, verticalAlignment: .center) {
        JellyfinLogo(size: 48)
        PlexLogo(size: 48)
        LockIcon(size: 24, color: ink)
        PlusIcon(size: 24, color: ink)
    }
}
