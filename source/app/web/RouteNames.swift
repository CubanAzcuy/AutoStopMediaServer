import CoreNavigation
import FeatureAccountsApi
import FeatureCommonSenseApi
import FeatureGalleryApi
import FeatureMainApi
import FeatureMusicApi
import FeatureSearchApi
import FeatureServerAddApi
import FeatureSettingsApi
import FeatureStartApi
import SwiftMultiplatformNavigationUI

/// The app's short names for its screens in the browser's address. A screen that isn't named here
/// keeps the long form.
public func routeNames() -> KeyAddresses {
    var names = KeyAddresses()
    names.add(Start.self, "start") { Start() }
    names.add(Accounts.self, "accounts") { Accounts() }
    names.add(ServerAdd.self, "add-server") { ServerAdd() }
    names.add(
        Main.self,
        write: { $0.tab.rawValue },
        read: { MainTab(rawValue: $0).map { Main(tab: $0) } },
    )
    names.add(Settings.self, "settings") { Settings() }
    names.add(Attributions.self, "attributions") { Attributions() }
    names.add(Music.self, "music") { Music() }
    names.add(GridSearch.self, "find") { GridSearch() }
    names.add(ComponentGallery.self, "components") { ComponentGallery() }
    names.add(ParentalControls.self, "parental") { ParentalControls() }
    names.add(CommonSenseLibrary.self, "common-sense") { CommonSenseLibrary() }
    names.add(TitleDetails.self, "title", id: { $0.itemId }, make: { TitleDetails(itemId: $0) })
    names.add(TitlePlayer.self, "play", id: playing, make: player)
    names.add(ComponentDemo.self, "component", id: { $0.id }, make: { ComponentDemo(id: $0) })
    return names
}

/// A player's part of the address: the title, where it starts, and whether its page is behind it,
/// as "id@ms@details". With tracks or a version picked it keeps the long form, which has them all
/// (empty: that).
private func playing(_ key: TitlePlayer) -> String {
    guard key.versionId == nil, key.audioId == nil, key.subtitleId == nil else { return "" }
    return "\(key.itemId)@\(key.startMs)" + (key.fromDetails ? "@details" : "")
}

private func player(_ part: String) -> TitlePlayer {
    let parts = part.split(separator: "@").map(String.init)
    return TitlePlayer(
        itemId: parts.first ?? part,
        startMs: parts.count > 1 ? Int64(parts[1]) ?? 0 : 0,
        fromDetails: parts.last == "details",
    )
}
