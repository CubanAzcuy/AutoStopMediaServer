package gives.robert.lgtv.feature.music.impl

import androidx.compose.runtime.Composable
import androidx.navigation3.runtime.NavKey
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.sdk.session.SessionScope

// Session-scoped: made from the signed-in user's graph, so it can inject the LibraryRepository.
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(MusicPresenter::class)
@Inject
class MusicPresenter : Presenter<MusicEvent, MusicState> {

    /** Nothing to load or do yet: Settings is in Main's bar. */
    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<MusicState, MusicEvent> =
        Screen(MusicState(opened = true), rememberEventSink { })
}
