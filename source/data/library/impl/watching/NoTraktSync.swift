import CoreStorageApi
import DataLibraryApi
import SafeDI

/// Stands in for data/trakt until it is ported: no account is linked, so nothing is sent or read.
@Instantiable(fulfillingAdditionalTypes: [TraktSync.self])
public struct NoTraktSync: TraktSync, Instantiable {
    public init() {}

    public func isLinked(account: AccountKey) async -> Bool { false }
    public func scrobble(account: AccountKey, action: ScrobbleAction, media: TraktMedia, progressPercent: Double) async {}
    public func setWatched(account: AccountKey, media: TraktMedia, watched: Bool) async {}
    public func watched(account: AccountKey) async -> TraktWatched { .nothing }
}
