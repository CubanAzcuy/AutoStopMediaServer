import CoreOutsidePlayerApi
import DataLibraryApi
import FeatureMainApi
import FeaturePlayerApi
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// What the terminal plays with, and what has to be finished before the command ends: the player
/// closed, and the last report (where it stopped) with the server.
public final class TerminalPlaying: @unchecked Sendable {
    /// What makes the video engines: the player that is another program.
    public let engines: any VideoEngineFactory & OutsidePlayers
    private let library: () -> (any LibraryRepository)?
    /// The library of the session something was last played in: its reports are waited for.
    private var reported: (any LibraryRepository)?

    /// `library`: the signed-in session's, or nil.
    public init(
        engines: any VideoEngineFactory & OutsidePlayers,
        library: @escaping () -> (any LibraryRepository)?,
    ) {
        self.engines = engines
        self.library = library
    }

    // MARK: Where the video is shown

    private let chosen = mutableStateOf(PlayerPicture.ownWindow)
    /// How many player screens have the terminal's screen, or are still giving it back.
    private var lent = 0

    /// Where Play shows the video: the way last used. State; main thread.
    public var picture: PlayerPicture {
        get { chosen.value }
        set {
            chosen.value = newValue
            engines.picture = newValue
        }
    }

    /// From now on the other way.
    public func useOtherPicture() { picture = picture == .ownWindow ? .thisTerminal : .ownWindow }

    /// What the key for the other way says.
    public var otherPictureLabel: String {
        picture == .ownWindow ? "Play in the terminal" : "Play in mpv's window"
    }

    /// The screen is the player's to draw the video on. Main thread.
    func lend(_ terminal: Terminal) {
        lent += 1
        terminal.lendScreen()
    }

    /// The player's screen is done with the terminal's screen. It is taken back once the player of
    /// `engine`, if it was let go of, has left it (it leaves the alternate screen as it ends, which
    /// would take the app's screen with it), and no other player has it.
    func giveBack(_ terminal: Terminal, from engine: any OutsidePlayer) {
        // After this turn: by then whatever is leaving the screen has let go of its engine.
        Task { @MainActor in
            if engine.isReleased { await engines.allClosed() }
            lent -= 1
            if lent == 0 { terminal.takeBackScreen() }
        }
    }

    // MARK: Playing

    /// Why `key` can't open now, for the navigator: playing with no player installed. Nil when it
    /// can.
    public func refusal(_ key: any NavKey) -> String? { key is TitlePlayer ? engines.missing : nil }

    /// The player's screen opened. Main thread.
    func opened() { reported = library() ?? reported }

    /// Waits until every player let go of is gone and every report made so far is sent.
    public func finished() async {
        await engines.allClosed()
        await reported?.reportsFinished()
    }
}
