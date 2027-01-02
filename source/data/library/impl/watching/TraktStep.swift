import CoreStorageApi
import DataLibraryApi
import SdkApi

/// Trakt, for `account` (nothing happens unless it's linked):
/// - `adjust`: a title Trakt says was watched shows as watched (whatever the server says);
/// - `report`: playing scrobbles (start, pause, stop), only when that changes;
/// - `setPlayed`: marking watched or not goes to Trakt's history too.
/// Trakt knows titles by their TMDB / IMDb / TVDB ids; an episode by its show's and its numbers, so
/// a show's ids are looked up (`server`) and, once the server has answered, kept.
actor TraktStep {
    /// Show lookups running at once.
    private static let lookupsAtOnce = 4

    private let trakt: any TraktSync
    private let account: AccountKey
    private let server: any LibraryApi
    /// A show's ids by its id (empty: the server has no match). A failed lookup isn't kept.
    private var showIds: [String: TraktIds] = [:]
    /// What a played title is on Trakt, by its id (a report only says the id).
    private var playing: [String: TraktMedia] = [:]
    /// The last scrobble sent per title, so progress ticks don't repeat it.
    private var lastAction: [String: ScrobbleAction] = [:]

    init(trakt: any TraktSync, account: AccountKey, server: any LibraryApi) {
        self.trakt = trakt
        self.account = account
        self.server = server
    }

    func adjust(_ titles: [MediaItem]) async -> [MediaItem] {
        if !titles.contains(where: { $0.type == .movie || $0.type == .episode }) { return titles }
        let watched = await trakt.watched(account: account)
        if watched.isEmpty { return titles }
        let shows = await showsOf(titles.filter { !$0.userData.played })
        return titles.map { title in
            guard let media = mediaOf(title, shows: shows), !title.userData.played,
                watched.has(media)
            else { return title }
            var copy = title
            copy.userData.played = true
            return copy
        }
    }

    func report(_ report: PlaybackReport) async {
        guard await trakt.isLinked(account: account) else { return }
        let action: ScrobbleAction =
            if report.event == .stopped { .stop } else if report.paused { .pause } else { .start }
        if report.event == .progress && lastAction[report.itemId] == action { return }
        lastAction[report.itemId] = action
        if action == .stop { lastAction[report.itemId] = nil }
        var found = playing[report.itemId]
        if found == nil { found = await lookUp(report.itemId) }
        guard let media = found else { return }
        playing[report.itemId] = media
        guard let length = report.duration?.wholeMilliseconds, length > 0 else { return }
        let percent = min(
            max(Double(report.position.wholeMilliseconds) * 100 / Double(length), 0),
            100,
        )
        await trakt.scrobble(
            account: account,
            action: action,
            media: media,
            progressPercent: percent,
        )
    }

    func setPlayed(itemId: String, played: Bool) async {
        guard await trakt.isLinked(account: account), let media = await lookUp(itemId) else {
            return
        }
        await trakt.setWatched(account: account, media: media, watched: played)
    }

    /// `itemId` as Trakt knows it, asked of the server.
    private func lookUp(_ itemId: String) async -> TraktMedia? {
        guard let title = await server.details(itemId: itemId).contentOrNil else { return nil }
        return mediaOf(title, shows: await showsOf([title]))
    }

    /// `title` as Trakt knows it (an episode by its show's ids, in `shows`); nil when there are no
    /// ids.
    private func mediaOf(_ title: MediaItem, shows: [String: TraktIds]) -> TraktMedia? {
        switch title.type {
            case .movie:
                let ids = toTrakt(title.externalIds)
                return ids.isEmpty ? nil : .movie(ids)
            case .episode:
                guard let season = title.seasonNumber, let number = title.episodeNumber,
                    let show = title.seriesId.flatMap({ shows[$0] }),
                    !show.isEmpty
                else { return nil }
                return .episode(show: show, season: season, number: number)
            default:
                return nil
        }
    }

    /// The ids of the shows that the episodes in `titles` belong to, looked up together.
    private func showsOf(_ titles: [MediaItem]) async -> [String: TraktIds] {
        var asked: Set<String> = []
        let seriesIds = titles.filter { $0.type == .episode }.compactMap(\.seriesId)
            .filter { asked.insert($0).inserted }
        var shows: [String: TraktIds] = [:]
        for seriesId in seriesIds { shows[seriesId] = showIds[seriesId] }
        let unknown = seriesIds.filter { shows[$0] == nil }
        let found = await withTaskGroup(of: (String, ExternalIds?).self) { [server] group in
            var answers: [(String, ExternalIds?)] = []
            for (place, seriesId) in unknown.enumerated() {
                if place >= Self.lookupsAtOnce, let done = await group.next() {
                    answers.append(done)
                }
                group.addTask {
                    (seriesId, await server.details(itemId: seriesId).contentOrNil?.externalIds)
                }
            }
            for await done in group { answers.append(done) }
            return answers
        }
        // Nil when the lookup failed: it's tried again next time.
        for (seriesId, ids) in found {
            guard let ids else { continue }
            showIds[seriesId] = toTrakt(ids)
            shows[seriesId] = toTrakt(ids)
        }
        return shows
    }

    private func toTrakt(_ ids: ExternalIds) -> TraktIds {
        TraktIds(tmdb: ids.tmdb, imdb: ids.imdb, tvdb: ids.tvdb)
    }
}
