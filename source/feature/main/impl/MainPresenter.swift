import CoreNavigation
import CorePresenter
import DataLibraryApi
import FeatureAccountsApi
import FeatureMainApi
import FeatureSettingsApi
import SafeDI
import SdkSession
import SwiftMultiplatformRuntime

/// The shell: the tabs and the account. Its navigator is the `ShellNavigator`: picking a tab
/// replaces the shell's own stack with that tab (no tab history). It also sees to it that there is
/// a session: one that ends (signed out, rejected, time up) goes to Accounts.
@Instantiable
public struct MainPresenter: Presenter, Instantiable {
    @Forwarded private let key: Main
    @Received private let signInManager: any SignInManager
    @Received private let libraryProviders: any LibraryProviders

    public init(
        key: Main,
        signInManager: any SignInManager,
        libraryProviders: any LibraryProviders,
    ) {
        self.key = key
        self.signInManager = signInManager
        self.libraryProviders = libraryProviders
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<MainState, MainEvent> {
        let graph = remember { mutableStateOf(signInManager.signedIn) }
        let model = rememberRetained { mutableStateOf(MainModel(startingOn: key.tab)) }
        // The sign-in the bar was last shown for: another one starts again on Home.
        let shownSession = rememberRetained { mutableStateOf(ObjectIdentifier?.none) }

        StartedEffect(0) {
            // A screen restored after the app was stopped comes back without a session.
            if signInManager.signedIn == nil { _ = await signInManager.resumeLastSession() }
            for await now in signInManager.observeSignedIn() {
                guard !Task.isCancelled else { return }
                graph.value = now
                signedIn(now, model: model, shownSession: shownSession, navigator: navigator)
            }
        }

        // Ends the session; the effect above then goes to Accounts.
        if model.value.signingOut {
            StartedEffect(1) { await signInManager.signOut() }
        }

        let active = graph.value?.active
        let account = MainAccountFacts(
            signedIn: active != nil,
            homeOnly: active?.isSimpleApp ?? false,
            timed: active?.timeAllowance != nil,
        )
        let eventSink = rememberEventSink { (event: MainEvent) in
            let (next, step) = model.value.after(event, account: account)
            model.value = next
            if let step { carryOut(step, for: graph.value, navigator: navigator) }
        }
        return Screen(
            state(model.value, graph: graph.value, homeOnly: account.homeOnly),
            eventSink,
        )
    }

    /// The sign-in changed. None: to Accounts. Another one starts on Home, and an account with only
    /// Home can't be anywhere else.
    private func signedIn(
        _ now: SessionGraph?,
        model: MutableState<MainModel>,
        shownSession: MutableState<ObjectIdentifier?>,
        navigator: any Navigator,
    ) {
        guard let now else {
            model.value.signingOut = false
            navigator.goTo(Accounts())
            return
        }
        let session = ObjectIdentifier(now)
        let another = shownSession.value != nil && shownSession.value != session
        shownSession.value = session
        var next = model.value
        if another {
            next.menuOpen = false
            next.confirming = nil
            next.signingOut = false
        }
        let toHome = another || (now.active.isSimpleApp && next.selected != .home)
        if toHome {
            next.selected = .home
            next.lastTab = .home
        }
        model.value = next
        if toHome { navigator.goTo(MainTab.home.key) }
    }

    private func carryOut(_ step: MainStep, for graph: SessionGraph?, navigator: any Navigator) {
        switch step {
            case .show(let tab): navigator.goTo(tab.key)
            case .leaveToAccounts: navigator.goTo(Accounts())
            case .openAccounts: navigator.push(Accounts())
            case .openSettings: navigator.push(Settings())
            case .search(let text, let submitted):
                graph?.searchQuery.update(text, submitted: submitted)
            case .endTime(let thenToAccounts):
                guard let graph else { return }
                // Ends the session, saying why.
                let who = graph.active.displayName
                libraryProviders.library(for: graph).watchClock
                    .end(why: "\(who) left. Their time ended: pick a time again to come back.")
                if thenToAccounts { navigator.goTo(Accounts()) }
        }
    }

    private func state(_ model: MainModel, graph: SessionGraph?, homeOnly: Bool) -> MainState {
        let active = graph?.active
        let account = active.map { active in
            MainAccount(
                id: active.accountId,
                name: active.displayName,
                serverName: active.serverName,
                kind: active.kind,
                pictureUrl: pictureOf(active),
            )
        }
        let confirm = model.confirming.flatMap { _ in
            active.map {
                LeaveConfirm(
                    title: "Leave \($0.displayName)?",
                    message:
                        """
                        The time picked for this sign-in ends. Coming back means picking a time \
                        again.
                        """,
                )
            }
        }
        return MainState(
            session: graph.map { ObjectIdentifier($0) },
            serverKind: active?.kind,
            selected: homeOnly ? .home : model.selected,
            tabs: homeOnly ? [] : MainTab.allCases,
            homeOnly: homeOnly,
            account: account,
            accountMenu: model.menuOpen ? menuRows(homeOnly: homeOnly) : nil,
            leaveConfirm: confirm,
            signingOut: model.signingOut,
        )
    }

    private func menuRows(homeOnly: Bool) -> [AccountMenuRow] {
        homeOnly ? [.switchAccount] : [.settings, .switchAccount, .signOut]
    }

    /// A sub account has no picture of its own.
    private func pictureOf(_ active: AccountSession) -> String? {
        if case .owner = active { active.user?.imageUrl } else { nil }
    }
}
