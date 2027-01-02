import CoreBasics
import CoreStorageApi
import DataLibraryApi
import IntegrationsTraktApi
import SafeDI
import SdkApi

/// `TraktAccounts` and `TraktSync`: each account's Trakt sign-in, kept in the store, its access
/// token refreshed shortly before it runs out, and what it has watched asked again every
/// `watchedFor`. Make one per app: `TraktAccounts` and `TraktSync` must be the same object.
@Instantiable(fulfillingAdditionalTypes: [TraktAccounts.self, TraktSync.self])
public final class DefaultTrakt: TraktAccounts, TraktSync, Instantiable {
    /// A token this close to running out is refreshed first. They last a day: much less than that,
    /// or every call would refresh.
    private static let refreshBeforeMillis: Int64 = 60 * 60 * 1000

    /// What an account has watched is asked again after this long.
    private static let watchedFor = Duration.seconds(5 * 60)

    /// Trakt didn't answer: not asked again before this.
    private static let retryAfter = Duration.seconds(60)

    /// The longest a screen waits for what was watched the first time; it carries on in the
    /// background.
    private static let longestWait = Duration.seconds(1)

    /// Added to the time between device-code polls each time Trakt says to slow down.
    private static let slowDownStep = Duration.seconds(5)

    @Received private let traktApi: any TraktApi
    @Received private let traktLinkStore: any TraktLinkStore
    private let clock: any TraktClock
    /// Linking in progress (starting, waiting, failed), by account; none: what's saved says.
    private let linking = StateHolder<[AccountKey: TraktLink]>([:])
    /// Its lock also guards changes to `linking`.
    private let links = Locked(LinkJobs())
    private let watchedState = Locked(WatchedState())
    private let tokens = AsyncLock()

    public convenience init(traktApi: any TraktApi, traktLinkStore: any TraktLinkStore) {
        self.init(traktApi: traktApi, traktLinkStore: traktLinkStore, clock: SystemTraktClock())
    }

    public init(traktApi: any TraktApi, traktLinkStore: any TraktLinkStore, clock: any TraktClock) {
        self.traktApi = traktApi
        self.traktLinkStore = traktLinkStore
        self.clock = clock
    }

    // MARK: - Linking

    public func link(account: AccountKey) -> AsyncStream<TraktLink> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let (changes, changed) = AsyncStream.makeStream(
                of: Void.self,
                bufferingPolicy: .bufferingNewest(1),
            )
            let saved = traktLinkStore.link(account: account)
            let inProgress = linking.values
            let following = Task {
                await withTaskGroup(of: Void.self) { group in
                    group.addTask { for await _ in saved { changed.yield() } }
                    group.addTask { for await _ in inProgress { changed.yield() } }
                    group.addTask { [self] in
                        var last: TraktLink?
                        for await _ in changes {
                            let next = await currentLink(account)
                            if next != last { continuation.yield(next) }
                            last = next
                        }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in following.cancel() }
        }
    }

    public func startLinking(account: AccountKey) {
        if !traktApi.configured { return }
        links.withLock { links in
            links.jobs[account]?.task.cancel()
            links.started += 1
            let number = links.started
            linking.update { $0[account] = .starting }
            // The task's first change waits for this lock, so it finds itself in the jobs.
            links.jobs[account] = LinkJob(
                number: number,
                task: Task { await runLinking(account, number: number) },
            )
        }
    }

    public func cancelLinking(account: AccountKey) {
        _ = stopLinking(account)
    }

    public func unlink(account: AccountKey) async throws {
        let linkTask = stopLinking(account)
        let load = watchedState.withLock { $0.loads.removeValue(forKey: account) }
        load?.cancel()
        // Stopped first, or they could save a new token after this one is gone.
        await linkTask?.value
        _ = await load?.value
        await tokens.lock()
        do {
            try await traktLinkStore.remove(account: account)
        } catch {
            await tokens.unlock()
            throw error
        }
        await tokens.unlock()
        watchedState.withLock { $0.cache[account] = nil }
    }

