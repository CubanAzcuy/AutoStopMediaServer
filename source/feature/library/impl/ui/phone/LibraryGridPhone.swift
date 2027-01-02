import CorePresenter
import CoreUI
import CoreUILogic
import FeatureMainApi
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The titles in the phone style: posters three across, the find field over them and the A–Z rail
/// at the right. `jump` is the TV style's.
@Composable
func LibraryGridPhone(
    cards: [ShelfCard],
    letters: LetterIndex,
    type: LibraryType,
    find: String,
    jump: LibraryJump?,
    onEvent: @escaping (LibraryEvent) -> Void,
) {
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
            LibraryNothingFound(find: find)
        } else {
            // Focus stays on the tray when the tab is picked there, so the grid doesn't take it.
            PosterGrid(
                cards,
                onClick: { onEvent(.itemClicked($0.id)) },
                contentPadding: EdgeInsets(
                    left: side,
                    top: top,
                    right: letters.isEmpty ? side : thumbRailWidth + 6,
                    bottom: bottom,
                ),
                focusFirst: false,
                state: gridState,
            )
        }
        if !letters.isEmpty {
            ThumbLetterRail(
                letters,
                onJump: { index in
                    gridState.scrollToItem(cards.prefix(index).map { $0 }.oncePerTitle().count)
                },
                modifier: Modifier.empty.align(.centerEnd).padding(top: top, bottom: bottom),
            )
        }
    }
}
