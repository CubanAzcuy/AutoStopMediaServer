import SdkSession

/// Everything of `data/library` that lives as long as one sign-in.
public struct SessionLibrary: Sendable {
    public var repository: any LibraryRepository
    public var watchClock: any WatchClock
    public var endingReports: any EndingReports

    public init(
        repository: any LibraryRepository,
        watchClock: any WatchClock,
        endingReports: any EndingReports,
    ) {
        self.repository = repository
        self.watchClock = watchClock
        self.endingReports = endingReports
    }
}

/// The session's `LibraryRepository`, `WatchClock` and `EndingReports`. App-wide: ask with the
/// signed-in `SessionGraph`; the same graph gets the same objects.
///
///     guard let graph = signInManager.signedIn else { … }
///     let library = libraryProviders.library(for: graph).repository
public protocol LibraryProviders: Sendable {
    func library(for graph: SessionGraph) -> SessionLibrary
}
