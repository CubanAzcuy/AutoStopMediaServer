import CorePresenter
import IntegrationsTraktApi

/// What a settings row does: opens a screen, switches the loading board (Flip ⇄ LED), or links (or
/// unlinks) Trakt.
public enum SettingsAction: Hashable, Sendable {
    case accounts, parental, commonSense, trakt, loadingBoard, components, attributions
}

/// One row: what OK does (`action`), its `label`, and a second line (`detail`, e.g. a sync's
/// progress).
public struct SettingsRow: Hashable, Sendable {
    public var action: SettingsAction
    public var label: String
    public var detail: String?

    public init(_ action: SettingsAction, _ label: String, _ detail: String? = nil) {
        self.action = action
        self.label = label
        self.detail = detail
    }
}

/// "Are you sure?" before Trakt is unlinked: `title`, `message`.
public struct UnlinkConfirm: Hashable, Sendable {
    public var title: String
    public var message: String

    public init(title: String, message: String) {
        self.title = title
        self.message = message
    }
}

public struct SettingsState: UiState {
    /// In order.
    public var rows: [SettingsRow]
    /// Linking Trakt: the code to enter on a phone. Nil: not linking.
    public var traktPanel: TraktText.Panel?
    /// OK on a linked Trakt: are you sure? Nil: not asking.
    public var unlinkConfirm: UnlinkConfirm?

    public init(
        rows: [SettingsRow] = [],
        traktPanel: TraktText.Panel? = nil,
        unlinkConfirm: UnlinkConfirm? = nil,
    ) {
        self.rows = rows
        self.traktPanel = traktPanel
        self.unlinkConfirm = unlinkConfirm
    }
}

public enum SettingsEvent: UiEvent {
    /// OK on a settings row.
    case settingPicked(SettingsAction)
    /// The Trakt code panel: stop linking (`retry` false), or start again.
    case traktPanelAnswered(retry: Bool)
    /// The answer to "unlink Trakt?": `unlink`, or keep it.
    case unlinkAnswered(unlink: Bool)
    case backPressed
}
