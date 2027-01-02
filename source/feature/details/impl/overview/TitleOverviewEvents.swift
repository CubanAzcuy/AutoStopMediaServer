import CoreNavigation
import CorePresenter
import CoreStorageApi
import CoreUILogic
import DataLibraryApi
import FeatureDetailsApi
import FeatureMainApi
import FeaturePlayerApi
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// What the overview presenter keeps between compositions.
struct OverviewMemory {
    let kept: MutableState<OverviewKept>
    let overviewOpen: MutableState<Bool>
    let attempt: MutableState<Int>
    /// The player's been asked for and this hasn't been back since: another OK doesn't open a
    /// second one.
    let playerAsked: MutableState<Bool>
}

/// The overview's buttons, as things are when one is pressed.
struct OverviewEvents {
    let navigator: any Navigator
    let library: SessionLibrary?
    let memory: OverviewMemory
    let time: WatchTime

    func handle(_ event: TitleOverviewEvent) {
        switch event {
            case .buttonClicked(let action): press(action)
            case .overviewShown(let open): memory.overviewOpen.value = open
            case .timeUpOk: time.confirmTimeUp()
            case .retryClicked:
                if memory.kept.value.error != nil {
                    memory.kept.value.error = nil
                    memory.attempt.value += 1
                }
            case .backClicked: navigator.back()
        }
    }

    private func press(_ action: DetailsAction) {
        guard let library, let shown = memory.kept.value.title else { return }
        switch action {
            case .play, .restart:
                play(shown, fromStart: action == .restart, library: library)
            case .favorite:
                let favorite = !shown.item.userData.isFavorite
                let kept = memory.kept
                Task { @MainActor in
                    _ = await library.repository.setFavorite(
                        itemId: shown.item.id,
                        favorite: favorite,
                    )
                    kept.value.title?.item.userData.isFavorite = favorite
                }
            case .trailer, .watched, .mediaInfo: break  // not offered here
        }
    }

    /// From where it stopped, or the start (not once rewind is off); only what fits the time left.
    private func play(_ shown: OverviewTitle, fromStart: Bool, library: SessionLibrary) {
        let kept = memory.kept
        let playerAsked = memory.playerAsked
        if playerAsked.value { return }
        let target = shown.toPlay
        let resume = target.userData.resumePosition
        let from = fromStart ? nil : resume
        let length = target.lengthFrom(from)
        if let rewindOff = rewindRefusal(
            library.watchClock.session,
            startMs: from?.milliseconds ?? 0,
            resume: resume,
        ) {
            kept.value.notice = rewindOff
        } else if library.watchClock.fits(length ?? .seconds(Int64(Int32.max))) {
            playerAsked.value = true
            kept.value.notice = nil
            Task { @MainActor in
                navigator.push(
                    await self.playerFor(target, from: from, library: library.repository)
                )
            }
        } else {
            kept.value.notice = doesntFitNote(length, minutesLeft: time.minutesLeft)
        }
    }

    /// The player for `target`, with the account's picks for it.
    private func playerFor(_ target: MediaItem, from: Duration?, library: any LibraryRepository)
        async -> TitlePlayer
    {
        let picks = (try? await library.choice(itemId: target.id))
            .picksFor(target.versions)
        return TitlePlayer(
            itemId: target.id,
            startMs: from?.milliseconds ?? 0,
            versionId: picks.versionId,
            audioId: picks.audioId,
            subtitleId: picks.subtitleId,
            fromDetails: true,
        )
    }
}
