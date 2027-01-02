import CoreStorageApi
import CoreStorageImpl
import DataLibraryApi
import Foundation
import IntegrationsTraktApi
import XCTest

@testable import IntegrationsTraktImpl

let rob = AccountKey(baseUrl: "http://media.example", accountId: "u1")
/// A sub account's key, as Parental controls makes it.
let mia = AccountKey(baseUrl: "http://media.example", accountId: "sub:mia")
let matrix = TraktMedia.movie(TraktIds(tmdb: 603))

let hourMillis: Int64 = 60 * 60 * 1000
let dayMillis: Int64 = 24 * hourMillis

/// Waits until `condition` holds, failing after a few seconds.
func eventually(_ condition: () async -> Bool, file: StaticString = #filePath, line: UInt = #line)
    async
{
    for _ in 0..<2_500 {
        if await condition() { return }
        try? await Task.sleep(nanoseconds: 2_000_000)
    }
    XCTFail("it never happened", file: file, line: line)
}

/// Time that moves only when a test says.
final class ManualClock: TraktClock, @unchecked Sendable {
    private let lock = NSLock()
    private var now = Duration.zero
    private var sleepers:
        [UUID: (deadline: Duration, continuation: CheckedContinuation<Void, Error>)] = [:]
    private var cancelled: Set<UUID> = []

    var sleeperCount: Int { lock.withLock { sleepers.count } }

    func currentTimeMillis() -> Int64 { elapsed().components.seconds * 1000 }

    func elapsed() -> Duration { lock.withLock { now } }

    func sleep(for duration: Duration) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<Void, Error>) in
                let alreadyCancelled = lock.withLock {
                    if cancelled.remove(id) != nil { return true }
                    sleepers[id] = (now + duration, continuation)
                    return false
                }
                if alreadyCancelled { continuation.resume(throwing: CancellationError()) }
            }
        } onCancel: {
            let sleeper = lock.withLock {
                let sleeper = sleepers.removeValue(forKey: id)
                if sleeper == nil { cancelled.insert(id) }
                return sleeper
            }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    func advance(by duration: Duration) { lock.withLock { now += duration } }

    /// Waits for someone to sleep, moves to when the first of them wakes, and wakes it.
    func wake() async {
        await eventually { self.sleeperCount > 0 }
        let sleeper = lock.withLock {
            let first = sleepers.min { $0.value.deadline < $1.value.deadline }
            if let first {
                sleepers[first.key] = nil
                now = max(now, first.value.deadline)
            }
            return first?.value
        }
        sleeper?.continuation.resume()
    }
}

/// Holds whoever waits until it's opened (or their task is cancelled).
final class Gate: Sendable {
    private let opened: AsyncStream<Void>
    private let opening: AsyncStream<Void>.Continuation

    init() { (opened, opening) = AsyncStream.makeStream(of: Void.self) }

    func open() { opening.finish() }

    func wait() async throws {
        for await _ in opened {}
        try Task.checkCancellation()
    }
}

/// Trakt as a script: approved after `pollsBeforeApproval` polls. Set a closure to answer
/// differently.
final class ScriptedTrakt: TraktApi, @unchecked Sendable {
    private let lock = NSLock()
    private let pollsBeforeApproval: Int
    let configured: Bool
    private(set) var polls = 0
    private(set) var watchedAsked = 0
    private(set) var refreshed: [String] = []
    private(set) var tokensUsed: [String] = []
    private(set) var added: [TraktMedia] = []
    private(set) var removed: [TraktMedia] = []

    var onStart: (@Sendable () async throws -> Void)?
    var onPoll: (@Sendable () async throws -> TraktTokens?)?
    var onRefresh: (@Sendable () async throws -> TraktTokens)?
    var onWatched: (@Sendable () async throws -> TraktWatched)?
    var onScrobble: (@Sendable () async throws -> Void)?

    init(pollsBeforeApproval: Int = 1, configured: Bool = true) {
        self.pollsBeforeApproval = pollsBeforeApproval
        self.configured = configured
    }

    func startDeviceAuth() async throws -> TraktDeviceCode {
        try await onStart?()
        return TraktDeviceCode(
            deviceCode: "device",
            userCode: "ABCD1234",
            verificationUrl: "https://trakt.tv/activate",
            intervalSeconds: 5,
            expiresInSeconds: 600,
        )
    }

    func pollDeviceAuth(code: TraktDeviceCode) async throws -> TraktTokens? {
        let poll = lock.withLock {
            polls += 1
            return polls
        }
        if let onPoll { return try await onPoll() }
        return poll > pollsBeforeApproval
            ? TraktTokens(
                accessToken: "access",
                refreshToken: "refresh",
                expiresInSeconds: 90 * 24 * 3600,
            ) : nil
    }

    func refresh(refreshToken: String) async throws -> TraktTokens {
        lock.withLock { refreshed.append(refreshToken) }
        if let onRefresh { return try await onRefresh() }
        return TraktTokens(
            accessToken: "new-access",
            refreshToken: "new-refresh",
            expiresInSeconds: 90 * 24 * 3600,
        )
    }

    func username(accessToken: String) async throws -> String { "viewer" }

    func scrobble(
        accessToken: String,
        action: ScrobbleAction,
        media: TraktMedia,
        progressPercent: Double,
    ) async throws {
        lock.withLock { tokensUsed.append(accessToken) }
        try await onScrobble?()
    }

    func addToHistory(accessToken: String, media: [TraktMedia]) async throws {
        lock.withLock { added += media }
    }

    func removeFromHistory(accessToken: String, media: [TraktMedia]) async throws {
        lock.withLock { removed += media }
    }

    func watched(accessToken: String) async throws -> TraktWatched {
        lock.withLock { watchedAsked += 1 }
        if let onWatched { return try await onWatched() }
        return TraktWatched(movies: [TraktIds(tmdb: 603)], episodes: [])
    }
}

/// A `DefaultTrakt` on an empty in-memory database, a script for Trakt and a clock that stands
/// still.
struct TraktSetup {
    let api: ScriptedTrakt
    let store: SqlTraktLinkStore
    let clock = ManualClock()
    let trakt: DefaultTrakt

    init(_ api: ScriptedTrakt = ScriptedTrakt()) throws {
        self.api = api
        store = SqlTraktLinkStore(storageDatabase: try StorageDatabase.inMemory())
        trakt = DefaultTrakt(traktApi: api, traktLinkStore: store, clock: clock)
    }

    func signIn(_ account: AccountKey = rob, expiresInMillis: Int64 = 90 * dayMillis) async throws {
        try await store.save(
            account: account,
            link: StoredTraktLink(
                username: "viewer",
                accessToken: "access",
                refreshToken: "refresh",
                expiresAtMillis: expiresInMillis,
            ),
        )
    }

    func stored(_ account: AccountKey = rob) async -> StoredTraktLink? {
        for await saved in store.link(account: account) { return saved }
        return nil
    }

    func linkNow(_ account: AccountKey = rob) async -> TraktLink? {
        for await link in trakt.link(account: account) { return link }
        return nil
    }
}

/// What a link stream has said, from the start.
final class LinkLog: @unchecked Sendable {
    private let lock = NSLock()
    private var seen: [TraktLink] = []
    private var following: Task<Void, Never>?

    var links: [TraktLink] { lock.withLock { seen } }

    init(_ stream: AsyncStream<TraktLink>) {
        following = Task { [weak self] in
            for await link in stream { self?.add(link) }
        }
    }

    deinit { following?.cancel() }

    private func add(_ link: TraktLink) { lock.withLock { seen.append(link) } }
}
