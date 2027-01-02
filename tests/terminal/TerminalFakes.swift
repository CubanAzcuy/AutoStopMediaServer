import CoreAiApi
import CoreHostApi
import CoreHostImpl
import CoreOutsidePlayerApi
import CoreStorageApi
import CoreStorageImpl
import CoreTerminalUI
import DataAccountApi
import DataAccountImpl
import DataLibraryApi
import FeatureAccountsImpl
import FeatureDetailsImpl
import FeatureLibraryImpl
import FeatureMainImpl
import FeaturePlayerImpl
import FeatureSearchImpl
import FeatureServerAddImpl
import FeatureStartImpl
import Foundation
import IntegrationsCommonSenseApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal
import XCTest

@testable import CoreOutsidePlayerMpv
@testable import SharedApp

let denAddress = "http://den.media.example"
/// Short, so that a test sees a report, the controls and the end go by.
let playerTimings = PlayerTimings(
    afterEnd: .milliseconds(300),
    controlsFor: .milliseconds(300),
    noticeFor: .milliseconds(300),
    reportEvery: .milliseconds(200),
    readyPoll: .milliseconds(10),
)
let ana = UserProfile(id: "user-1", name: "Ana", requiresPin: false)

/// A server that is not real: sign-in answers what the test set.
class FakeServer: ServerApi, @unchecked Sendable {
    let kind: ServerKind
    var approved = false
    var accountServerList: [AccountServer] = []
    private(set) var connected: [String] = []
    private(set) var startedCodes = 0

    init(kind: ServerKind) { self.kind = kind }

    var signInFlow: SignInFlow { .addressFirst }
    func discover(window: Duration) -> AsyncStream<ApiResult<DiscoveredServer>> {
        AsyncStream { $0.finish() }
    }

    func connect(address: String) async -> ApiResult<ServerInfo> {
        connected.append(address)
        return .content(ServerInfo(name: "Den", version: "1.0", baseUrl: address))
    }

    func startSignIn(server: ServerInfo?) async -> ApiResult<SignInChallenge> {
        startedCodes += 1
        return .content(
            SignInChallenge(
                code: "K7Q\(startedCodes)",
                pollId: "poll",
                url: kind == .plex ? "https://plex.tv/link" : nil,
                serverUrl: server?.baseUrl,
            )
        )
    }

    func checkSignIn(challenge: SignInChallenge) async -> ApiResult<Session?> {
        .content(
            approved
                ? Session(
                    baseUrl: challenge.serverUrl ?? "https://plex.tv",
                    accessToken: "token-code",
                    user: ana,
                ) : nil
        )
    }

    func accountServers(account: Session) async -> ApiResult<[AccountServer]> {
        .content(accountServerList)
    }

    func connect(account: Session, server: AccountServer) async -> ApiResult<ServerSignIn> {
        let info = ServerInfo(
            name: server.name,
            version: nil,
            baseUrl: server.addresses.first ?? "",
        )
        return .content(
            ServerSignIn(
                server: info,
                session: Session(
                    baseUrl: info.baseUrl,
                    accessToken: "token-\(server.id)",
                    user: ana,
                ),
            )
        )
    }
}

final class FakeJellyfin: FakeServer, PasswordSignIn, @unchecked Sendable {
    let goodPassword = "open-sesame"

    init() { super.init(kind: .jellyfin) }

    func signIn(server: ServerInfo, name: String, password: String) async -> ApiResult<Session> {
        if name != "Ana" || password != goodPassword { return .error(.signInRejected(user: name)) }
        return .content(Session(baseUrl: server.baseUrl, accessToken: "token-password", user: ana))
    }
}

final class FakePlex: FakeServer, @unchecked Sendable {
    init() { super.init(kind: .plex) }
    override var signInFlow: SignInFlow { .accountFirst }
}

/// The session's own `LibraryApi`, which the presenters never call: they go through the repository.
private struct UnusedLibraryApi: LibraryApi {
    private var error: ApiError { .notSupported(what: "browse") }

