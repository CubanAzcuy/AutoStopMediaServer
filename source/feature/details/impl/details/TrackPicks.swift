import CorePresenter
import CoreUILogic
import DataLibraryApi
import SdkApi
import SwiftMultiplatformRuntime

// In Kotlin this is in feature/main/api; only the title page picks tracks here so far.

/// Which version, audio and subtitles a title plays with, for a presenter: `picks`, `start` once the title is loaded, then `pick` for each
/// change. A change is remembered for the title, for next time.
final class TrackPicks {
    private let state = mutableStateOf(Picks(versionId: nil, audioId: nil, subtitleId: nil))

    var picks: Picks { state.value }

    func start(_ picks: Picks) { state.value = picks }

    /// Picks `id` for `setting` on `item`.
    func pick(_ item: MediaItem, setting: PlaybackSetting, id: String?, library: any LibraryRepository) {
        let picked = state.value.with(setting, id: id, versions: item.versions)
        state.value = picked
        let choice = choiceOf(item.versions, versionId: picked.versionId, audioId: picked.audioId, subtitleId: picked.subtitleId)
        // The repository finishes its own saves; one that fails only means the defaults next time.
        Task { try? await library.saveChoice(itemId: item.id, choice: choice) }
    }
}

extension Picks {
    /// With `id` picked for `setting`: another version is another file, so it's back to that one's default tracks.
    fileprivate func with(_ setting: PlaybackSetting, id: String?, versions: [MediaVersion]) -> Picks {
        var copy = self
        switch setting {
        case .version:
            guard let version = versions.first(where: { $0.id == id }) else { return self }
            return Picks(versionId: version.id, audioId: version.defaultAudio()?.id, subtitleId: version.defaultSubtitle()?.id)
        case .audio:
            guard let id else { return self }
            copy.audioId = id
        case .subtitles:
            copy.subtitleId = id
        }
        return copy
    }
}
