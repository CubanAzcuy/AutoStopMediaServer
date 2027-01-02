import CoreNavigation
import CorePresenter
import CoreUI
import CoreUILogic
import FeatureAccountsApi
import FeatureAccountsImpl
import FeatureCommonSenseApi
import FeatureCommonSenseImpl
import FeatureDetailsImpl
import FeatureGalleryApi
import FeatureGalleryImpl
import FeatureHomeApi
import FeatureHomeImpl
import FeatureLibraryApi
import FeatureLibraryImpl
import FeatureMainApi
import FeatureMainImpl
import FeatureMusicApi
import FeatureMusicImpl
import FeaturePlayerImpl
import FeatureSearchApi
import FeatureSearchImpl
import FeatureServerAddApi
import FeatureServerAddImpl
import FeatureSettingsApi
import FeatureSettingsImpl
import FeatureStartApi
import FeatureStartImpl
import SdkApi
import SdkSession
import SwiftMultiplatform
import SwiftMultiplatformNavigation
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformRuntime

// Each navigation key's route.

/// The screens on the app's own back stack.
func appEntries(component: AppComponent, backStack: NavBackStack) -> (AnyNavKey) -> NavEntry {
    entryProvider {
        accountEntries($0, component: component, backStack: backStack)
        titleEntries($0, component: component, backStack: backStack)
        settingsEntries($0, component: component, backStack: backStack)
    }
}

/// Signing in, and the shell.
private func accountEntries(
    _ entries: EntryProviderBuilder,
    component: AppComponent,
    backStack: NavBackStack,
) {
    entries.entry(Start.self) {
        StartRoute(component.startPresenter, navigator: navigator(backStack, for: $0))
    }
    entries.entry(Accounts.self) {
        AccountsRoute(
            component.accountsPresenter,
            navigator: navigator(backStack, for: $0),
            canLeave: backStack.keys.first != AnyNavKey($0),
        )
    }
    entries.entry(ServerAdd.self) {
        ServerAddRoute(
            key: $0,
            navigator: navigator(backStack, for: $0),
            presenters: component.serverAddPresenter,
            canLeave: backStack.keys.first != AnyNavKey($0),
        )
    }
    entries.entry(Main.self) { mainKey in
        // A title that's opened goes over the shell, on the app's own stack.
        MainRoute(
            component.mainPresenter,
            key: mainKey,
            navigator: navigator(backStack, for: mainKey),
            onOpenTitle: { navigator(backStack, for: mainKey).push($0) },
        ) { shell in
            shellEntries(component: component, shell: shell)
        }
    }
}

/// A title, its player, and what is found or played from the shell.
private func titleEntries(
    _ entries: EntryProviderBuilder,
    component: AppComponent,
    backStack: NavBackStack,
) {
    entries.entry(TitleDetails.self) { key in
        RestoredScreen(component.signInManager, navigator: navigator(backStack, for: key)) {
            TitleDetailsRoute(
                component.detailsPresenter,
                component.overviewPresenter,
                signInManager: component.signInManager,
                itemId: key.itemId,
                navigator: navigator(backStack, for: key),
            )
        }
    }
    entries.entry(GridSearch.self) { key in
        RestoredScreen(component.signInManager, navigator: navigator(backStack, for: key)) {
            GridSearchRoute(
                component.gridSearchPresenter,
                navigator: navigator(backStack, for: key),
            )
        }
    }
    entries.entry(TitlePlayer.self) { key in
        RestoredScreen(component.signInManager, navigator: navigator(backStack, for: key)) {
            PlayerRoute(
                component.playerPresenter,
                key: key,
                navigator: navigator(backStack, for: key),
            )
        }
    }
    entries.entry(Music.self) { key in
        RestoredScreen(component.signInManager, navigator: navigator(backStack, for: key)) {
            MusicRoute(component.musicPresenter, navigator: navigator(backStack, for: key))
        }
    }
}

/// Settings, and what it opens.
private func settingsEntries(
    _ entries: EntryProviderBuilder,
    component: AppComponent,
    backStack: NavBackStack,
) {
    entries.entry(Settings.self) {
        ResumingSession(component.signInManager)
        SettingsRoute(component.settingsPresenter, navigator: navigator(backStack, for: $0))
    }
    entries.entry(Attributions.self) {
        AttributionsRoute(navigator: navigator(backStack, for: $0))
    }
    entries.entry(ComponentGallery.self) {
        ComponentGalleryRoute(navigator: navigator(backStack, for: $0))
    }
    entries.entry(ComponentDemo.self) {
        ComponentDemoRoute(key: $0, navigator: navigator(backStack, for: $0))
    }
    entries.entry(ParentalControls.self) { key in
        SignedInScreen(component.signInManager, navigator: navigator(backStack, for: key)) {
            ParentalRoute(
                component.parentalPresenter,
                navigator: navigator(backStack, for: key),
            )
        }
    }
    entries.entry(CommonSenseLibrary.self) { key in
        SignedInScreen(component.signInManager, navigator: navigator(backStack, for: key)) {
            CommonSenseRoute(
                component.commonSensePresenter,
                navigator: navigator(backStack, for: key),
            )
        }
    }
}

/// The screens under the shell's bar.
private func shellEntries(component: AppComponent, shell: any Navigator) -> (AnyNavKey) -> NavEntry
{
    entryProvider {
        $0.entry(Home.self) { _ in HomeRoute(component.homePresenter, navigator: shell) }
        $0.entry(Movies.self) { _ in
            LibraryRoute(component.libraryPresenter, type: .movies, navigator: shell)
        }
        $0.entry(Shows.self) { _ in
            LibraryRoute(component.libraryPresenter, type: .shows, navigator: shell)
        }
        $0.entry(Search.self) { _ in SearchRoute(component.searchPresenter, navigator: shell) }
    }
}
