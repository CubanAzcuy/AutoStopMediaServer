import CoreStorageApi
import FeatureSettingsImpl
import Foundation
import SdkApi
import SwiftMultiplatformNavigation

struct ParentalKey: NavKey {}
struct CommonSenseKey: NavKey {}
struct GalleryKey: NavKey {}

final class FakeDisplaySettingsStore: DisplaySettingsStore, @unchecked Sendable {
    let code: StateHolder<String?>

    init(_ code: String? = nil) { self.code = StateHolder(code) }

    var loadingStyle: AsyncStream<String?> { code.values }
    func setLoadingStyle(_ code: String) async throws { self.code.value = code }
}

/// Writes down what it was asked; the test sets the link's state.
final class FakeTrakt: SettingsTrakt, @unchecked Sendable {
    let link = StateHolder(TraktLinkState.notLinked)
    private let lock = NSLock()
    private var made: [String] = []
    var calls: [String] { lock.withLock { made } }

    func observeLink(_ account: AccountKey) -> AsyncStream<TraktLinkState> { link.values }
    func startLinking(_ account: AccountKey) { note("start \(account.accountId)") }
    func cancelLinking(_ account: AccountKey) { note("cancel \(account.accountId)") }
    func unlink(_ account: AccountKey) async { note("unlink \(account.accountId)") }

    private func note(_ call: String) { lock.withLock { made.append(call) } }
}

final class FakeCommonSense: SettingsCommonSense, @unchecked Sendable {
    let progress = StateHolder(CommonSenseProgress.idle)

    func observeProgress() -> AsyncStream<CommonSenseProgress> { progress.values }
}

struct FakeConnections: SettingsConnections {
    var trakt: (any SettingsTrakt)? = nil
    var commonSense: (any SettingsCommonSense)? = nil
    var parentalControls: (any NavKey)? = nil
    var commonSenseLibrary: (any NavKey)? = nil
    var componentGallery: (any NavKey)? = nil
}

/// An app with nothing of its own to give.
struct NoConnections: SettingsConnections {}
