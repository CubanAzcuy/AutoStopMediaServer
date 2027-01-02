import CoreStorageApi
import FeatureAccountsApi
import FeatureCommonSenseApi
import FeatureGalleryApi
import FeatureSettingsImpl
import IntegrationsCommonSenseApi
import IntegrationsTraktApi
import IntegrationsTraktImpl
import SafeDI
import SdkSession
import SwiftMultiplatformNavigation

/// What Settings reaches outside its own feature: Trakt, Common Sense, parental controls and the
/// component tests.
@Instantiable(fulfillingAdditionalTypes: [SettingsConnections.self])
public struct AppSettingsConnections: SettingsConnections, Instantiable {
    /// Says whether this build has a Trakt client id.
    @Received private let traktApi: any TraktApi
    @Received private let traktAccounts: any TraktAccounts
    @Received private let commonSenseProviders: any CommonSenseProviders
    @Received private let signInManager: any SignInManager

    public init(
        traktApi: any TraktApi,
        traktAccounts: any TraktAccounts,
        commonSenseProviders: any CommonSenseProviders,
        signInManager: any SignInManager,
    ) {
        self.traktApi = traktApi
        self.traktAccounts = traktAccounts
        self.commonSenseProviders = commonSenseProviders
        self.signInManager = signInManager
    }

    /// Without a client id there is no Trakt row.
    public var trakt: (any SettingsTrakt)? {
        traktApi.configured ? AccountsSettingsTrakt(traktAccounts: traktAccounts) : nil
    }

    public var commonSense: (any SettingsCommonSense)? {
        SignedInSettingsCommonSense(
            commonSenseProviders: commonSenseProviders,
            signInManager: signInManager,
        )
    }

    public var parentalControls: (any NavKey)? { ParentalControls() }

    public var commonSenseLibrary: (any NavKey)? { CommonSenseLibrary() }

    public var componentGallery: (any NavKey)? { ComponentGallery() }
}

/// `TraktAccounts` as Settings asks it.
private struct AccountsSettingsTrakt: SettingsTrakt {
    let traktAccounts: any TraktAccounts

    func observeLink(_ account: AccountKey) -> AsyncStream<TraktLinkState> {
        let links = traktAccounts.link(account: account)
        return AsyncStream { continuation in
            let following = Task {
                for await link in links { continuation.yield(linkState(link)) }
                continuation.finish()
            }
            continuation.onTermination = { _ in following.cancel() }
        }
    }

    func startLinking(_ account: AccountKey) { traktAccounts.startLinking(account: account) }

    func cancelLinking(_ account: AccountKey) { traktAccounts.cancelLinking(account: account) }

    /// One that can't be forgotten stays linked, and the row goes on saying so.
    func unlink(_ account: AccountKey) async { try? await traktAccounts.unlink(account: account) }
}

/// The signed-in user's sync, resolved when it is asked: another sign-in asks again.
private struct SignedInSettingsCommonSense: SettingsCommonSense {
    let commonSenseProviders: any CommonSenseProviders
    let signInManager: any SignInManager

    func observeProgress() -> AsyncStream<CommonSenseProgress> {
        guard let graph = signInManager.signedIn else { return AsyncStream { $0.finish() } }
        let progress = commonSenseProviders.commonSense(for: graph).sync.observeProgress()
        return AsyncStream { continuation in
            let following = Task {
                for await now in progress { continuation.yield(commonSenseProgress(now)) }
                continuation.finish()
            }
            continuation.onTermination = { _ in following.cancel() }
        }
    }
}

private func linkState(_ link: TraktLink) -> TraktLinkState {
    switch link {
        case .unavailable: .unavailable
        case .notLinked: .notLinked
        case .starting: .starting
        case .waiting(let userCode, let url): .waiting(userCode: userCode, url: url)
        case .linked(let username): .linked(username: username)
        case .failed(let message): .failed(message: message)
    }
}

private func commonSenseProgress(_ progress: SyncProgress) -> CommonSenseProgress {
    switch progress {
        case .idle: .idle
        case .running(let rated, let total): .running(rated: rated, total: total)
        case .done(let rated, let total): .done(rated: rated, total: total)
        case .failed(let reason): .failed(reason: reason)
    }
}
