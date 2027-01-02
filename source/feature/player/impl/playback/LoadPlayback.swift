import DataLibraryApi
import FeatureMainApi
import SdkApi

/// What the player opens with: the title, the `picks` it plays with, and the ways the server can
/// stream them (or why none).
struct Playback: Sendable {
    var item: MediaItem
    var picks: Picks
    var streams: ApiResult<[PlaybackStream]>
}

/// The episodes around the one playing; nil: there isn't one (or it's not an episode).
struct Neighbours: Sendable {
    var previous: MediaItem?
    var next: MediaItem?
}

/// Loads what the player plays.
struct LoadPlayback: Sendable {
    let library: any LibraryRepository

    /// The item (for its title and tracks) and where to stream it from, together. Opened without
    /// picks (from Home, the next episode…), the account's last ones for the title are used, once
    /// its tracks are known.
    func callAsFunction(_ key: TitlePlayer) async -> ApiResult<Playback> {
        let saved: ItemChoice? =
            key.versionId == nil ? (try? await library.choice(itemId: key.itemId)) ?? nil : nil
        let asked = Picks(
            versionId: key.versionId,
            audioId: key.audioId,
            subtitleId: key.subtitleId,
        )
        async let details = library.details(itemId: key.itemId)
        // Asked for beside the title: with what was picked last, as it was; asked again only if the
        // title's tracks say otherwise.
        let guess =
            saved.map {
                Picks(versionId: $0.versionId, audioId: $0.audioId, subtitleId: $0.subtitleId)
            } ?? asked
        let early = Task { await streams(key.itemId, guess) }
        switch await details {
            case .error(let error):
                early.cancel()
                return .error(error)
            case .content(let item):
                let picks = saved?.picksFor(item.versions) ?? asked
                let asGuessed = saved == nil || picks == guess
                if !asGuessed { early.cancel() }
                let answer: ApiResult<[PlaybackStream]> =
                    if asGuessed { await early.value } else { await streams(key.itemId, picks) }
                return .content(Playback(item: item, picks: picks, streams: answer))
        }
    }

    /// The ways to play `itemId` with `picks`, best first.
    func streams(_ itemId: String, _ picks: Picks) async -> ApiResult<[PlaybackStream]> {
        await library.possibleStreams(
            itemId: itemId,
            versionId: picks.versionId,
            audioId: picks.audioId,
            subtitleId: picks.subtitleId,
        )
    }

    /// The episodes before and after `item`, so previous / next chapter can go to them.
    func neighbours(_ item: MediaItem) async -> Neighbours {
        guard item.type == .episode else { return Neighbours() }
        async let next = library.nextEpisode(episodeId: item.id)
        let previous = await library.previousEpisode(episodeId: item.id)
        return Neighbours(previous: found(previous), next: found(await next))
    }

    private func found(_ answer: ApiResult<MediaItem?>) -> MediaItem? {
        if case .content(let item) = answer { item } else { nil }
    }
}
