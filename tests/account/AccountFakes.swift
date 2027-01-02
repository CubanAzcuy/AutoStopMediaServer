import CoreStorageApi
import CoreStorageImpl
import DataAccountApi
import DataAccountImpl
import Foundation
import SdkApi
import SdkSession
import XCTest

let den = "http://den.media.example"
let attic = "http://attic.media.example"

/// Time that only moves when told to.
final class HandClock: AccountClock, @unchecked Sendable {
    private let lock = NSLock()
    private var passed = Duration.zero

    func advance(_ by: Duration) { lock.withLock { passed += by } }

    func uptime() -> Duration { lock.withLock { passed } }

    func nowMillis() -> Int64 { uptime().components.seconds * 1000 + 1 }
}

/// Remembers the sessions started; its graphs have no working library.
final class RecordingSignInManager: SignInManager, @unchecked Sendable {
    private let lock = NSLock()
    private var graph: SessionGraph?
    private var sessions: [AccountSession] = []

    var started: [AccountSession] { lock.withLock { sessions } }
    var signedIn: SessionGraph? { lock.withLock { graph } }
    var signOutNotice: String? { nil }

    func observeSignedIn() -> AsyncStream<SessionGraph?> { AsyncStream { $0.finish() } }
    func observeKickedOut() -> AsyncStream<String> { AsyncStream { $0.finish() } }
    func observeSignOutNotice() -> AsyncStream<String?> { AsyncStream { $0.finish() } }

    func signIn(_ active: AccountSession) async {
        lock.withLock {
            sessions.append(active)
            graph = SessionGraph(active: active, library: NoLibrary())
        }
    }

    func signOut(notice: String?) async { lock.withLock { graph = nil } }
    func rejected(_ active: AccountSession) async {}
    func resumeLastSession() async -> Bool { false }
}

/// Two servers with a user each, on an in-memory database.
struct AccountSetup {
    let servers: SqlServerStore
    let locks: SqlAccountLockStore
    let clock = HandClock()
    let pinAttempts: PinAttempts
    let signInManager = RecordingSignInManager()
    let accounts: DefaultAccountRepository
    let owners: DefaultSubAccountRepository

    init() throws {
        let database = try StorageDatabase.inMemory()
        servers = SqlServerStore(storageDatabase: database)
        locks = SqlAccountLockStore(storageDatabase: database)
        pinAttempts = PinAttempts(accountClock: clock)
        accounts = DefaultAccountRepository(
            serverStore: servers,
            accountLockStore: locks,
            signInManager: signInManager,
            pinAttempts: pinAttempts,
            accountClock: clock,
        )
        owners = DefaultSubAccountRepository(
            signInManager: signInManager,
            accountLockStore: locks,
            pinAttempts: pinAttempts,
            accountClock: clock,
        )
    }

    func saveUsers() async throws {
        try await servers.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        try await servers.saveUser(
            baseUrl: den,
            userId: "u1",
            userName: "First",
            imageUrl: nil,
            accessToken: "token-one",
        )
        try await servers.saveServer(baseUrl: attic, kind: .plex, name: "Attic")
        try await servers.saveUser(
            baseUrl: attic,
            userId: "u2",
            userName: "Second",
            imageUrl: nil,
            accessToken: "token-two",
        )
    }

    func saved(_ baseUrl: String) async throws -> (server: SavedServer, user: SavedUser) {
        let server = try await servers.server(baseUrl: baseUrl)
        let users = try await servers.users(baseUrl: baseUrl)
        return (try XCTUnwrap(server), try XCTUnwrap(users.first))
    }

    /// Signs the first user in as themself, so `owners` manages their PIN and sub accounts.
    func signInAsFirstOwner() async throws {
        let first = try await saved(den)
        await signInManager.signIn(
            .owner(PrimaryAccountOwner(server: first.server, user: first.user))
        )
    }
}

struct NoLibrary: LibraryApi {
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
