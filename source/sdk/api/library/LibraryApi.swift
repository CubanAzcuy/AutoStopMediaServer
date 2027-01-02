/// Browsing what's on the server. Bound to a session (no Session parameters). Only movies, shows
/// and episodes come back: music, folders and collections are left out.
public protocol LibraryApi: Sendable {
    /// The movie and show libraries.
    func libraries() async -> ApiResult<[Library]>

    func items(library: Library, startIndex: Int, limit: Int) async -> ApiResult<[MediaItem]>

    func search(query: String) async -> ApiResult<[MediaItem]>

    /// One item with everything: its metadata plus `MediaItem.versions` (every file / edition, with
    /// its video, audio and subtitle tracks and their ids for playback). For the details screen.
    func details(itemId: String) async -> ApiResult<MediaItem>

    /// Items like this one ("More like this"), best match first.
    func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]>

    /// Its bonus videos on the server: trailers, featurettes, deleted scenes…
    func extras(itemId: String) async -> ApiResult<[Extra]>

    /// Every episode of the show `seriesId`, season by season (specials are season 0).
    func episodes(seriesId: String) async -> ApiResult<[MediaItem]>

    /// The episode after `episodeId` in its show (into the next season), or nil after the last.
    func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?>

    /// The episode before `episodeId` in its show (back into the season before), or nil before the
    /// first.
    func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?>

    /// Marks it watched (or not) for the signed-in user.
    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void>

    /// Adds it to (or removes it from) the signed-in user's favourites. Not every server has them.
    func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void>

    /// The ways `itemId` can be played on this box, best first: direct play if it can, then the
    /// server's repackaged or transcoded stream. `versionId` picks the file (a `MediaItem.versions`
    /// id; nil: the first); `audioId` / `subtitleId` the tracks a transcode should keep (track ids
    /// from that version; nil: the server's default audio, no subtitles). Empty: nothing works.
    func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?)
        async -> ApiResult<[PlaybackStream]>

    /// The home screen's shelves, fetched together (in parallel). All or nothing: if any shelf
    /// fails the whole call is an error (so a 401 is still seen). See `Shelves`.
    func fetchHome() async -> ApiResult<Shelves>

    /// Everything of one kind (all movies, or all shows) across the user's libraries of that kind,
    /// A–Z by sort title. For the Movies and Shows tabs.
    func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]>

    /// The user's favourite movies and shows. A server without favourites (Plex) says
    /// `notSupported`.
    func favorites() async -> ApiResult<[MediaItem]>

    /// Up to `count` items of `type` picked at random from the user's libraries (Home's spotlight).
    func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]>

    /// Up to `count` episodes picked at random from the user's shows (a sub account Home's TV row).
    func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]>

    /// Tells the server where playback is, so it keeps the resume point (see `PlaybackReport`).
    func reportPlayback(report: PlaybackReport) async -> ApiResult<Void>

    /// How fast the server sends to here, in bits a second; nil where it isn't measured. Takes two
    /// seconds at most, and the answer is kept for some minutes.
    func downloadSpeed() async -> Int?

    /// Ends the server's converting (or repackaging) for a play session whose stream is left, so
    /// that it doesn't go on beside the next one. Says nothing about where playback is. Waits about
    /// a second at most; a failure is left.
    func endConversion(playSessionId: String) async
}

extension LibraryApi {
    public func downloadSpeed() async -> Int? { nil }
    public func endConversion(playSessionId: String) async {}

    /// The twenty best matches.
    public func similar(itemId: String) async -> ApiResult<[MediaItem]> {
        await similar(itemId: itemId, limit: 20)
    }

    /// The server's default audio, no subtitles.
    public func possibleStreams(itemId: String, versionId: String?) async -> ApiResult<
        [PlaybackStream]
    > {
        await possibleStreams(itemId: itemId, versionId: versionId, audioId: nil, subtitleId: nil)
    }
}
