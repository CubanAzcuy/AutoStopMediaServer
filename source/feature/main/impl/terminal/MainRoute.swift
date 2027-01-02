import CoreNavigation
import CorePresenter
import CoreTerminalUI
import FeatureMainApi
import SafeDI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// Signed in: the tabs, and under them the list that shows. `list`: draws one tab's list, which is
/// another feature's: it is given the tab, what a list is told by this screen, and the navigator
/// under this screen (a tab changes the list here, a title is selected in it, anything else goes to
/// `navigator`).
@Composable
public func MainRoute(
    _ presenters: Instantiator<MainPresenter>,
    key: Main,
    navigator: any Navigator,
    modifier: Modifier = .empty,
    list: @escaping (BrowseTab, TitleListPlace, any Navigator) -> Void,
) {
    // swiftlint:disable:next compose_view_model_injection - where the view model is got
    let kept = viewModel(MainKept.self) { MainKept(tab: BrowseTab(key.tab)) }
    let shell = remember { BrowseNavigator(kept: kept, outer: navigator) }
    let main = rememberPresenter { presenters.instantiate(Main(tab: BrowseTab(key.tab).mainTab)) }
        .present(navigator: shell)
    let tab = kept.tab.value
    // The shell hears which list shows, as from its own stack.
    LaunchedEffect(tab) { _ in main.eventSink(.tabShown(tab.mainTab)) }
    MainScreen(main.state, tab: tab, eventSink: main.eventSink, modifier: modifier) {
        CompositionLocalProvider(LocalViewModelStoreOwner.provides(kept.list(tab))) {
            list(
                tab,
                TitleListPlace(
                    keyLine: mainKeyLine(tab, hasTabs: !main.state.homeOnly),
                    wanted: kept.wanted,
                    toNextTab: { main.eventSink(.tabSelected(tab.next.mainTab)) },
                    toPreviousTab: { main.eventSink(.tabSelected(tab.previous.mainTab)) },
                ),
                shell,
            )
        }
    }
}
