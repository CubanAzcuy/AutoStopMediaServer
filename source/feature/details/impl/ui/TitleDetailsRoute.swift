import CoreNavigation
import CorePresenter
import CoreUI
import CoreUILogic
import FeatureDetailsApi
import FeatureMainApi
import SafeDI
import SdkSession
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Links out of the app, through the system's handler. It only knows web addresses: the system
/// doesn't say whether an app took one.
private struct UriHandlerLinks: ExternalLinks {
    let handler: any UriHandler

    func open(_ url: String) -> Bool {
        guard url.hasPrefix("https://") || url.hasPrefix("http://") else { return false }
        // A link nothing on the device can open is left alone, as before.
        try? handler.openUri(url)
        return true
    }
}

/// A title's page, over its own background in the server's colours. An account with a simpler app
/// (simple or grid look) gets the overview: only the top of the page, nothing to wander off into.
/// Everyone else gets the details page. (Kotlin's `MovieDetails` and `TitleOverview` routes: here
/// one key, `TitleDetails`, opens both.)
/// composelint:ignore ModifierMissing - a whole screen
@Composable
public func TitleDetailsRoute(
    _ details: Instantiator<MovieDetailsPresenter>,
    _ overview: Instantiator<TitleOverviewPresenter>,
    signInManager: any SignInManager,
    itemId: String,
    navigator: any Navigator,
) {
    let graph = rememberSignedIn(signInManager)
    let uriHandler = LocalUriHandler.current
    let arguments = DetailsArguments(itemId: itemId, links: UriHandlerLinks(handler: uriHandler))
    let palette: GeometricPalette = graph?.active.kind == .plex ? .plex : .purple
    // The background and the page both reach up under the platform's top bar: the background alone
    // would leave a plain band there.
    BackdropBackground(modifier: underPlatformTopBar(), palette: palette) { hazeState in
        CompositionLocalProvider(LocalHazeState.provides(hazeState)) {
            PlatformAccent(palette: palette) {
                if let graph {
                    if graph.active.isSimpleApp {
                        OverviewRoute(overview, arguments: arguments, navigator: navigator)
                    } else {
                        DetailsPageRoute(details, arguments: arguments, navigator: navigator)
                    }
                }
            }
        }
    }
}

@Composable
private func DetailsPageRoute(
    _ presenters: Instantiator<MovieDetailsPresenter>,
    arguments: DetailsArguments,
    navigator: any Navigator,
) {
    let screen = rememberPresenter { presenters.instantiate(arguments) }
        .present(navigator: navigator)
    MovieDetailsScreen(screen: screen)
}

@Composable
private func OverviewRoute(
    _ presenters: Instantiator<TitleOverviewPresenter>,
    arguments: DetailsArguments,
    navigator: any Navigator,
) {
    let screen = rememberPresenter { presenters.instantiate(arguments) }
        .present(navigator: navigator)
    TitleOverviewScreen(screen: screen)
}
