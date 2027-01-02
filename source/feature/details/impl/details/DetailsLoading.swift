import CoreBasics
import CoreNavigation
import CorePresenter
import CoreStorageApi
import CoreUILogic
import DataLibraryApi
import FeatureDetailsApi
import FeatureMainApi
import FeaturePlayerApi
import IntegrationsCommonSenseApi
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

@MainActor
func loadPage(
    _ itemId: String,
    library: any LibraryRepository,
    kept: MutableState<DetailsKept>,
    tracks: TrackPicks,
) async {
    let loadDetails = LoadDetails(library: library)
    // A page left before all of it had come is loaded again.
    if let shown = kept.value.page, shown.pending.isEmpty {
        guard let now = await loadDetails.watching(itemId), !Task.isCancelled,
            var page = kept.value.page
        else { return }
        page.item.userData = now.userData
        page.episodes = now.episodes
        kept.value.page = page
        return
    }
    let failure = await loadDetails(itemId) { arrival in
        switch arrival {
            case .page(let page): showPage(page, kept: kept, tracks: tracks)
            case .part(let part): kept.value.page?.add(part)
        }
    }
    guard !Task.isCancelled, let failure, kept.value.page == nil else { return }
    kept.value.error = failure.message
}

/// The page as its item arrives. Over one already shown, that one's parts stay until they come
/// again, and so do the picks.
private func showPage(_ page: DetailsPage, kept: MutableState<DetailsKept>, tracks: TrackPicks) {
    var next = kept.value
    var shown = page
    if let old = next.page {
        if shown.pending.contains(.extras) { shown.extras = old.extras }
        if shown.pending.contains(.similar) { shown.similar = old.similar }
        if shown.pending.contains(.episodes) { shown.episodes = old.episodes }
    } else {
        tracks.start(page.picks)
    }
    next.page = shown
    next.error = nil
    kept.value = next
}