    func libraries() async -> ApiResult<[Library]> { .error(error) }
    func items(library: Library, startIndex: Int, limit: Int) async -> ApiResult<[MediaItem]> {
        .error(error)
    }
    func search(query: String) async -> ApiResult<[MediaItem]> { .error(error) }
    func details(itemId: String) async -> ApiResult<MediaItem> { .error(error) }
    func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> { .error(error) }
    func extras(itemId: String) async -> ApiResult<[Extra]> { .error(error) }
    func episodes(seriesId: String) async -> ApiResult<[MediaItem]> { .error(error) }
    func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .error(error) }
    func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .error(error) }
    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> { .error(error) }
    func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> { .error(error) }
    func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?)
        async -> ApiResult<[PlaybackStream]>
    { .error(error) }
    func fetchHome() async -> ApiResult<Shelves> { .error(error) }
    func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]> { .error(error) }
    func favorites() async -> ApiResult<[MediaItem]> { .error(error) }
    func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]> {
        .error(error)
    }
    func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> { .error(error) }
    func reportPlayback(report: PlaybackReport) async -> ApiResult<Void> { .error(error) }
}

struct FakeApis: MediaApis {
    let jellyfin: FakeJellyfin
    let plex: FakePlex

    func server(kind: ServerKind) -> any ServerApi { kind == .jellyfin ? jellyfin : plex }

    func library(
        kind: ServerKind,
        session: @escaping SessionProvider,
        onUnauthorized: @escaping @Sendable () async -> Void,
        ceiling: RatingCeiling?,
    ) -> any LibraryApi { UnusedLibraryApi() }
}

/// What a stream is asked for with: the sign-in, which must reach the player over its channel and
/// be seen nowhere else.
let streamHeader = "X-Made-Up-Token"
let streamHeaderValue = "made-up-header-value-7731"

/// The library as the test sets it.
final class FakeLibrary: LibraryRepository, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [LibraryType: [MediaItem]] = [:]
    private var showEpisodes: [String: [MediaItem]] = [:]
    private var calls: [String] = []
    private var sent: [PlaybackReport] = []
    private var after: [String: MediaItem] = [:]
    private var before: [String: MediaItem] = [:]
    /// Reports wait this long on their way, as a slow server would make them; `reportsFinished`
    /// waits for them.
    var reportDelay: Duration = .zero
    var searchFails = false
    /// One address and its headers for every title, for a run against a real local server.
    var streamAddress: String?
    var streamHeaders: [String: String]?
    private var underway: [Task<Void, Never>] = []

    /// Every report that has arrived, in order.
    var reports: [PlaybackReport] { lock.withLock { sent } }
    func setNext(after episode: String, _ next: MediaItem) {
        lock.withLock {
            after[episode] = next
            before[next.id] = everythingLocked.first { $0.id == episode }
        }
    }
    private var everythingLocked: [MediaItem] {
        items.values.flatMap { $0 } + showEpisodes.values.flatMap { $0 }
    }

    func set(_ type: LibraryType, _ list: [MediaItem]) { lock.withLock { items[type] = list } }
    func setEpisodes(of show: String, _ list: [MediaItem]) {
        lock.withLock { showEpisodes[show] = list }
    }
    func asked(_ call: String) -> Int { lock.withLock { calls.filter { $0 == call }.count } }
    private func note(_ call: String) { lock.withLock { calls.append(call) } }
    private var unused: ApiError { .notSupported(what: "browse") }
    private var everything: [MediaItem] { lock.withLock { everythingLocked } }

    func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]> {
        .content(lock.withLock { items[type] ?? [] })
    }
    func details(itemId: String) async -> ApiResult<MediaItem> {
        note("details \(itemId)")
        return everything.first { $0.id == itemId }.map { .content($0) } ?? .error(.timeout())
    }
    func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> { .content([]) }
    func extras(itemId: String) async -> ApiResult<[Extra]> { .content([]) }
    func episodes(seriesId: String) async -> ApiResult<[MediaItem]> {
        .content(lock.withLock { showEpisodes[seriesId] ?? [] })
    }
    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> {
        note("setPlayed \(itemId) \(played)")
        return .content(())
    }
    func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> {
        note("setFavorite \(itemId) \(favorite)")
        return .content(())
    }
    func choice(itemId: String) async throws -> ItemChoice? { nil }
    func saveChoice(itemId: String, choice: ItemChoice) async throws {}
    func fetchHome() async -> ApiResult<Shelves> { .error(unused) }
    func favorites() async -> ApiResult<[MediaItem]> { .error(unused) }
    func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]> {
        .error(unused)
    }
    func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> { .error(unused) }
    func search(query: String) async -> ApiResult<[MediaItem]> {
        note("search \(query)")
        if searchFails { return .error(.timeout()) }
        let words = query.lowercased()
        return .content(
            everything.filter { $0.type != .episode && $0.name.lowercased().contains(words) }
        )
    }
    func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> {
        .content(lock.withLock { after[episodeId] })
    }
    func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> {
        .content(lock.withLock { before[episodeId] })
    }
    func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?)
        async -> ApiResult<[PlaybackStream]>
    {
        .content([
            PlaybackStream(
                method: .directPlay,
                format: .file,
                url: streamAddress ?? "http://den.media.example/stream/\(itemId)",
                headers: streamHeaders ?? [streamHeader: streamHeaderValue],
            )
        ])
    }
    func reportPlayback(report: PlaybackReport) {
        let delay = reportDelay
        let task = Task { [self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            lock.withLock { sent.append(report) }
        }
        lock.withLock { underway.append(task) }
    }
    func reportsFinished() async {
        for task in lock.withLock({ underway }) { await task.value }
    }
    func rewatched(limit: Int) async throws -> [MediaItem] { [] }
    var playedThisSignIn: Set<String> { [] }
}

