import CorePresenter
import CoreUI
import CoreUILogic
import FeatureMainApi
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The titles, scrolling behind the shell's bars, and the ways to jump in them. The VHS wall with
/// its rail; a keyboard's letters jump to the first title that starts with them: the TV style, and
/// what every form without its own version draws.
@Composable
func LibraryGrid(
    cards: [ShelfCard],
    letters: LetterIndex,
    type: LibraryType,
    find: String,
    jump: LibraryJump?,
    onEvent: @escaping (LibraryEvent) -> Void,
) {
    let hazeState = LocalHazeState.current
    // With a remote the rail is the way; there is no field to get in the D-pad's way.
    let remote = LocalInputStyle.current == .remote
    let listKeys = LocalListKeys.current
    let findRequester = remember { FocusRequester() }
    // Holds the focus while nothing else has it, so a keyboard is heard at all.
    let keyCatcher = remember { FocusRequester() }
    let finding = remember { mutableStateOf(false) }
    let owner = remember { KeyOwner() }
    owner.finding = finding
    // The wide wall has no field of its own: the tray's Search is the search, and the rail and a
    // keyboard's letters jump.
    owner.hasField = false
    owner.findRequester = findRequester
    owner.onEvent = onEvent
    // Listens while this list is the one in front; again if the screen gets other list keys.
    DisposableEffect(listKeys) {
        listKeys.listen(owner) { character, command, otherModifier in
            owner.pressed(character, command: command, otherModifier: otherModifier)
        }
        return { listKeys.stopListening(owner) }
    }
    LaunchedEffect(remote) { _ in
        if !remote { _ = await keyCatcher.requestWhenReady() }
    }
    Box(Modifier.empty.fillMaxSize()) {
        Box(
            Modifier.empty.size(1).focusRequester(keyCatcher)
                .focusProperties { $0.canFocus = !remote }.focusTarget()
        ) {}
        if cards.isEmpty {
            LibraryNothingFound(find: find)
        } else {
            VhsWall(
                cards,
                letters: letters,
                onClick: { onEvent(.itemClicked($0.id)) },
                modifier: Modifier.empty.fillMaxSize(),
                topInset: tabBarHeight(),
                bottomInset: navigationBarHeight(),
                jumpIndex: jump?.index,
                jumpNumber: jump?.number ?? 0,
            )
        }
    }
}

/// What the shell's keys do to the wall, as the screen last had it.
private final class KeyOwner {
    var finding: MutableState<Bool>?
    var hasField = false
    var findRequester: FocusRequester?
    var onEvent: (LibraryEvent) -> Void = { _ in }
    /// When the last letter of a word came, so a space can go on with it.
    var typedAt: ContinuousClock.Instant?

    func pressed(_ character: Character, command: Bool, otherModifier: Bool) -> Bool {
        // The field has its own letters.
        if finding?.value == true { return false }
        let typing = typedAt.map { ContinuousClock.now - $0 < typeAheadPause } ?? false
        switch listKeyOf(character, command: command, otherModifier: otherModifier, typing: typing)
        {
            case .find:
                guard hasField, let findRequester else { return false }
                return findRequester.requestFocus()
            case .typed(let typed):
                typedAt = ContinuousClock.now
                onEvent(.typed(typed))
                return true
            case nil:
                return false
        }
    }
}

@Composable
private func navigationBarHeight() -> CGFloat {
    WindowInsets.navigationBars.asPaddingValues().bottom
}
