import CoreStorageApi
import DataLibraryApi

/// The linkings under way, by account.
struct LinkJobs: Sendable {
    var jobs: [AccountKey: LinkJob] = [:]
    var started = 0
}

/// One linking under way.
struct LinkJob: Sendable {
    let number: Int
    let task: Task<Void, Never>
}

/// What has been watched, by account: what was heard, and what is being asked now (everyone who
/// needs it waits for the same answer).
struct WatchedState: Sendable {
    var cache: [AccountKey: Cached] = [:]
    var loads: [AccountKey: Task<TraktWatched, Never>] = [:]
}

/// What Trakt said, asked again after `until` (on `TraktClock.elapsed`).
struct Cached: Sendable {
    let watched: TraktWatched
    let until: Duration
}
