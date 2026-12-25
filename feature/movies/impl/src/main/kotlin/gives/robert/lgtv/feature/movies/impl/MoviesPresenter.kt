package gives.robert.lgtv.feature.movies.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.navigation3.runtime.NavKey
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.StartedEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.boardAccent
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.rememberLoadingMessage
import gives.robert.lgtv.ui.shelf.letterIndexOf

/** Loads every movie (the server's whole collection, A–Z), like Home loads its shelves. */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(MoviesPresenter::class)
@Inject
class MoviesPresenter(
    private val library: LibraryRepository,
    /** Who's signed in, where. */
    private val active: AccountSession,
    private val phrases: LoadingPhrases,
) : Presenter<SharedEvents, MoviesState> {

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<MoviesState, SharedEvents> {
        var collection by rememberRetained { mutableStateOf<ApiResult<List<MediaItem>>?>(null) }
        // What had been played when the list on screen was loaded.
        var playedAtLoad by rememberRetained { mutableStateOf(emptySet<String>()) }

        // Coming back to this tab keeps what it loaded, unless it failed (tried again) or something has been played since
        // (loaded again behind the list, for the watched marks). A 401 has already ended the session by the time this sees it.
        StartedEffect {
            val played = library.playedThisSignIn
            if (collection is ApiResult.Content && played == playedAtLoad) return@StartedEffect
            // After a failure, the loading board again.
            if (collection is ApiResult.Error) collection = null
            val loaded = library.fetchAll(LibraryType.MOVIES)
            collection = kept(collection, loaded)
            if (loaded is ApiResult.Content) playedAtLoad = played
        }

        val eventSink = rememberEventSink<SharedEvents> { event ->
            when (event) {
                // Shared: a movie opens the details page.
                is SharedEvents.MediaSelected -> navigator.push(MovieDetails(event.media.id))
                // The tab's own: none yet.
                is MoviesEvent -> Unit
            }
        }

        val items = (collection as? ApiResult.Content)?.value
        return Screen(
            MoviesState(
                loadingMessage = rememberLoadingMessage(phrases, Destination.Movies, active.kind.boardAccent(), loading = collection == null),
                error = (collection as? ApiResult.Error)?.type?.message,
                items = items,
                letters = remember(items) { if (items == null) emptyMap() else letterIndexOf(items.map { item -> item.sortName }) },
            ),
            eventSink,
        )
    }

    /** What to show after a load: a failure never replaces a list already on screen. */
    private fun kept(shown: ApiResult<List<MediaItem>>?, loaded: ApiResult<List<MediaItem>>): ApiResult<List<MediaItem>> =
        if (loaded is ApiResult.Error && shown is ApiResult.Content) shown else loaded
}
