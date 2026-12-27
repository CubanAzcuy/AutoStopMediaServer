import CorePresenter
import CoreUI
import CoreUILogic
import FeatureMainApi
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The find field with the room around it.
private let findRoom: CGFloat = 56
private let findWidth: CGFloat = 360

/// Presentational only: the Movies or the Shows tab's content, under the shell's bar. A VHS shelf wall in the TV style, posters in the phone style.
///
/// To jump quickly: in the phone style a find field under the bar and a thumb's A–Z rail; in the TV style type-ahead on a keyboard, and, where
/// there is no remote, a find field (Ctrl or Cmd with F, or "/", goes to it).
@Composable
public func LibraryScreen(screen: Screen<LibraryState, LibraryEvent>, type: LibraryType) {
    let hazeState = LocalHazeState.current
    let phone = LocalLayoutStyle.current == .phone
    Box(Modifier.empty.fillMaxSize()) {
        switch screen.state.stage {
        case .loading(let message):
            // Its own insets take care of the navigation bar; this clears the tab bar above that.
            ScreenLoading(message, hazeState: hazeState,
                          modifier: phone ? Modifier.empty.padding(bottom: glassTabBarHeight() - navigationBarHeight()) : .empty)
        case .failed(let reason):
            LibraryFailure(reason: "Couldn't load \(nameOf(type)): \(reason)", onRetry: { screen.eventSink(.retryClicked) })
        case .loaded(let cards, let letters):
            if cards.isEmpty && screen.state.find.isEmpty {
                ScreenError("No \(nameOf(type).lowercased()) here yet.")
            } else {
                LibraryGrid(cards: cards, letters: letters, type: type, find: screen.state.find, jump: screen.state.jump,
                            onEvent: { screen.eventSink($0) })
            }
        }
    }
}

private func nameOf(_ type: LibraryType) -> String {
    switch type {
    case .movies: "Movies"
    case .shows: "Shows"
    }
}

/// The titles, scrolling behind the shell's bars, and the ways to jump in them.
@Composable
private func LibraryGrid(cards: [ShelfCard], letters: LetterIndex, type: LibraryType, find: String, jump: LibraryJump?,
                         onEvent: @escaping (LibraryEvent) -> Void) {
    if LocalLayoutStyle.current == .phone {
        PhoneGrid(cards: cards, letters: letters, type: type, find: find, onEvent: onEvent)
    } else {
        WideWall(cards: cards, letters: letters, type: type, find: find, jump: jump, onEvent: onEvent)
    }
}

/// Posters three across, the find field over them and the A–Z rail at the right.
@Composable
private func PhoneGrid(cards: [ShelfCard], letters: LetterIndex, type: LibraryType, find: String,
                       onEvent: @escaping (LibraryEvent) -> Void) {
    let hazeState = LocalHazeState.current
    let side = screenSidePadding()
    let top = glassTopBarHeight()
    let bottom = glassTabBarHeight()
    let gridState = rememberLazyGridState()
    // Another search starts at its best match.
    let shownFor = remember { mutableStateOf(find) }
    LaunchedEffect(find) { _ in
        if shownFor.value == find { return }
        shownFor.value = find
        gridState.scrollToItem(0)
    }
    Box(Modifier.empty.fillMaxSize()) {
        if cards.isEmpty {
            NothingFound(find: find)
        } else {
            // Focus stays on the tray when the tab is picked there, so the grid doesn't take it.
            PosterGrid(cards, onClick: { onEvent(.itemClicked($0.id)) },
                       contentPadding: EdgeInsets(left: side, top: top + findRoom, right: letters.isEmpty ? side : thumbRailWidth + 6,
                                                  bottom: bottom),
                       focusFirst: false, state: gridState)
        }
        if !letters.isEmpty {
            ThumbLetterRail(letters, onJump: { index in gridState.scrollToItem(cards.prefix(index).map { $0 }.oncePerTitle().count) },
                            modifier: Modifier.empty.align(.centerEnd).padding(top: top + findRoom, bottom: bottom))
        }
        FindField(value: find, onValueChange: { onEvent(.findChanged($0)) }, placeholder: "Find in \(nameOf(type))", hazeState: hazeState,
                  modifier: Modifier.empty.align(.topCenter).padding(start: side, top: top, end: side))
    }
}

/// The VHS wall with its rail. A keyboard's letters jump to the first title that starts with them.
@Composable
private func WideWall(cards: [ShelfCard], letters: LetterIndex, type: LibraryType, find: String, jump: LibraryJump?,
                      onEvent: @escaping (LibraryEvent) -> Void) {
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
    owner.hasField = !remote
    owner.findRequester = findRequester
    owner.onEvent = onEvent
    DisposableEffect(ObjectIdentifier(listKeys)) {
        listKeys.listen(owner) { character, command, otherModifier in owner.pressed(character, command: command, otherModifier: otherModifier) }
        return { listKeys.stopListening(owner) }
    }
    LaunchedEffect(remote) { _ in
        if !remote { _ = await keyCatcher.requestWhenReady() }
    }
    Box(Modifier.empty.fillMaxSize()) {
        Box(Modifier.empty.size(1).focusRequester(keyCatcher).focusProperties { $0.canFocus = !remote }.focusTarget()) {}
        if cards.isEmpty {
            NothingFound(find: find)
        } else {
            VhsWall(cards, letters: letters, onClick: { onEvent(.itemClicked($0.id)) }, modifier: Modifier.empty.fillMaxSize(),
                    topInset: tabBarHeight() + (remote ? 0 : findRoom), bottomInset: navigationBarHeight(),
                    jumpIndex: jump?.index, jumpNumber: jump?.number ?? 0)
        }
        if !remote {
            FindField(value: find, onValueChange: { onEvent(.findChanged($0)) }, placeholder: "Find in \(nameOf(type))", hazeState: hazeState,
                      requester: findRequester,
                      modifier: Modifier.empty.align(.topCenter).padding(top: tabBarHeight()).width(findWidth)
                          .onFocusChanged { finding.value = $0.hasFocus })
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
        switch listKeyOf(character, command: command, otherModifier: otherModifier, typing: typing) {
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
private func NothingFound(find: String) {
    ScreenError("Nothing called “\(find)”", modifier: Modifier.empty.fillMaxSize())
}

/// Why the titles didn't load, and another try.
@Composable
private func LibraryFailure(reason: String, onRetry: @escaping () -> Void) {
    let hazeState = LocalHazeState.current
    let retry = remember { FocusRequester() }
    let remote = LocalInputStyle.current == .remote
    Column(Modifier.empty.fillMaxSize(), verticalArrangement: .spacedBy(16, alignment: VAlign.center), horizontalAlignment: .center) {
        ScreenError(reason, modifier: Modifier.empty.height(160))
        HourGlassButton("Retry", hazeState: hazeState, onClick: onRetry, modifier: Modifier.empty.focusRequester(retry))
    }
    LaunchedEffect(remote) { _ in
        if remote { _ = await retry.requestWhenReady() }
    }
}

@Composable
private func navigationBarHeight() -> CGFloat {
    WindowInsets.navigationBars.asPaddingValues().bottom
}
