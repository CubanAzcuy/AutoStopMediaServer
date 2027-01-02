import SdkApi

/// What the account last picked for a title: the version (`versionId`: the file, its quality), the
/// audio (`audioId`, and `audioLanguage` to find it in another version) and subtitles
/// (`subtitleId`; nil: off; `subtitleLanguage` likewise).
public struct ItemChoice: Equatable, Sendable {
    public var versionId: String?
    public var audioId: String?
    public var audioLanguage: String?
    public var subtitleId: String?
    public var subtitleLanguage: String?

    public init(
        versionId: String?,
        audioId: String?,
        audioLanguage: String?,
        subtitleId: String?,
        subtitleLanguage: String?,
    ) {
        self.versionId = versionId
        self.audioId = audioId
        self.audioLanguage = audioLanguage
        self.subtitleId = subtitleId
        self.subtitleLanguage = subtitleLanguage
    }
}

/// The signed-in account's library: what the server has, as this account may see it. Presenters
/// call this and nothing else for titles (the session's `LibraryApi` is the repository's own).
/// Every list goes through the same rules, for every account:
/// - the age limit (none: everything is kept);
/// - this account's own watching (a sub account's resume points are kept on this device);
/// - the time left (an untimed account: everything fits);
/// - favourites and picks, kept per account on this device.
/// A sub account's titles also come without links out of the app (remote trailers).
///
/// When a rule can't be checked (the saved library or the account's rows can't be read) the answer
/// is an error, never an unfiltered list.
public protocol LibraryRepository: Sendable {
    /// Home's shelves, fetched together; all or nothing (see `Shelves`).
    func fetchHome() async -> ApiResult<Shelves>

    /// Every movie (or every show), A–Z. The owner's lists are saved for Common Sense too.
    func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]>

    /// This account's favourites, newest first.
    func favorites() async -> ApiResult<[MediaItem]>

    /// Up to `count` titles of `type` at random (Home's spotlight).
    func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]>

    /// Up to `count` episodes at random (a sub account Home's TV row).
    func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]>

    func search(query: String) async -> ApiResult<[MediaItem]>

    /// One title with everything (versions, tracks). Opening one counts as picking something.
    func details(itemId: String) async -> ApiResult<MediaItem>

    /// Titles like this one, best match first.
    func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]>

    /// Its trailers and other bonus videos (none for an age-limited account: they aren't rated).
    func extras(itemId: String) async -> ApiResult<[Extra]>

    /// Every episode of the show `seriesId`, season by season.
    func episodes(seriesId: String) async -> ApiResult<[MediaItem]>

    /// The episode after `episodeId`, or nil after the last (or when it isn't allowed, or doesn't
    /// fit the time left).
    func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?>

    /// The episode before `episodeId`, or nil before the first (or when it isn't allowed). Not
    /// limited by time: the player checks the time when the user asks for it.
    func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?>

    /// The ways to play `itemId` on this box, best first (see `LibraryApi.possibleStreams`). None
    /// for a title over the account's age limit.
    func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?)
        async -> ApiResult<[PlaybackStream]>

    /// Marks it watched (or not) for this account.
    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void>

    /// Adds it to (or removes it from) this account's favourites, on this device.
    func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void>

    /// Where playback is (the resume point, the watch clock). Sent in the background, not in the
    /// screen's task: the stopped report still goes as the player closes.
    func reportPlayback(report: PlaybackReport)

    /// Waits until every report asked for so far has gone to the server (or failed): for a command
    /// that ends right after playing.
    func reportsFinished() async

    /// What this account last picked for `itemId`; nil if nothing yet.
    func choice(itemId: String) async throws -> ItemChoice?

    func saveChoice(itemId: String, choice: ItemChoice) async throws

    /// Up to `limit` titles this account has watched more than once (on this device), most recent
    /// first.
    func rewatched(limit: Int) async throws -> [MediaItem]

    /// The titles started in this sign-in (by id), from anywhere: the grid swaps them for new ones.
    var playedThisSignIn: Set<String> { get }

    /// See `LibraryApi.downloadSpeed`.
    func downloadSpeed() async -> Int?

    /// See `LibraryApi.endConversion`.
    func endConversion(playSessionId: String) async
}

extension LibraryRepository {
    public func downloadSpeed() async -> Int? { nil }
    public func endConversion(playSessionId: String) async {}

    /// Nothing to wait for: a repository that reports at once, as the tests' do.
    public func reportsFinished() async {}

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
