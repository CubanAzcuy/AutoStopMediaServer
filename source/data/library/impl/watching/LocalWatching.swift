import CoreStorageApi
import SdkApi

/// A sub account's watching, kept on this device only (`items`, as `account`): it signs in as its
/// parent, so the server's resume points and watched marks are the parent's. Playback isn't
/// reported to the server (the parent's progress stays theirs); every title's watched state and
/// resume point are this account's (none until it watches); Continue watching is its own.
///
/// Watches are counted (for "watched more than once"): reaching `finishedFraction` of a title is a
/// watch, at most once per title in a sign-in (this object lives as long as it), and not when it
/// was started already past that point.
actor LocalWatching: Watching {
    /// Watched this far through (of its length), it's watched, and counts as a watch (as Jellyfin
    /// does).
    private static let finishedFraction = 0.9

    /// Stopped before this, it doesn't count as started: nothing is saved, so an older resume point
    /// stays (a quick look, or "Start over" left at once, doesn't lose your place).
    private static let startedMs: Int64 = 30_000

    /// Titles in Continue watching.
    private static let continueWatchingSize = 20

    private let items: any AccountItemStore
    private let account: AccountKey
    /// Titles counted as a watch in this sign-in.
    private var counted: Set<String> = []
    /// Titles started already past `finishedFraction` in this sign-in: not counted.
    private var startedPastEnd: Set<String> = []

    init(items: any AccountItemStore, account: AccountKey) {
        self.items = items
        self.account = account
    }

    func adjust(_ titles: [MediaItem]) async throws -> [MediaItem] {
        let progress = try await items.progress(account: account)
        return titles.map { watched($0, progress: progress) }
    }

    func continueWatching() async throws -> [String]? {
        try await items.inProgress(account: account, limit: Self.continueWatchingSize).map(\.itemId)
    }

    func report(_ report: PlaybackReport) async -> ApiResult<Void> {
        let position = report.position.wholeMilliseconds
        let finished =
            report.duration.map {
                Double(position) >= Double($0.wholeMilliseconds) * Self.finishedFraction
            } ?? false
        if report.event == .started {
            if finished {
                startedPastEnd.insert(report.itemId)
            } else {
                startedPastEnd.remove(report.itemId)
            }
            return .content(())
        }
        do {
            if finished || position >= Self.startedMs {
                try await items.saveProgress(
                    account: account,
                    itemId: report.itemId,
                    positionMs: finished ? 0 : position,
                    played: finished,
                )
            }
            if finished, !startedPastEnd.contains(report.itemId),
                counted.insert(report.itemId).inserted
            {
                try await items.addWatch(account: account, itemId: report.itemId)
            }
            return .content(())
        } catch {
            return .error(.unknown(cause: String(describing: error)))
        }
    }

    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> {
        do {
            try await items.saveProgress(
                account: account,
                itemId: itemId,
                positionMs: 0,
                played: played,
            )
            return .content(())
        } catch {
            return .error(.unknown(cause: String(describing: error)))
        }
    }

    /// This account's watched state and resume point in place of the server's (the parent's).
    private func watched(_ title: MediaItem, progress: [String: StoredProgress]) -> MediaItem {
        let saved = progress[title.id]
        var copy = title
        copy.userData.played = saved?.played ?? false
        copy.userData.resumePosition = saved.flatMap {
            $0.positionMs > 0 && !$0.played ? .milliseconds($0.positionMs) : nil
        }
        return copy
    }
}
