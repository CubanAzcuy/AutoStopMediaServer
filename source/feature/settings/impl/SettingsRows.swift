import CoreUILogic
import IntegrationsTraktApi
import SdkSession

/// The screen's rows. Signed out: the component tests and the attributions. Signed in: the
/// account's too, and the owner's own (PIN and sub accounts, Common Sense, Trakt) only for the
/// primary account owner. A row whose part the app hasn't given is left out.
public func settingsRows(
    active: AccountSession?,
    connections: any SettingsConnections,
    progress: CommonSenseProgress,
    loadingStyle: BoardStyle,
    traktLink: TraktLinkState,
) -> [SettingsRow] {
    var rows: [SettingsRow] = []
    if let active {
        let owner = isOwner(active)
        rows.append(
            SettingsRow(.accounts, "Switch account", "Every server and user saved on this device")
        )
        if owner && connections.parentalControls != nil {
            rows.append(
                SettingsRow(
                    .parental,
                    "Parental controls",
                    "Your PIN, and sub accounts with an age limit",
                )
            )
        }
        if owner && connections.commonSenseLibrary != nil {
            rows.append(SettingsRow(.commonSense, "Common Sense", syncDetailOf(progress)))
        }
        if owner && connections.trakt != nil {
            rows.append(SettingsRow(.trakt, TraktText.rowLabel, TraktText.rowDetail(traktLink)))
        }
        rows.append(SettingsRow(.loadingBoard, "Loading board", loadingStyleLabel(loadingStyle)))
    }
    if connections.componentGallery != nil {
        rows.append(SettingsRow(.components, "Component tests"))
    }
    rows.append(SettingsRow(.attributions, "Attributions"))
    return rows
}

public func isOwner(_ active: AccountSession) -> Bool {
    if case .owner = active { true } else { false }
}

/// The loading board row's second line: the look now (OK switches it).
private func loadingStyleLabel(_ style: BoardStyle) -> String {
    switch style {
        case .flap: "Flip: split-flap tiles"
        case .led: "LED: dot-matrix lights"
    }
}

/// The sync row's second line: what it does, or how far it's got.
private func syncDetailOf(_ progress: CommonSenseProgress) -> String {
    switch progress {
        case .idle: "Age ratings for your movies and shows: sync, and fix any by hand"
        case .running(let rated, let total):
            total == 0
                ? "Getting your library ready…"
                : "Rating in the background: \(rated) of \(total) rated so far"
        case .done(let rated, let total):
            total == 0
                ? "Up to date: every title has been looked up"
                : "Done: \(rated) of \(total) rated (the rest aren't on Common Sense)"
        case .failed(let reason): "Stopped: \(reason). Open it to try again"
    }
}
