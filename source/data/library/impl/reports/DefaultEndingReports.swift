import CoreStorageApi
import DataLibraryApi
import SdkApi
import SdkSession

/// `EndingReports` for the signed-in account: saved in `store`; `onSaved` then has them emailed
/// (data/email).
struct DefaultEndingReports: EndingReports {
    let active: AccountSession
    let library: any LibraryRepository
    let store: any EndingReportStore
    let libraryClock: any LibraryClock

    func report(item: MediaItem, positionMs: Int64, onSaved: @escaping @Sendable () -> Void) {
        Task {
            do {
                try await save(item, positionMs: positionMs)
                onSaved()
            } catch {
                // Not saved: nothing is said to be.
            }
        }
    }

    private func save(_ item: MediaItem, positionMs: Int64) async throws {
        try await store.save(
            StoredEndingReport(
                baseUrl: active.baseUrl,
                accountId: active.accountId,
                accountName: active.displayName,
                itemId: item.id,
                title: await titleOf(item),
                filePath: nil,
                positionMs: positionMs,
                runtimeMs: item.runtime?.wholeMilliseconds,
                reportedAtMillis: libraryClock.nowMillis(),
            )
        )
    }

    /// A movie's name; an episode's "Show · S1 · E3 · Its name".
    private func titleOf(_ item: MediaItem) async -> String {
        if item.type != .episode { return item.name }
        var show: String?
        if let seriesId = item.seriesId {
            show = await library.details(itemId: seriesId).contentOrNil?.name
        }
        let number = [item.seasonNumber.map { "S\($0)" }, item.episodeNumber.map { "E\($0)" }]
        return ([show] + number + [item.name]).compactMap { $0 }.joined(separator: " · ")
    }
}
