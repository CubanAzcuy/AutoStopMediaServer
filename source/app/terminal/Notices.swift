import FeatureAccountsApi
import FeatureCommonSenseApi
import FeatureGalleryApi
import FeatureMainApi
import FeatureMusicApi
import FeatureServerAddApi
import FeatureSettingsApi
import FeatureStartApi
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

let playingNotBuilt = "Playing is not built yet."
let timedProfilesRefused = "Timed and child profiles are not supported in the terminal yet."
let pressAgainToQuit = "Press Esc again to quit."

/// One short line for the user, at the bottom of every screen, gone after a few seconds. Never anything typed into a masked field.
public final class TerminalNotices {
    private let shown = mutableStateOf("")
    private let count = mutableStateOf(0)

    public init() {}

    /// Snapshot state. "" when there is none.
    public var text: String { shown.value }
    /// Tells one notice from the next with the same words.
    public var number: Int { count.value }

    public func show(_ notice: String) {
        shown.value = notice
        count.value += 1
    }

    public func clear() { shown.value = "" }
}

/// What to say instead of opening `key`; nil for the screens the terminal has.
func noticeInsteadOf(_ key: any NavKey) -> String? {
    switch key {
    case is Start, is ServerAdd, is Accounts, is Main: nil
    case is TitlePlayer: playingNotBuilt
    case is Settings: notInTerminal("Settings")
    case is ParentalControls: notInTerminal("Parental controls")
    case is Attributions: notInTerminal("The credits")
    case is CommonSenseLibrary: notInTerminal("The Common Sense list")
    case is Music: notInTerminal("Music")
    case is ComponentGallery, is ComponentDemo: notInTerminal("The component gallery")
    default: notInTerminal("That screen")
    }
}

private func notInTerminal(_ what: String) -> String { "\(what) is not in the terminal yet." }

/// The bottom line: the notice while there is one, else the keys.
@Composable
func StatusLine(_ notices: TerminalNotices, keys: String) {
    let notice = notices.text
    LaunchedEffect(notices.number) { _ in
        try? await delay(3000)
        if !Task.isCancelled { notices.clear() }
    }
    if notice.isEmpty {
        Text(keys, style: .dim, maxLines: 1)
    } else {
        Text(notice, color: .yellow, maxLines: 1)
    }
}

/// Escape on the first screen: once says how to quit, twice quits. A screen's own Back, written after this, is asked first.
@Composable
func QuitsOnSecondEscape(_ notices: TerminalNotices) {
    let terminal = LocalTerminal.current
    let armed = remember { mutableStateOf(0) }
    BackHandler {
        if armed.value != 0, armed.value == notices.number, notices.text == pressAgainToQuit {
            terminal.exit(0)
        } else {
            notices.show(pressAgainToQuit)
            armed.value = notices.number
        }
    }
}
