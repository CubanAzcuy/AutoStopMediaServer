import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The settings screen (`Settings`).
@Composable
public func SettingsRoute(
    _ presenters: Instantiator<SettingsPresenter>,
    navigator: any Navigator,
    modifier: Modifier = .empty,
) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    SettingsScreen(screen: screen, modifier: modifier)
}

/// The attributions (`Attributions`). No presenter: the lists are part of the build.
@Composable
public func AttributionsRoute(
    navigator: any Navigator,
    modifier: Modifier = .empty,
) {
    AttributionsScreen(
        art: artCredits,
        openSource: openSourceCredits,
        onBack: { navigator.back() },
        modifier: modifier,
    )
}
