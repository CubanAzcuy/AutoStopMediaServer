import CoreBasics
import CoreStorageApi
import DataLibraryApi
import SdkApi

/// What the viewer changes: watched, favorite, playback reports and choices.
extension DefaultLibraryRepository {
    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> {
        await saves.run { [watching, trakt] in
            let result = await watching.setPlayed(itemId: itemId, played: played)
            if case .content = result { await trakt.setPlayed(itemId: itemId, played: played) }
            return result
        }
        .value
    }

    func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> {
        await saves.run { [items, account] () -> ApiResult<Void> in
            do {
                try await items.setFavorite(account: account, itemId: itemId, favorite: favorite)
                return .content(())
            } catch {
                return .error(.unknown(cause: String(describing: error)))
            }
        }
        .value
    }

    func reportPlayback(report: PlaybackReport) {
        if report.event == .started { playedIds.withLock { _ = $0.insert(report.itemId) } }
        clock.played(report)
        reporting.run { [watching, trakt] in
            // A report that fails is left: the next one carries the newer position.
            _ = await watching.report(report)
            await trakt.report(report)
        }
    }

    func choice(itemId: String) async throws -> ItemChoice? {
        try await items.choice(account: account, itemId: itemId)
            .map { stored in
                ItemChoice(
                    versionId: stored.versionId,
                    audioId: stored.audioId,
                    audioLanguage: stored.audioLanguage,
                    subtitleId: stored.subtitleId,
                    subtitleLanguage: stored.subtitleLanguage,
                )
            }
    }

    func saveChoice(itemId: String, choice: ItemChoice) async throws {
        let stored = StoredChoice(
            versionId: choice.versionId,
            audioId: choice.audioId,
            audioLanguage: choice.audioLanguage,
            subtitleId: choice.subtitleId,
            subtitleLanguage: choice.subtitleLanguage,
        )
        try await saves.run { [items, account] () -> Result<Void, any Error> in
            do {
                try await items.saveChoice(account: account, itemId: itemId, choice: stored)
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        .value.get()
    }
}
