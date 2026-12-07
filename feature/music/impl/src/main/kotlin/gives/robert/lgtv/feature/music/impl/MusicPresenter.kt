package gives.robert.lgtv.feature.music.impl

import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.session.SessionScope

// Session-scoped: made from the signed-in user's graph, so it can inject the LibraryRepository.
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(MusicPresenter::class)
@Inject
class MusicPresenter : StatefulPresenter<MusicEvent, MusicState, MusicPresenter.Internal>(Internal()) {

    /** Everything the presenter tracks. */
    data class Internal(val opened: Boolean = false)

    // ── Start ──────────────────────────────────────────────────────────────────────────────────────

    /** Background work, by key. */
    private enum class Work { Load }

    override suspend fun PresenterScope<Internal>.onStart() {
        // First time only: coming back to this tab keeps what it loaded.
        launchOnce(Work.Load) { load() }
    }

    // ── Self mutations ─────────────────────────────────────────────────────────────────────────────

    /** Loads what the screen shows. Nothing to fetch yet: just marks it opened. */
    private suspend fun PresenterScope<Internal>.load() {
        updateInternal { copy(opened = true) }
    }

    // ── Events in ──────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onEvent(event: MusicEvent) {
        // No events yet: Settings is in Main's bar.
    }

    // ── Internal state out ─────────────────────────────────────────────────────────────────────────

    override fun Internal.toUiState() = MusicState(opened = opened)
}
