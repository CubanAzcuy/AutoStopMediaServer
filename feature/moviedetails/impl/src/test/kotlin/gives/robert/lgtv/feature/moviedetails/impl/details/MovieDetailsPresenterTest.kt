package gives.robert.lgtv.feature.moviedetails.impl.details

import gives.robert.lgtv.testing.FakeLibraryRepository
import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.test
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.navigation.ExternalLinks
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.AudioTrack
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.ExtraKind
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.sdk.api.library.SubtitleTrack
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.testing.FakeCommonSenseRatings
import gives.robert.lgtv.testing.FakeCommonSenseSync
import gives.robert.lgtv.testing.FakeLibraryApi
import gives.robert.lgtv.testing.TestSession
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import gives.robert.lgtv.ui.playback.PlaybackSetting
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class MovieDetailsPresenterTest {

    // updateInternal applies on Dispatchers.Main; unit tests have no Android main thread.
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    private val english = AudioTrack("1", language = "eng")
    private val japanese = AudioTrack("2", language = "jpn", isDefault = true)
    private val forced = SubtitleTrack("3", language = "eng", isForced = true)
    private val uhd = MediaVersion("v4k", "4K", audio = listOf(english, japanese), subtitles = listOf(forced))
    private val hdVersion = MediaVersion("v1080", "1080p", audio = listOf(english))
    private val movie = MediaItem("m1", "Akira", 1988, ItemType.MOVIE, libraryId = null, versions = listOf(uhd, hdVersion))
    private val similar = MediaItem("m2", "Ghost in the Shell", 1995, ItemType.MOVIE, libraryId = null)

    private val show = MediaItem("s1", "Cowboy Bebop", 1998, ItemType.SERIES, libraryId = null)
    private val special = MediaItem("e0", "Session XX", null, ItemType.EPISODE, libraryId = null, seasonNumber = 0, episodeNumber = 1)
    private val pilot = MediaItem("e1", "Asteroid Blues", null, ItemType.EPISODE, libraryId = null, seasonNumber = 1, episodeNumber = 1)

    private fun presenter(library: LibraryApi) = MovieDetailsPresenter(TestSession, FakeLibraryRepository(library), DefaultLoadingPhrases(), NoLinks, FakeCommonSenseRatings(), FakeCommonSenseSync()).apply { navKey = MovieDetails("m1") }

    @Test
    fun startLoadsTheMovieAndPicksDefaults() = runTest {
        val presenter = presenter(library())
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<SharedEvents>().receiveAsFlow(), RecordingNavigator()) }.test {
            var state = awaitItem()
            while (state.itemInfo == null) state = awaitItem()
            assertEquals("Akira", state.itemInfo!!.title)
            assertNull(state.loadingMessage)
            // First version; its default audio (Japanese) and its forced subtitles.
            assertEquals("v4k", state.playback[PlaybackSetting.Version]!!.selectedId)
            assertEquals("2", state.playback[PlaybackSetting.Audio]!!.selectedId)
            assertEquals("3", state.playback[PlaybackSetting.Subtitles]!!.selectedId)
            val similarShelf = state.shelves[DetailsShelf.MoreLikeThis] as ShelfContent.Titles
            assertEquals(listOf(similar), similarShelf.titles.map { it.mediaItem })
            // A trailer extra means the Trailer button shows.
            assertTrue(state.actions.buttons.any { it.label == "Trailer" })
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun pickingAVersionResetsItsTracks() = runTest {
        val presenter = presenter(library())
        val events = Channel<SharedEvents>(Channel.UNLIMITED)
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(events.receiveAsFlow(), RecordingNavigator()) }.test {
            var state = awaitItem()
            while (state.itemInfo == null) state = awaitItem()
            state.playback[PlaybackSetting.Version]!!.onSelect("v1080")
            while (state.playback[PlaybackSetting.Version]!!.selectedId != "v1080") state = awaitItem()
            assertEquals("1", state.playback[PlaybackSetting.Audio]!!.selectedId)
            assertNull(state.playback[PlaybackSetting.Subtitles]!!.selectedId)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun favouritesHideWhenTheServerHasNone() = runTest {
        val presenter = presenter(library(favorite = ApiResult.Error(ApiError.NotSupported("keep favourites"))))
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<SharedEvents>().receiveAsFlow(), RecordingNavigator()) }.test {
            var state = awaitItem()
            while (state.itemInfo == null) state = awaitItem()
            fun favouriteButton() = state.actions.buttons.firstOrNull { it.label == "Add to favourites" || it.label == "Favourite" }
            favouriteButton()!!.onClick()
            while (favouriteButton() != null) state = awaitItem()
            assertNull(state.actions.notice)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun aShowListsItsEpisodesAndPlaysTheFirst() = runTest {
        val presenter = presenter(library(item = show, episodes = listOf(special, pilot)))
        val navigator = RecordingNavigator()
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<SharedEvents>().receiveAsFlow(), navigator) }.test {
            var state = awaitItem()
            while (state.itemInfo == null) state = awaitItem()
            val episodes = state.shelves[DetailsShelf.Episodes] as ShelfContent.Stills
            assertEquals(listOf("Session XX", "Asteroid Blues"), episodes.stills.map { it.title })
            assertEquals("S1 · E1", episodes.stills[1].subtitle)
            // The first shelf; no chapters, Restart or Media info for a show.
            assertEquals(DetailsShelf.Episodes, state.shelves.keys.first())
            assertTrue(state.actions.buttons.none { it.label == "Restart" || it.label == "Media info" })
            // Play skips the special and starts the first episode.
            state.actions.buttons.first { it.label == "Play S1 · E1" }.onClick()
            while (navigator.calls.isEmpty()) awaitItem()
            val played = (navigator.calls.single() as RecordingNavigator.Call.Push).destination as Player
            assertEquals("e1", played.itemId)
            cancelAndIgnoreRemainingEvents()
        }
    }

    /** The movie's (or [item]'s) page answers; [favorite] is what setFavorite says. */
    private fun library(
        favorite: ApiResult<Unit> = ApiResult.Content(Unit),
        item: MediaItem = movie,
        episodes: List<MediaItem> = emptyList(),
    ) = FakeLibraryApi(
        details = ApiResult.Content(item),
        similar = ApiResult.Content(listOf(similar)),
        extras = ApiResult.Content(listOf(Extra("t", "Trailer", ExtraKind.TRAILER))),
        episodes = ApiResult.Content(episodes),
        setPlayed = ApiResult.Content(Unit),
        setFavorite = favorite,
    )
}

/** No other apps: every link fails to open. */
private object NoLinks : ExternalLinks {
    override fun open(url: String): Boolean = false
}
