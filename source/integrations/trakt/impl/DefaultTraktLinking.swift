import CoreBasics
import CoreStorageApi
import DataLibraryApi
import IntegrationsTraktApi
import SafeDI
import SdkApi

/// Linking an account to Trakt and unlinking it.
extension DefaultTrakt {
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

    public func isLinked(account: AccountKey) async -> Bool {
        if !traktApi.configured { return false }
        return await savedLink(account) != nil
    }
}
