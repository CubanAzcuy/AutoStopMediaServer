import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The spotlight and the rows of cards.
@Composable
func ShelvesDemo(onBack: @escaping () -> Void) {
    CardsBackground { hazeState in
        DemoFullScreen(.shelves, hazeState: hazeState, onBack: onBack) { top in
            SampleShelves(top: top + 8, bottom: 16)
        }
    }
}

@Composable
func PosterGridDemo(onBack: @escaping () -> Void) {
    CardsBackground { hazeState in
        DemoFullScreen(.posterGrid, hazeState: hazeState, onBack: onBack) { top in
            SampleGrid(prefix: "grid", top: top, bottom: 16)
        }
    }
}

/// The background that follows the card in focus, as under the app's shelves.
@Composable
private func CardsBackground(content: @escaping (HazeState) -> Void) {
    BackdropBackground(modifier: underPlatformTopBar()) { hazeState in
        CompositionLocalProvider(LocalHazeState.provides(hazeState)) { content(hazeState) }
    }
}

/// A demo whose content fills the screen and scrolls itself; `content` gets the room to leave at its top.
@Composable
private func DemoFullScreen(_ demo: Demo, hazeState: HazeState, onBack: @escaping () -> Void, content: @escaping (CGFloat) -> Void) {
    if LocalLayoutStyle.current == .phone {
        Box(Modifier.empty.fillMaxSize()) {
            content(glassTopBarHeight())
            GlassTopBar(demo.title, hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
                HourGlassButton("Back", hazeState: hazeState, onClick: onBack)
            })
        }
    } else {
        Box(Modifier.empty.fillMaxSize()) {
            BackBar(hazeState: hazeState, onBack: onBack, modifier: Modifier.empty.zIndex(1))
            Column(Modifier.empty.fillMaxSize().windowInsetsPadding(.safeDrawing)) {
                ScreenHeader(demo.title, hint: demo.hint, top: 24, back: { BackButtonRoom() })
                Box(Modifier.empty.fillMaxWidth().weight(1)) { content(8) }
            }
        }
    }
}

@Composable
func SampleShelves(top: CGFloat, bottom: CGFloat) {
    let scroll = rememberScrollState()
    TopBarFollowsColumn(scroll)
    Column(Modifier.empty.fillMaxSize().verticalScroll(scroll).padding(top: top, bottom: bottom), spacing: 8) {
        SpotlightRow(gallerySampleCards("spot"), onClick: { _ in })
        WideShelf("Continue watching", gallerySampleCards("continue"), onClick: { _ in })
        PosterShelf("Recently added", gallerySampleCards("recent"), onClick: { _ in })
        PeopleRow("Cast", gallerySamplePeople, onClick: { _ in })
        StillRow("Chapters", gallerySampleChapters, onClick: { _ in })
    }
}

@Composable
func SampleGrid(prefix: String, top: CGFloat, bottom: CGFloat) {
    let side = screenSidePadding()
    PosterGrid(gallerySampleCards(prefix), onClick: { _ in },
               contentPadding: EdgeInsets(left: side, top: top + 16, right: side, bottom: bottom))
}