private struct NoLimitClock: WatchClock {
    var session: WatchSession { .unlimited }
    func observeSession() -> AsyncStream<WatchSession> {
        AsyncStream {
            $0.yield(.unlimited)
            $0.finish()
        }
    }
    func fits(_ length: Duration) -> Bool { true }
    func picked() {}
    func nothingFits() {}
    func stopped() {}
    func end(why: String) {}
}

private struct NoReports: EndingReports {
    func report(item: MediaItem, positionMs: Int64, onSaved: @escaping @Sendable () -> Void) {}
}

struct FakeLibraryProviders: LibraryProviders {
    let repository: FakeLibrary

    func library(for graph: SessionGraph) -> SessionLibrary {
        SessionLibrary(
            repository: repository,
            watchClock: NoLimitClock(),
            endingReports: NoReports(),
        )
    }
}

private struct NoSync: CommonSenseSync {
    var progress: SyncProgress { .idle }
    func observeProgress() -> AsyncStream<SyncProgress> { AsyncStream { $0.finish() } }
    func start() {}
    func resume() {}
    func linkPage(itemId: String, pageUrl: String) {}
    func pageLookup(itemId: String) -> AsyncStream<PageLookup> { AsyncStream { $0.finish() } }
}

private struct NoRatings: CommonSenseRatings {
    func review(itemId: String) -> AsyncStream<CommonSenseReview?> { AsyncStream { $0.finish() } }
    func library() -> AsyncStream<[RatedTitle]> { AsyncStream { $0.finish() } }
    func ownAge(itemId: String) -> AsyncStream<Int?> { AsyncStream { $0.finish() } }
    func setOwnAge(itemId: String, age: Int?) async throws {}
}

struct NoCommonSense: CommonSenseProviders {
    func commonSense(for graph: SessionGraph) -> SessionCommonSense {
        SessionCommonSense(sync: NoSync(), ratings: NoRatings())
    }
}

/// Opens nothing; keeps what it was asked.
final class FakeLinks: LinkOpener, @unchecked Sendable {
    private(set) var asked: [String] = []

    func open(_ url: String) -> Bool {
        asked.append(url)
        return true
    }
}

/// A computer whose folders are under a folder of the test's: the "desktop app's" among them, to
/// see that it stays untouched.
struct FakeFolders: DataFolders {
    let home: String

    func folder(appName: String) -> String { home + "/Application Support/" + appName }
    func makePrivateFolder(_ path: String) throws {
        try FileManager.default.createDirectory(
            atPath: path,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700],
        )
    }
    func resolved(_ path: String) -> String { URL(fileURLWithPath: path).standardizedFileURL.path }
}