    /// Asks for a code, shows it, and polls until it's entered (or runs out).
    private func runLinking(_ account: AccountKey, number: Int) async {
        do {
            let code = try await traktApi.startDeviceAuth()
            setLinking(
                account,
                number: number,
                to: .waiting(userCode: code.userCode, url: code.verificationUrl),
            )
            let until = clock.elapsed() + .seconds(code.expiresInSeconds)
            var interval = Duration.seconds(code.intervalSeconds)
            var approved: TraktTokens?
            while approved == nil {
                if clock.elapsed() >= until {
                    throw TraktException.failed("The code ran out. Start again.")
                }
                try await clock.sleep(for: interval)
                do {
                    approved = try await traktApi.pollDeviceAuth(code: code)
                } catch TraktException.slowDown {
                    interval += Self.slowDownStep
                }
            }
            guard let approved else { return }
            let username = try await traktApi.username(accessToken: approved.accessToken)
            try Task.checkCancellation()
            try await save(account, tokens: approved, username: username)
            setLinking(account, number: number, to: nil)
        } catch is CancellationError {
            // Whoever cancelled has already cleared it.
        } catch let failure as TraktException {
            setLinking(account, number: number, to: .failed(message: failure.message))
        } catch {
            setLinking(
                account,
                number: number,
                to: .failed(message: "Couldn't save the Trakt sign-in"),
            )
        }
        links.withLock { links in
            // Finished: forgotten, unless another has taken its place.
            if links.jobs[account]?.number == number { links.jobs[account] = nil }
        }
    }

    /// Cancels `account`'s linking, if any, and gives its task to wait for.
    private func stopLinking(_ account: AccountKey) -> Task<Void, Never>? {
        links.withLock { links in
            let job = links.jobs.removeValue(forKey: account)
            job?.task.cancel()
            linking.update { $0[account] = nil }
            return job?.task
        }
    }

    /// Shows where linking `number` stands, unless it has been cancelled or replaced.
    private func setLinking(_ account: AccountKey, number: Int, to link: TraktLink?) {
        links.withLock { links in
            if links.jobs[account]?.number != number { return }
            linking.update { $0[account] = link }
        }
    }

    private func currentLink(_ account: AccountKey) async -> TraktLink {
        if !traktApi.configured { return .unavailable }
        // In progress is read first: it's cleared only after the sign-in is saved, so what's saved
        // is never older.
        if let inProgress = linking.value[account] { return inProgress }
        if let saved = await savedLink(account) { return .linked(username: saved.username) }
        return .notLinked
    }

    // MARK: - Sync

    public func isLinked(account: AccountKey) async -> Bool {
        if !traktApi.configured { return false }
        return await savedLink(account) != nil
    }

    public func scrobble(
        account: AccountKey,
        action: ScrobbleAction,
        media: TraktMedia,
        progressPercent: Double,
    ) async {
        guard let token = await accessToken(account) else { return }
        await quietly("scrobble \(action.rawValue)") {
            try await traktApi.scrobble(
                accessToken: token,
                action: action,
                media: media,
                progressPercent: progressPercent,
            )
        }
        // Trakt counts a stop at 80% or more as watched.
        if action == .stop && progressPercent >= 80 {
            remember(account, media: media, watched: true)
        }
    }

    public func setWatched(account: AccountKey, media: TraktMedia, watched: Bool) async {
        guard let token = await accessToken(account) else { return }
        await quietly("history") {
            if watched {
                try await traktApi.addToHistory(accessToken: token, media: [media])
            } else {
                try await traktApi.removeFromHistory(accessToken: token, media: [media])
            }
        }
        remember(account, media: media, watched: watched)
    }

    /// Every list and page asks this first, so it hardly waits: what was heard last, even when it's
    /// old (a new answer is asked for in the background), else `longestWait` at most.
    public func watched(account: AccountKey) async -> TraktWatched {
        let (known, load): (TraktWatched?, Task<TraktWatched, Never>?) = watchedState.withLock {
            state in
            let cached = state.cache[account]
            if let cached, clock.elapsed() < cached.until { return (cached.watched, nil) }
            // A load takes itself out, under this lock, when it's done.
            let asking = state.loads[account] ?? Task { await askWatched(account) }
            state.loads[account] = asking
            return (cached?.watched, asking)
        }
        if let known { return known }
        guard let load else { return .nothing }
        return await firstAnswer(of: load, within: Self.longestWait, clock: clock) ?? .nothing
    }

    /// Asks Trakt and keeps the answer; when it fails, what was known, for `retryAfter`. Not
    /// linked: nothing is kept.
    private func askWatched(_ account: AccountKey) async -> TraktWatched {
        let answer = await fetchWatched(account)
        return watchedState.withLock { state in
            // Cancelled: unlinking has taken it out already, and a later load may be in its place.
            if Task.isCancelled { return .nothing }
            state.loads[account] = nil
            switch answer {
                case .notLinked:
                    return .nothing
                case .fresh(let fresh):
                    state.cache[account] = Cached(
                        watched: fresh,
                        until: clock.elapsed() + Self.watchedFor,
                    )
                    return fresh
                case .failed:
                    let known = state.cache[account]?.watched ?? .nothing
                    state.cache[account] = Cached(
                        watched: known,
                        until: clock.elapsed() + Self.retryAfter,
                    )
                    return known
            }
        }
    }

