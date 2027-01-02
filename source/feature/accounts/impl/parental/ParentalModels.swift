import CorePresenter
import IntegrationsTraktApi

/// Parental controls: `lines` (the PIN, each sub account, Add sub account), and whichever step of a change is showing: a PIN to type
/// (`pinPrompt`), a name (`newName`) or a choice (`picker`: a mode, an age limit, or what to change). `notice`: what just happened
/// ("PIN set").
public struct ParentalState: UiState {
    public var loading: Bool
    public var userName: String
    public var lines: [ParentalLine]
    public var pinPrompt: PinPrompt?
    /// The new sub account's name so far; nil: not being asked.
    public var newName: String?
    public var picker: OptionPicker?
    public var notice: String?
    /// Linking a sub account's Trakt: the code to enter on a phone. Nil: not linking.
    public var traktPanel: TraktText.Panel?

    public init(
        loading: Bool = true,
        userName: String = "",
        lines: [ParentalLine] = [],
        pinPrompt: PinPrompt? = nil,
        newName: String? = nil,
        picker: OptionPicker? = nil,
        notice: String? = nil,
        traktPanel: TraktText.Panel? = nil,
    ) {
        self.loading = loading
        self.userName = userName
        self.lines = lines
        self.pinPrompt = pinPrompt
        self.newName = newName
        self.picker = picker
        self.notice = notice
        self.traktPanel = traktPanel
    }
}

/// One line: `label`, a second line, and what OK sends (`onOk`).
public struct ParentalLine: Hashable, Sendable {
    public var label: String
    public var detail: String?
    public var onOk: ParentalEvent
}

/// One choice: `label` ("Timed", "Up to 8"), and a second line (`detail`) when it needs one.
public struct PickOption: Hashable, Sendable {
    public var label: String
    public var detail: String?

    public init(_ label: String, _ detail: String? = nil) {
        self.label = label
        self.detail = detail
    }
}

/// Picking one of `options`: `selected` (its index; the current one, ticked) or nil.
public struct OptionPicker: Hashable, Sendable {
    public var title: String
    public var options: [PickOption]
    public var selected: Int?
}

public enum ParentalEvent: UiEvent, Hashable {
    case setPinClicked
    case addSubAccountClicked
    case subAccountClicked(subAccountId: String)
    case pinEntered(String)
    case nameChanged(String)
    case nameDone
    case optionPicked(Int)
    case cancelled
    case backPressed

    /// The Trakt code panel: stop linking (`retry` false), or start again.
    case traktPanelAnswered(retry: Bool)
}