/// The app with its real stores, accounts and sign-in over a database in `folder`, and servers and
/// a library that are not real. A second one over the same folder is the command started again.
@MainActor
final class World {
    let jellyfin: FakeJellyfin
    let plex: FakePlex
    let library: FakeLibrary
    let links = FakeLinks()
    let mpv = FakeMpv()
    let signIns: DefaultSignInManager
    let subAccounts: DefaultSubAccountRepository
    let parts: TerminalWiring

    init(
        folder: String,
        jellyfin: FakeJellyfin = FakeJellyfin(),
        plex: FakePlex = FakePlex(),
        library: FakeLibrary = FakeLibrary(),
        hasMpv: Bool = true,
        model: any LanguageModel = NoModel(),
        engines: MpvEngines? = nil,
    ) {
        self.jellyfin = jellyfin
        self.plex = plex
        self.library = library
        let apis = FakeApis(jellyfin: jellyfin, plex: plex)
        let database = StorageDatabase(
            databaseFile: DatabaseFile(path: folder + "/" + DatabaseFile.fileName)
        )
        let servers = SqlServerStore(storageDatabase: database)
        let locks = SqlAccountLockStore(storageDatabase: database)
        let catalog = SqlCatalogStore(storageDatabase: database)
        let signIns = DefaultSignInManager(
            mediaApis: apis,
            serverStore: servers,
            accountLockStore: locks,
            serverAuth: ServerAuth(),
        )
        let clock = SystemAccountClock()
        let attempts = PinAttempts(accountClock: clock)
        let accounts = DefaultAccountRepository(
            serverStore: servers,
            accountLockStore: locks,
            signInManager: signIns,
            pinAttempts: attempts,
            accountClock: clock,
        )
        let complete = CompleteSignIn(serverStore: servers, signInManager: signIns)
        let providers = FakeLibraryProviders(repository: library)
        self.signIns = signIns
        subAccounts = DefaultSubAccountRepository(
            signInManager: signIns,
            accountLockStore: locks,
            pinAttempts: attempts,
            accountClock: clock,
        )
        parts = TerminalWiring(
            start: Instantiator {
                StartPresenter(
                    startupCheck: SavedSessionCheck(serverStore: servers, signInManager: signIns),
                    timing: BootTiming(perCharacter: .zero, linePause: .zero, endPause: .zero),
                )
            },
            serverAdd: Instantiator {
                ServerAddPresenter(
                    key: $0,
                    mediaApis: apis,
                    serverStore: servers,
                    completeSignIn: complete,
                    pollInterval: .milliseconds(10),
                )
            },
            accounts: Instantiator {
                AccountsPresenter(accountRepository: accounts, signInManager: signIns)
            },
            main: Instantiator {
                MainPresenter(key: $0, signInManager: signIns, libraryProviders: providers)
            },
            library: Instantiator {
                LibraryPresenter(type: $0, signInManager: signIns, libraryProviders: providers)
            },
            details: Instantiator {
                MovieDetailsPresenter(
                    arguments: $0,
                    signInManager: signIns,
                    libraryProviders: providers,
                    catalogStore: catalog,
                    commonSenseProviders: NoCommonSense(),
                )
            },
            search: Instantiator {
                SearchPresenter(
                    signInManager: signIns,
                    libraryProviders: providers,
                    languageModel: model,
                )
            },
            player: Instantiator {
                PlayerPresenter(
                    launch: $0,
                    signInManager: signIns,
                    libraryProviders: providers,
                    endingReportEmails: NoEndingEmails(),
                    timings: playerTimings,
                )
            },
            links: links,
            playing: TerminalPlaying(
                engines: engines
                    ?? MpvEngines(
                        programs: FakePrograms(installed: hasMpv),
                        processes: mpv,
                        channels: mpv,
                        hints: FakeHints(),
                    ),
                library: { signIns.signedIn.map { providers.library(for: $0).repository } },
            ),
        )
    }

    func open(columns: Int = 100, rows: Int = 24) -> TerminalTest {
        let parts = parts
        return TerminalTest(columns: columns, rows: rows, fullscreen: true) {
            HourGlassTerminal(parts)
        }
    }
}

