import CoreNavigation
import CorePresenter
import DataLibraryApi
import FeatureAccountsApi
import FeatureMainApi
import FeatureSettingsApi
import SafeDI
import SdkSession
import SwiftMultiplatformRuntime

/// What a timed account was about to do when it was asked whether it is sure.
private enum Leaving: Equatable {
    case toAccounts, signOut
}

/// The shell: the tabs and the account. Its navigator is the `ShellNavigator`: picking a tab replaces the shell's own stack with that tab (no
/// tab history). It also sees to it that there is a session: one that ends (signed out, rejected, time up) goes to Accounts.
@Instantiable
public struct MainPresenter: Presenter, Instantiable {
    @Forwarded private let key: Main
    @Received private let signInManager: any SignInManager
    @Received private let libraryProviders: any LibraryProviders

    public init(key: Main, signInManager: any SignInManager, libraryProviders: any LibraryProviders) {
        self.key = key
        self.signInManager = signInManager
        self.libraryProviders = libraryProviders
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<MainState, MainEvent> {
        let graph = remember { mutableStateOf(signInManager.signedIn) }
        // The tab showing mirrors the shell's stack (via tabShown), so it's right however it changed. It starts on the key's.
        let selected = rememberRetained { mutableStateOf(key.tab) }
        // The last tab that isn't Search: where closing the search field goes back to.
        let lastTab = rememberRetained { mutableStateOf(key.tab == .search ? MainTab.home : key.tab) }
        // The sign-in the bar was last shown for: another one starts again on Home.
        let shownSession = rememberRetained { mutableStateOf(ObjectIdentifier?.none) }
        let menuOpen = rememberRetained { mutableStateOf(false) }
        // A timed account asked to leave, and is being asked if it's sure.
        let confirming = rememberRetained { mutableStateOf(Leaving?.none) }
        let signingOut = rememberRetained { mutableStateOf(false) }

        StartedEffect(0) {
            // A screen restored after the app was stopped comes back without a session.
            if signInManager.signedIn == nil { _ = await signInManager.resumeLastSession() }
            for await now in signInManager.observeSignedIn() {
                guard !Task.isCancelled else { return }
                graph.value = now
                guard let now else {
                    signingOut.value = false
                    navigator.goTo(Accounts())
                    continue
                }
                let session = ObjectIdentifier(now)
                let another = shownSession.value != nil && shownSession.value != session
                if another {
                    menuOpen.value = false
                    confirming.value = nil
                    signingOut.value = false
                }
                shownSession.value = session
                // Another sign-in starts on Home, and an account with only Home can't be anywhere else.
                if another || (now.active.isSimpleApp && selected.value != .home) {
                    selected.value = .home
                    lastTab.value = .home
                    navigator.goTo(MainTab.home.key)
                }
            }
        }

        // Ends the session; the effect above then goes to Accounts.
        if signingOut.value {
            StartedEffect(1) { await signInManager.signOut() }
        }

        let active = graph.value?.active
        let homeOnly = active?.isSimpleApp ?? false
        let timed = active?.timeAllowance != nil

        let eventSink = rememberEventSink { (event: MainEvent) in
            switch event {
            case .tabShown(let tab):
                selected.value = tab
                if tab != .search { lastTab.value = tab }
            // Opening search shows the Search screen; closing it goes back to the tab before.
            case .searchActiveChanged(let active):
                if homeOnly { return }
                if active {
                    if selected.value != .search { navigator.goTo(MainTab.search.key) }
                } else if selected.value == .search {
                    navigator.goTo(lastTab.value.key)
                }
            case .searchChanged(let text, let submitted): graph.value?.searchQuery.update(text, submitted: submitted)
            case .tabSelected(let tab):
                menuOpen.value = false
                // Only navigates, and not to the tab showing already; the stack changing comes back as tabShown.
                if !homeOnly && tab != selected.value { navigator.goTo(tab.key) }
            case .accountClicked: menuOpen.value = graph.value != nil
            case .menuDismissed: menuOpen.value = false
            case .settingsClicked:
                menuOpen.value = false
                if !homeOnly { navigator.push(Settings()) }
            case .switchAccountClicked:
                menuOpen.value = false
                // With only Home, switching is leaving. Otherwise Back returns from the accounts.
                if !homeOnly { navigator.push(Accounts()) } else if timed { confirming.value = .toAccounts } else { navigator.goTo(Accounts()) }
            case .signOutClicked:
                menuOpen.value = false
                if timed { confirming.value = .signOut } else { signingOut.value = true }
            // A timed account's time is only for this sign-in: leaving ends it, so ask first.
            case .left:
                if timed { confirming.value = .toAccounts } else { navigator.goTo(Accounts()) }
            case .leaveAnswered(let leave):
                let leaving = confirming.value
                confirming.value = nil
                guard leave, let leaving, let now = graph.value else { return }
                // Ends the session, saying why.
                libraryProviders.library(for: now).watchClock.end(why: "\(now.active.displayName) left. Their time ended: pick a time again to come back.")
                if leaving == .toAccounts { navigator.goTo(Accounts()) }
            }
        }

        let account = active.map { active in
            MainAccount(id: active.accountId, name: active.displayName, serverName: active.serverName, kind: active.kind,
                        pictureUrl: pictureOf(active))
        }
        let confirm = confirming.value.flatMap { _ in
            active.map { LeaveConfirm(title: "Leave \($0.displayName)?",
                                      message: "The time picked for this sign-in ends. Coming back means picking a time again.") }
        }
        return Screen(MainState(session: graph.value.map { ObjectIdentifier($0) }, serverKind: active?.kind,
                                selected: homeOnly ? .home : selected.value,
                                tabs: homeOnly ? [] : MainTab.allCases, homeOnly: homeOnly, account: account,
                                accountMenu: menuOpen.value ? menuRows(homeOnly: homeOnly) : nil, leaveConfirm: confirm,
                                signingOut: signingOut.value),
                      eventSink)
    }

    private func menuRows(homeOnly: Bool) -> [AccountMenuRow] {
        homeOnly ? [.switchAccount] : [.settings, .switchAccount, .signOut]
    }

    /// A sub account has no picture of its own.
    private func pictureOf(_ active: AccountSession) -> String? {
        if case .owner = active { active.user?.imageUrl } else { nil }
    }
}
