import CoreStorageApi
import DataAccountImpl
import Foundation

/// The wrong PIN tries, in a file in the terminal's own folder beside the database: the command is
/// stopped and started at will, and a count kept in memory would start over each time. A wait is
/// saved as the time of day it ends at, so it runs on while the command is not running.
struct PinTriesFile: Sendable {
    /// One account's tries as the file has them.
    private struct Entry: Codable {
        var baseUrl: String
        var accountId: String
        var count: Int
        /// When it takes a PIN again, in ms since 1970; nil: now.
        var lockedUntilMillis: Int64?
    }

    static let fileName = "pin-tries.json"

    let path: String
    /// The time of day in ms since 1970; a test sets it.
    private let nowMillis: @Sendable () -> Int64

    init(
        folder: String,
        nowMillis: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) },
    ) {
        path = folder + "/" + Self.fileName
        self.nowMillis = nowMillis
    }

    /// What was saved, with each wait as what is left of it now. Nothing when there is no file, or
    /// it can't be read.
    func read() -> [PinFailures] {
        guard let data = FileManager.default.contents(atPath: path),
            let entries = try? JSONDecoder().decode([Entry].self, from: data)
        else { return [] }
        let now = nowMillis()
        return entries.map { entry in
            let left = entry.lockedUntilMillis.map { $0 - now } ?? 0
            return PinFailures(
                account: AccountKey(baseUrl: entry.baseUrl, accountId: entry.accountId),
                count: entry.count,
                lockedFor: left > 0 ? .milliseconds(left) : nil,
            )
        }
    }

    /// Replaces the file, for its owner only. With no tries left to keep, the file goes. A file
    /// that can't be written is not an error for the screen: the tries are then counted until the
    /// command ends, as before.
    func write(_ failures: [PinFailures]) {
        if failures.isEmpty {
            try? FileManager.default.removeItem(atPath: path)
            return
        }
        let now = nowMillis()
        let entries =
            failures.sorted {
                ($0.account.baseUrl, $0.account.accountId) < (
                    $1.account.baseUrl, $1.account.accountId,
                )
            }
            .map { failed in
                Entry(
                    baseUrl: failed.account.baseUrl,
                    accountId: failed.account.accountId,
                    count: failed.count,
                    lockedUntilMillis: failed.lockedFor.map { now + millisecondsOf($0) },
                )
            }
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
    }
}

/// `time` in whole ms, rounded up: a wait is never saved shorter than it is.
private func millisecondsOf(_ time: Duration) -> Int64 {
    let parts = time.components
    return parts.seconds * 1000 + (parts.attoseconds + 999_999_999_999_999) / 1_000_000_000_000_000
}