extension World {
    /// Signs Ana in to the Den with her name and password, as a person would.
    func signedIn(columns: Int = 100, rows: Int = 24) async -> TerminalTest {
        let screen = open(columns: columns, rows: rows)
        await screen.untilShows("Which kind of server?")
        screen.press(.enter)
        await screen.untilShows("The address of the Jellyfin server")
        screen.type("den.media.example")
        screen.press(.enter)
        await screen.untilShows("Sign in to Den")
        screen.type("Ana")
        screen.press(.tab)
        screen.type(jellyfin.goodPassword)
        screen.press(.enter)
        await screen.untilShows("‹Movies›")
        return screen
    }
}

extension TerminalTest {
    /// Lets the app work until `isIt` holds for what is on screen: its presenters wait for stores
    /// and servers off the main thread.
    func until(
        _ what: String,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ isIt: (String) -> Bool,
    ) async {
        for _ in 0..<400 {
            if isIt(frame) { return }
            await advance(50)
            try? await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("Never came: \(what). On screen:\n\(frame)", file: file, line: line)
    }

    func untilShows(_ text: String, file: StaticString = #filePath, line: UInt = #line) async {
        await until("“\(text)”", file: file, line: line) { $0.contains(text) }
    }

    /// Everything a person could read: the screen, what scrolled away, and what a pipe would get.
    var everythingShown: String { frame + scrollback + plainOutput + events.joined() }
}

func newFolder() -> String {
    let folder = NSTemporaryDirectory() + "hourglass-terminal-tests-" + UUID().uuidString
    // swiftlint:disable:next force_try - test set-up: a crash is a failure
    try! FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    return folder
}

func movie(
    _ id: String,
    _ name: String,
    _ year: Int,
    overview: String? = nil,
    minutes: Int = 100,
    genres: [String] = [],
    userData: UserData = .none,
) -> MediaItem {
    MediaItem(
        id: id,
        name: name,
        year: year,
        type: .movie,
        libraryId: nil,
        overview: overview,
        genres: genres,
        officialRating: "PG-13",
        versions: [oneVersion],
        runtime: .seconds(minutes * 60),
        userData: userData,
    )
}

let oneVersion = MediaVersion(
    id: "v1",
    name: "1080p",
    audio: [
        AudioTrack(id: "1", language: "eng", isDefault: true),
        AudioTrack(id: "2", language: "jpn"),
    ],
)
let arrival = movie(
    "m1",
    "Arrival",
    2016,
    overview:
        "A linguist is asked to speak with visitors whose ships hang over twelve places on Earth.",
    minutes: 116,
    genres: ["Science Fiction"],
)
let dune = movie(
    "m2",
    "Dune",
    2021,
    overview: "A young duke's son goes to the desert world his family is given.",
    minutes: 155,
    genres: ["Science Fiction"],
    userData: UserData(resumePosition: .seconds(62 * 60)),
)
let heat = movie(
    "m3",
    "Heat",
    1995,
    overview: "A detective and a thief, each the best at his work.",
    minutes: 170,
    genres: ["Crime"],
    userData: UserData(played: true),
)
let severance = MediaItem(
    id: "s1",
    name: "Severance",
    year: 2022,
    type: .series,
    libraryId: nil,
    overview: "Office workers whose memories are split between work and home.",
)
let severanceEpisodes = [
    MediaItem(
        id: "e1",
        name: "Good News About Hell",
        year: 2022,
        type: .episode,
        libraryId: nil,
        seasonNumber: 1,
        episodeNumber: 1,
        seriesId: "s1",
        overview: "Someone new arrives on the severed floor.",
        versions: [oneVersion],
        runtime: .seconds(57 * 60),
    ),
    MediaItem(
        id: "e2",
        name: "Half Loop",
        year: 2022,
        type: .episode,
        libraryId: nil,
        seasonNumber: 1,
        episodeNumber: 2,
        seriesId: "s1",
        overview: "The team is shown what the work is for.",
        versions: [oneVersion],
        runtime: .seconds(53 * 60),
    ),
]

func filledLibrary() -> FakeLibrary {
    let library = FakeLibrary()
    library.set(.movies, [arrival, dune, heat])
    library.set(.shows, [severance])
    library.setEpisodes(of: "s1", severanceEpisodes)
    library.setNext(after: "e1", severanceEpisodes[1])
    return library
}
