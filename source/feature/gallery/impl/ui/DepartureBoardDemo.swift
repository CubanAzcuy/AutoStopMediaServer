import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let sizeNames = ["Size 2×", "Size 2.25×", "Size 2.5×", "Size 2.75×"]
private let looks: [(name: String, style: BoardStyle)] = [("Flip", .flap), ("LED", .led)]
private let frames: [BoardFrame] = [.solid, .glass]
private let badgeStyles: [BadgeStyle] = [.filled, .outline, .plain]
private let destinations: [Destination] = [.loading, .addServer, .selectUser, .home, .settings]

/// What the board demo has been set to.
struct BoardDemoState: DemoState {
    var size = 2
    var look = 0
    var frame = 1
    var badge = 0
    var plex = false
    var english = false
    var destination = 0

    var language: Language { english ? .english : .japanese }
}

/// The loading departure board as it will sit in the app: in the bottom-right corner, 32dp from the
/// edges, half the screen wide by default (the size row tries 40%, 45%, 50% and 55%). The rows in
/// the middle switch its look, frame, platform badge, server colour and destination; the message
/// line loops on its own. In the phone style the board is under the rows, the screen wide:
/// `BoardDemoBody` is the one for the form now (the general one beside this file, the phone's in
/// the folder `phone`; the build writes the chooser).
@Composable
func DepartureBoardDemo(onBack: @escaping () -> Void) {
    let state = remember { mutableStateOf(BoardDemoState()) }
    PrepareScene(.plex)
    GeometricBackground(
        modifier: underPlatformTopBar(),
        palette: state.value.plex ? .plex : .purple,
    ) { hazeState in
        BoardDemoBody(
            state: state.value,
            update: { change in state.value = change(state.value) },
            hazeState: hazeState,
            onBack: onBack,
        )
    }
}

/// The rows of choices. `withSize`: the row that sets the board's width too.
@Composable
func BoardOptions(
    settings: BoardDemoState,
    update: @escaping Update<BoardDemoState>,
    hazeState: HazeState,
    withSize: Bool,
) {
    let phrases = DefaultLoadingPhrases()
    if withSize {
        BoardChoice(sizeNames, selected: settings.size, hazeState: hazeState) { pick in
            update { $0.with { next in next.size = pick } }
        }
    }
    BoardChoice(looks.map(\.name), selected: settings.look, hazeState: hazeState) { pick in
        update { $0.with { next in next.look = pick } }
    }
    BoardChoice(["Solid frame", "Glass frame"], selected: settings.frame, hazeState: hazeState) {
        pick in
        update { $0.with { next in next.frame = pick } }
    }
    BoardChoice(
        ["Filled 1", "Outline 1", "Plain 1"],
        selected: settings.badge,
        hazeState: hazeState,
    ) { pick in
        update { $0.with { next in next.badge = pick } }
    }
    BoardChoice(["Jellyfin", "Plex"], selected: settings.plex ? 1 : 0, hazeState: hazeState) {
        pick in
        update { $0.with { next in next.plex = pick == 1 } }
    }
    BoardChoice(["日本語", "English"], selected: settings.english ? 1 : 0, hazeState: hazeState) {
        pick in
        update { $0.with { next in next.english = pick == 1 } }
    }
    BoardChoice(
        destinations.map { phrases.destination($0, settings.language) },
        selected: settings.destination,
        hazeState: hazeState,
    ) { pick in
        update { $0.with { next in next.destination = pick } }
    }
}

@Composable
func BoardShown(settings: BoardDemoState, hazeState: HazeState, modifier: Modifier = .empty) {
    let phrases = DefaultLoadingPhrases()
    let lines = remember(settings.english) { phrases.phrases(settings.language).shuffled() }
    LoadingBoard(
        destination: phrases.destination(destinations[settings.destination], settings.language),
        phrases: lines,
        accent: (settings.plex ? LoadingAccent.plex : .jellyfin).color,
        modifier: modifier,
        style: looks[settings.look].style,
        frame: frames[settings.frame],
        badge: badgeStyles[settings.badge],
        text: settings.english ? .english : .japanese,
        hazeState: hazeState,
    )
}

/// A row of choices; `selected` is the index of the current one.
@Composable
private func BoardChoice(
    _ labels: [String],
    selected: Int,
    hazeState: HazeState,
    onSelect: @escaping (Int) -> Void,
) {
    ToggleGroup(
        demoToggles(labels, selected: selected),
        hazeState: hazeState,
        onClick: { onSelect($0.key) },
    )
}
