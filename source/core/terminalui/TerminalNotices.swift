import SwiftMultiplatformRuntime

/// One short line for the user, at the bottom of every screen, gone after a few seconds. Never
/// anything typed into a masked field.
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

/// The app's notices, for any screen: the app provides its own at the top.
public let LocalNotices = staticCompositionLocalOf { TerminalNotices() }
