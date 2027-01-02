import SwiftMultiplatformRuntime

/// What a list of titles is told by the screen around it (the tabs).
public struct TitleListPlace {
    /// The bottom line while the list shows.
    public var keyLine: String
    /// The title a presenter asked to show: it is selected when the list has it.
    public var wanted: MutableState<String?>
    /// Tab and Shift-Tab.
    public var toNextTab: () -> Void
    public var toPreviousTab: () -> Void

    public init(
        keyLine: String,
        wanted: MutableState<String?>,
        toNextTab: @escaping () -> Void,
        toPreviousTab: @escaping () -> Void,
    ) {
        self.keyLine = keyLine
        self.wanted = wanted
        self.toNextTab = toNextTab
        self.toPreviousTab = toPreviousTab
    }
}
