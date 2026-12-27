import SdkApi

/// The tasks that live as long as the signed-in user's session: `SignInManager` cancels them when they sign out, switch account or the server
/// rejects them.
public final class SessionCoroutineScope: Sendable {
    private struct Running: Equatable, Sendable {
        var tasks: [Int: Task<Void, Never>] = [:]
        var startedSoFar = 0
        var cancelled = false
    }

    private let running = StateHolder(Running())

    public init() {}

    public var isActive: Bool { !running.value.cancelled }

    /// Starts `work`; not at all once the session has ended.
    public func launch(_ work: @escaping @Sendable () async -> Void) {
        running.update { running in
            guard !running.cancelled else { return }
            running.startedSoFar += 1
            let id = running.startedSoFar
            running.tasks[id] = Task {
                await work()
                self.finished(id)
            }
        }
    }

    public func cancel() {
        var tasks: [Task<Void, Never>] = []
        running.update { running in
            tasks = Array(running.tasks.values)
            running.tasks = [:]
            running.cancelled = true
        }
        for task in tasks { task.cancel() }
    }

    private func finished(_ id: Int) { running.update { $0.tasks[id] = nil } }
}
