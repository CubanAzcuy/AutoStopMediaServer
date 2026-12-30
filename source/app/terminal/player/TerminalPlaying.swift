import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatformNavigation

/// What the terminal plays with, and what has to be finished before the command ends: the player closed, and the last report (where it
/// stopped) with the server.
public final class TerminalPlaying: @unchecked Sendable {
    let engines: MpvEngines
    private let library: () -> (any LibraryRepository)?
    /// The library of the session something was last played in: its reports are waited for.
    private var reported: (any LibraryRepository)?

    /// `library`: the signed-in session's, or nil.
    init(engines: MpvEngines, library: @escaping () -> (any LibraryRepository)?) {
        self.engines = engines
        self.library = library
    }

    /// Why `key` can't open now, for the navigator: playing with no player installed. Nil when it can.
    func refusal(_ key: any NavKey) -> String? { key is TitlePlayer ? engines.missing : nil }

    /// The player's screen opened. Main thread.
    func opened() { reported = library() ?? reported }

    /// Waits until every player let go of is gone and every report made so far is sent.
    public func finished() async {
        await engines.allClosed()
        await reported?.reportsFinished()
    }
}
