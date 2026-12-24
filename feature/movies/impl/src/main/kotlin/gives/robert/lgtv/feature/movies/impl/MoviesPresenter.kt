package gives.robert.lgtv.feature.movies.impl

import android.util.Log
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
import gives.robert.lgtv.presenter.StartedOnceEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.sdk.api.ApiError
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

    companion object {
        private const val TAG = "MoviesPresenter"
    }

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<MoviesState, SharedEvents> {
        var collection by rememberRetained { mutableStateOf<ApiResult<List<MediaItem>>?>(null) }

        // Once: coming back to this tab keeps what it loaded. A 401 has already ended the session by the time this sees it.
        StartedOnceEffect {
            val loaded = library.fetchAll(LibraryType.MOVIES)
            if (loaded is ApiResult.Error) Log.w(TAG, "fetchAll failed: ${loaded.type}", (loaded.type as? ApiError.Unknown)?.cause)
            collection = loaded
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
}