    private func fetchWatched(_ account: AccountKey) async -> WatchedAnswer {
        if !(await isLinked(account: account)) { return .notLinked }
        guard let token = await accessToken(account) else {
            // The token turned out to be revoked: not linked any more, so nothing is kept.
            return await isLinked(account: account) ? .failed : .notLinked
        }
        guard
            let fresh = await quietly(
                "watched",
                { try await traktApi.watched(accessToken: token) },
            )
        else { return .failed }
        return .fresh(fresh)
    }

    /// Changes what's cached as watched, so the app shows it at once (Trakt is asked again later).
    private func remember(_ account: AccountKey, media: TraktMedia, watched: Bool) {
        watchedState.withLock { state in
            if let cached = state.cache[account] {
                state.cache[account] = Cached(
                    watched: cached.watched.with(media, watched: watched),
                    until: cached.until,
                )
            }
        }
    }

    // MARK: - Tokens

    /// `account`'s access token, refreshed first when it's about to run out; nil: not linked, or
    /// run out and the refresh failed. A refresh Trakt refuses for good (access revoked) unlinks
    /// the account. It runs to its end even if the caller is cancelled: Trakt hands out each
    /// refresh token once, so a new one must be saved.
    private func accessToken(_ account: AccountKey) async -> String? {
        await Task {
            await tokens.lock()
            let token = await lockedAccessToken(account)
            await tokens.unlock()
            return token
        }
        .value
    }

    private func lockedAccessToken(_ account: AccountKey) async -> String? {
        guard let saved = await savedLink(account) else { return nil }
        let now = clock.currentTimeMillis()
        if saved.expiresAtMillis - now > Self.refreshBeforeMillis { return saved.accessToken }
        let refreshed: TraktTokens
        do {
            refreshed = try await traktApi.refresh(refreshToken: saved.refreshToken)
        } catch TraktException.revoked {
            await forgetRevoked(account, refreshToken: saved.refreshToken)
            return nil
        } catch {
            log("refresh failed: \(wordsFor(error))")
            return saved.expiresAtMillis > now ? saved.accessToken : nil
        }
        do {
            try await save(account, tokens: refreshed, username: saved.username)
        } catch {
            log("the new token couldn't be saved")
        }
        return refreshed.accessToken
    }

    /// Removes the sign-in whose `refreshToken` was refused, unless the account has been linked
    /// again since.
    private func forgetRevoked(_ account: AccountKey, refreshToken: String) async {
        log("access was revoked: unlinking")
        if await savedLink(account)?.refreshToken != refreshToken { return }
        do {
            try await traktLinkStore.remove(account: account)
        } catch {
            log("the revoked sign-in couldn't be removed")
        }
        watchedState.withLock { $0.cache[account] = nil }
    }

    private func save(_ account: AccountKey, tokens: TraktTokens, username: String) async throws {
        let expiresAt = clock.currentTimeMillis() + tokens.expiresInSeconds * 1000
        try await traktLinkStore.save(
            account: account,
            link: StoredTraktLink(
                username: username,
                accessToken: tokens.accessToken,
                refreshToken: tokens.refreshToken,
                expiresAtMillis: expiresAt,
            ),
        )
    }

    private func savedLink(_ account: AccountKey) async -> StoredTraktLink? {
        for await saved in traktLinkStore.link(account: account) { return saved }
        return nil
    }
}

/// A failing call is only logged.
extension DefaultTrakt {
    /// Runs `call`; Trakt failing is logged and gives nil.
    @discardableResult
    private func quietly<Value>(_ what: String, _ call: () async throws -> Value) async -> Value? {
        do {
            return try await call()
        } catch {
            log("\(what) failed: \(wordsFor(error))")
            return nil
        }
    }

    private func wordsFor(_ error: any Error) -> String {
        (error as? TraktException)?.message ?? "cancelled or unknown"
    }

    private func log(_ words: String) { print("Trakt: \(words)") }
}

/// What asking Trakt for the watched history came to.
private enum WatchedAnswer {
    case notLinked
    case failed
    case fresh(TraktWatched)
}
