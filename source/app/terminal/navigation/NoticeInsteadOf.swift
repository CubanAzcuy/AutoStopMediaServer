import FeatureAccountsApi
import FeatureCommonSenseApi
import FeatureGalleryApi
import FeatureMainApi
import FeatureMusicApi
import FeatureServerAddApi
import FeatureSettingsApi
import FeatureStartApi
import SwiftMultiplatformNavigation

/// What to say instead of opening `key`; nil for the screens the terminal has.
func noticeInsteadOf(_ key: any NavKey) -> String? {
    switch key {
        case is Start, is ServerAdd, is Accounts, is Main, is TitlePlayer: nil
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
