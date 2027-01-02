import CoreStorageApi
import DataAccountImpl
import Foundation
import IntegrationsTraktApi
import SdkApi

private struct StoreBroken: Error {}

/// PINs and sub accounts in memory; `failsReads` and `failsWrites` break it.
final class ParentalLockStore: AccountLockStore, @unchecked Sendable {
    var failsReads = false
    var failsWrites = false
    private let lock = NSLock()
    private var pins: [String: StoredPin] = [:]
    private var accounts: [StoredSubAccount] = []

    func savePin(baseUrl: String, userId: String, pin: StoredPin) async throws {
        try checkWrite()
        lock.withLock { pins["\(baseUrl) \(userId)"] = pin }
    }

    func pin(baseUrl: String, userId: String) async throws -> StoredPin? {
        try checkRead()
        return lock.withLock { pins["\(baseUrl) \(userId)"] }
    }

    func subAccounts(baseUrl: String, parentUserId: String) async throws -> [StoredSubAccount] {
        try checkRead()
        return lock.withLock {
            accounts.filter { $0.baseUrl == baseUrl && $0.parentUserId == parentUserId }
        }
    }

    func subAccount(id: String) async throws -> StoredSubAccount? {
        try checkRead()
        return lock.withLock { accounts.first { $0.id == id } }
    }

    func insertSubAccount(_ account: StoredSubAccount) async throws {
        try checkWrite()
        lock.withLock { accounts.append(account) }
    }

    func setMaxAge(id: String, maxAge: Int?) async throws { try change(id) { $0.maxAge = maxAge } }
    func setLook(id: String, look: String) async throws { try change(id) { $0.look = look } }
    func setTimed(id: String, timed: Bool) async throws { try change(id) { $0.timed = timed } }
    func touchSubAccount(id: String, atMillis: Int64) async throws {
        try change(id) { $0.lastUsedAtMillis = atMillis }
    }

    func deleteSubAccount(id: String) async throws {
        try checkWrite()
        lock.withLock { accounts.removeAll { $0.id == id } }
    }

    private func change(_ id: String, _ edit: (inout StoredSubAccount) -> Void) throws {
        try checkWrite()
        lock.withLock {
            guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
            edit(&accounts[index])
        }
    }

    private func checkRead() throws { if failsReads { throw StoreBroken() } }
    private func checkWrite() throws { if failsWrites { throw StoreBroken() } }
}

struct ParentalClock: AccountClock {
    func nowMillis() -> Int64 { 0 }
    func uptime() -> Duration { .zero }
}

/// Writes down what it was asked; a link starts and stops as asked, and the test sets the rest.
final class ParentalTrakt: TraktAccounts, @unchecked Sendable {
    private let lock = NSLock()
    private var made: [String] = []
    private var links: [String: StateHolder<TraktLink>] = [:]
    var calls: [String] { lock.withLock { made } }

    func set(_ subAccountId: String, _ link: TraktLink) {
        holder("sub:\(subAccountId)").value = link
    }

    func link(account: AccountKey) -> AsyncStream<TraktLink> { holder(account.accountId).values }
    func startLinking(account: AccountKey) {
        note("start", account)
        holder(account.accountId).value = .starting
    }

    func cancelLinking(account: AccountKey) {
        note("cancel", account)
        holder(account.accountId).value = .notLinked
    }
    func unlink(account: AccountKey) async throws { note("unlink", account) }

    private func holder(_ accountId: String) -> StateHolder<TraktLink> {
        lock.withLock {
            if let kept = links[accountId] { return kept }
            let new = StateHolder(TraktLink.notLinked)
            links[accountId] = new
            return new
        }
    }

    private func note(_ call: String, _ account: AccountKey) {
        lock.withLock { made.append("\(call) \(account.baseUrl) \(account.accountId)") }
    }
}
