import Foundation

/// Bytes as they come, cut into lines.
struct LineCutter {
    private var pending = Data()

    /// The whole lines in what has come so far, without their line breaks.
    mutating func take(_ bytes: Data) -> [String] {
        pending.append(bytes)
        var lines: [String] = []
        while let end = pending.firstIndex(of: 10) {
            var line = pending[pending.startIndex..<end]
            if line.last == 13 { line.removeLast() }
            lines.append(String(decoding: line, as: UTF8.self))
            pending = Data(pending[pending.index(after: end)...])
        }
        return lines
    }
}

/// How a started program ended, for those who wait for it.
final class ProcessEnd: @unchecked Sendable {
    private let lock = NSLock()
    private var code: Int32?
    private var waiting: [CheckedContinuation<Int32, Never>] = []

    var hasEnded: Bool { lock.withLock { code != nil } }

    func set(_ exitCode: Int32) {
        let resumed: [CheckedContinuation<Int32, Never>] = lock.withLock {
            code = exitCode
            defer { waiting = [] }
            return waiting
        }
        for continuation in resumed { continuation.resume(returning: exitCode) }
    }

    func wait() async -> Int32 {
        await withCheckedContinuation { continuation in
            let known: Int32? = lock.withLock {
                if code == nil { waiting.append(continuation) }
                return code
            }
            if let known { continuation.resume(returning: known) }
        }
    }
}

/// A short name nobody can guess, for a folder or a pipe.
func unguessableName() -> String {
    "hourglass-"
        + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16).lowercased()
}
