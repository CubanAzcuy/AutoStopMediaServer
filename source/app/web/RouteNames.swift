import CoreNavigation
import FeatureAccountsApi
import FeatureGalleryApi
import FeatureMainApi
import FeatureMusicApi
import FeatureSearchApi
import FeatureServerAddApi
import FeatureSettingsApi
import FeatureStartApi
import SwiftMultiplatformNavigationUI

/// The app's short names for its screens in the browser's address. A screen that isn't named here keeps the long form.
public func routeNames() -> KeyAddresses {
    var names = KeyAddresses()
    names.add(Start.self, "start") { Start() }
    names.add(Accounts.self, "accounts") { Accounts() }
    names.add(ServerAdd.self, "add-server") { ServerAdd() }
    names.add(Main.self, write: { $0.tab.rawValue }, read: { MainTab(rawValue: $0).map { Main(tab: $0) } })
    names.add(Settings.self, "settings") { Settings() }
    names.add(Attributions.self, "attributions") { Attributions() }
    names.add(Music.self, "music") { Music() }
    names.add(GridSearch.self, "find") { GridSearch() }
    names.add(ComponentGallery.self, "components") { ComponentGallery() }
    return names
}
