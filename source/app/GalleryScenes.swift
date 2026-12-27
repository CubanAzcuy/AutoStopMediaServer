import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The drawn parts outside cards and shelves, on one scrolling page: both servers' backgrounds, the departure board in both styles, the
/// step dots, the man on the sofa and the icons. The orchestrator links it into the gallery.
@Composable
func GalleryScenes() {
    let plex = remember { mutableStateOf(false) }
    let step = remember { mutableStateOf(0) }
    GeometricBackground(palette: plex.value ? .plex : .purple) { hazeState in
        Column(Modifier.empty.fillMaxSize().safeDrawingPadding().verticalScroll(rememberScrollState()).padding(24), spacing: 24,
               horizontalAlignment: .center) {
            HourGlassButton(plex.value ? "Jellyfin colours" : "Plex colours", hazeState: hazeState, onClick: { plex.value.toggle() })
            GalleryBoards(hazeState: hazeState)
            HourGlassButton("Next step", hazeState: hazeState, onClick: { step.value = (step.value + 1) % 3 })
            StepDots(count: 3, current: step.value)
            GalleryMarks()
            ManOnSofa(modifier: Modifier.empty.widthIn(max: 420).fillMaxWidth())
        }
    }
}

@Composable
private func GalleryBoards(hazeState: HazeState) {
    let lines = remember { DefaultLoadingPhrases().phrases(.japanese) }
    let english = remember { DefaultLoadingPhrases().phrases(.english) }
    LoadingBoard(destination: "映画", phrases: lines, accent: LoadingAccent.jellyfin.color, size: .medium, frame: .glass, hazeState: hazeState)
    LoadingBoard(destination: "Shows", phrases: english, accent: LoadingAccent.plex.color, size: .medium, style: .led, text: .english)
}

@Composable
private func GalleryMarks() {
    let ink = LocalGlassColors.current.onGlass
    Row(spacing: 16, verticalAlignment: .center) {
        JellyfinLogo(size: 48)
        PlexLogo(size: 48)
        LockIcon(size: 24, color: ink)
        PlusIcon(size: 24, color: ink)
    }
}
