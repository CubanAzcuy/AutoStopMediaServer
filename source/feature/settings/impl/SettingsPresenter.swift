import CoreNavigation
import CorePresenter
import CoreStorageApi
import CoreUILogic
import FeatureAccountsApi
import FeatureMainApi
import FeatureSettingsApi
import IntegrationsTraktApi
import SafeDI
import SdkSession
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime

/// What the presenter keeps between compositions.
private struct SettingsStates {
    let loadingCode: MutableState<String?>
    let progress: MutableState<CommonSenseProgress>
    let traktLink: MutableState<TraktLinkState>
    /// OK on a linked Trakt, and being asked if it's sure.
    let confirmingUnlink: MutableState<Bool>
}

/// The settings screen: the signed-in account's settings (the Kotlin shell's settings panel), or,
/// signed out, only what needs no account.
@Instantiable
public struct SettingsPresenter: Presenter, Instantiable {
    @Received private let signInManager: any SignInManager
    /// The loading board's look (Settings → Loading board).
    @Received private let displaySettings: any DisplaySettingsStore
    @Received private let settingsConnections: any SettingsConnections

    public init(
        signInManager: any SignInManager,
        displaySettings: any DisplaySettingsStore,
        settingsConnections: any SettingsConnections,
    ) {
        self.signInManager = signInManager
        self.displaySettings = displaySettings
        self.settingsConnections = settingsConnections
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<SettingsState, SettingsEvent> {
        let graph = rememberSignedIn(signInManager)
        let active = graph?.active
        let session = graph.map { ObjectIdentifier($0) }
        // This account, for its Trakt link; only the owner's own is managed here (a sub account's
        // is in Parental controls).
        let account = active.flatMap {
            isOwner($0) ? AccountKey(baseUrl: $0.baseUrl, accountId: $0.accountId) : nil
        }
        let states = self.rememberStates(session: session)

        self.FollowsSettings(session: session, account: account, states: states)

        let loadingStyle = BoardStyle.from(code: states.loadingCode.value)

        let eventSink = rememberEventSink { (event: SettingsEvent) in
            self.handle(
                event,
                navigator: navigator,
                account: account,
                loadingStyle: loadingStyle,
                states: states,
            )
        }

        let traktLink = states.traktLink.value
        let rows = settingsRows(
            active: active,
            connections: settingsConnections,
            progress: states.progress.value,
            loadingStyle: loadingStyle,
            traktLink: traktLink,
        )
        return Screen(
            SettingsState(
                rows: rows,
                traktPanel: account == nil ? nil : TraktText.panel(traktLink),
                unlinkConfirm: states.confirmingUnlink.value ? unlinkConfirmOf(traktLink) : nil,
            ),
            eventSink,
        )
    }

    @Composable
    private func rememberStates(session: ObjectIdentifier?) -> SettingsStates {
        let loadingCode = remember { mutableStateOf(String?.none) }
        let progress = remember(session) { mutableStateOf(CommonSenseProgress.idle) }
        let traktLink = remember(session) { mutableStateOf(TraktLinkState.notLinked) }
        let confirmingUnlink = rememberRetained(key: session) { mutableStateOf(false) }
        return SettingsStates(
            loadingCode: loadingCode,
            progress: progress,
            traktLink: traktLink,
            confirmingUnlink: confirmingUnlink,
        )
    }

    /// The loading board's look, the Common Sense sync and the Trakt link, as they change.
    @Composable
    private func FollowsSettings(
        session: ObjectIdentifier?,
        account: AccountKey?,
        states: SettingsStates,
    ) {
        StartedEffect(0) {
            for await code in displaySettings.loadingStyle {
                guard !Task.isCancelled else { return }
                states.loadingCode.value = code
            }
        }
        // The sync runs in the background; this only shows it. Each sign-in has its own.
        StartedEffect(session) {
            guard session != nil, let commonSense = settingsConnections.commonSense else { return }
            for await now in commonSense.observeProgress() {
                guard !Task.isCancelled else { return }
                states.progress.value = now
            }
        }
        StartedEffect(account) {
            guard let account, let trakt = settingsConnections.trakt else { return }
            for await link in trakt.observeLink(account) {
                guard !Task.isCancelled else { return }
                states.traktLink.value = link
            }
        }
    }

    private func handle(
        _ event: SettingsEvent,
        navigator: any Navigator,
        account: AccountKey?,
        loadingStyle: BoardStyle,
        states: SettingsStates,
    ) {
        switch event {
            case .settingPicked(.loadingBoard):
                let next: BoardStyle = loadingStyle == .flap ? .led : .flap
                Task { try? await displaySettings.setLoadingStyle(next.code) }
            case .settingPicked(.trakt): pickTrakt(account, states: states)
            case .settingPicked(let action): open(action, navigator: navigator)
            case .traktPanelAnswered(let retry):
                guard let account, let trakt = settingsConnections.trakt else { return }
                if retry { trakt.startLinking(account) } else { trakt.cancelLinking(account) }
            case .unlinkAnswered(let unlink):
                states.confirmingUnlink.value = false
                guard unlink, let account, let trakt = settingsConnections.trakt else { return }
                Task { await trakt.unlink(account) }
            case .backPressed: navigator.back()
        }
    }

    private func pickTrakt(_ account: AccountKey?, states: SettingsStates) {
        guard let account, let trakt = settingsConnections.trakt else { return }
        switch states.traktLink.value {
            case .notLinked, .failed: trakt.startLinking(account)
            case .linked: states.confirmingUnlink.value = true
            case .unavailable, .starting, .waiting: break
        }
    }

    /// The settings that open a screen of their own.
    private func open(_ action: SettingsAction, navigator: any Navigator) {
        switch action {
            case .accounts: navigator.push(Accounts())
            case .parental:
                if let key = settingsConnections.parentalControls { navigator.push(key) }
            case .commonSense:
                if let key = settingsConnections.commonSenseLibrary { navigator.push(key) }
            case .components:
                if let key = settingsConnections.componentGallery { navigator.push(key) }
            case .attributions: navigator.push(Attributions())
            case .loadingBoard, .trakt: break  // not screens
        }
    }

    /// What unlinking asks; nil once it isn't linked any more.
    private func unlinkConfirmOf(_ link: TraktLinkState) -> UnlinkConfirm? {
        guard case .linked(let username) = link else { return nil }
        return UnlinkConfirm(
            title: "Unlink Trakt?",
            message:
                """
                What's watched on this device stops being tracked for \(username). Linking again \
                needs a new code.
                """,
        )
    }
}
