import CoreStorageApi
import IntegrationsTraktApi
import SwiftMultiplatformNavigation

/// Where an account's Trakt link stands, as Settings shows it.
public enum TraktLinkState: Equatable, Hashable, Sendable {
    /// This build has no Trakt client id.
    case unavailable
    case notLinked
    /// Asking Trakt for a code.
    case starting
    /// The code to enter at `url`.
    case waiting(userCode: String, url: String)
    case linked(username: String)
    case failed(message: String)
}

/// The shared words (`TraktText`) for the state as Settings has it.
extension TraktText {
    static func rowDetail(_ state: TraktLinkState) -> String { rowDetail(link(state)) }

    static func panel(_ state: TraktLinkState) -> Panel? { panel(link(state)) }

    private static func link(_ state: TraktLinkState) -> TraktLink {
        switch state {
            case .unavailable: .unavailable
            case .notLinked: .notLinked
            case .starting: .starting
            case .waiting(let userCode, let url): .waiting(userCode: userCode, url: url)
            case .linked(let username): .linked(username: username)
            case .failed(let message): .failed(message: message)
        }
    }
}

/// Trakt per account, as far as Settings needs it.
public protocol SettingsTrakt: Sendable {
    /// The current state, then each change.
    func observeLink(_ account: AccountKey) -> AsyncStream<TraktLinkState>
    func startLinking(_ account: AccountKey)
    func cancelLinking(_ account: AccountKey)
    func unlink(_ account: AccountKey) async
}

/// How far the Common Sense ratings sync has got.
public enum CommonSenseProgress: Equatable, Hashable, Sendable {
    case idle
    case running(rated: Int, total: Int)
    case done(rated: Int, total: Int)
    case failed(reason: String)
}

/// The Common Sense sync, which Settings only shows.
public protocol SettingsCommonSense: Sendable {
    /// The current progress, then each change.
    func observeProgress() -> AsyncStream<CommonSenseProgress>
}

/// What Settings reaches outside this feature. A row is shown only when what it needs is here, so
/// the app gives what it has.
public protocol SettingsConnections: Sendable {
    var trakt: (any SettingsTrakt)? { get }
    var commonSense: (any SettingsCommonSense)? { get }
    /// Parental controls.
    var parentalControls: (any NavKey)? { get }
    /// The Common Sense library screen.
    var commonSenseLibrary: (any NavKey)? { get }
    /// The component test screens.
    var componentGallery: (any NavKey)? { get }
}

extension SettingsConnections {
    public var trakt: (any SettingsTrakt)? { nil }
    public var commonSense: (any SettingsCommonSense)? { nil }
    public var parentalControls: (any NavKey)? { nil }
    public var commonSenseLibrary: (any NavKey)? { nil }
    public var componentGallery: (any NavKey)? { nil }
}
