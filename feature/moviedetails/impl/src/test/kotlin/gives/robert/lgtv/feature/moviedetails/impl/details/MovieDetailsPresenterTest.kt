package gives.robert.lgtv.feature.moviedetails.impl.details

import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.navigation.ExternalLinks
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Push
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.AudioTrack
import gives.robert.lgtv.sdk.api.library.Chapter
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.ExtraKind
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.sdk.api.library.SubtitleTrack
import gives.robert.lgtv.sdk.api.library.UserData
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.sdk.session.SubProfile
import gives.robert.lgtv.testing.FakeCommonSenseRatings
import gives.robert.lgtv.testing.FakeCommonSenseSync
import gives.robert.lgtv.testing.FakeLibraryApi
import gives.robert.lgtv.testing.FakeLibraryRepository
import gives.robert.lgtv.testing.FakeWatchClock
import gives.robert.lgtv.testing.TestEntry
import gives.robert.lgtv.testing.TestSession
import gives.robert.lgtv.testing.runPresenter
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import gives.robert.lgtv.ui.playback.PlaybackSetting
import kotlin.time.Duration.Companion.minutes
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class MovieDetailsPresenterTest {

    // Effects run on Dispatchers.Main; unit tests have no Android main thread.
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

    private val details = MovieDetails("m1")

    /** The movie, stopped at 50 of its 100 minutes, with a chapter before there and one near the end. */
    private val partWay = movie.copy(
        runtime = 100.minutes,
        userData = UserData(resumePosition = 50.minutes),
        chapters = listOf(Chapter(10.minutes, "Start"), Chapter(97.minutes, "End")),
    )

    private fun presenter(
        api: LibraryApi,
        repository: LibraryRepository = FakeLibraryRepository(api),
        active: AccountSession = TestSession,
        clock: WatchClock = FakeWatchClock(),
    ) = MovieDetailsPresenter(active, repository, LoadDetails(repository), DefaultLoadingPhrases(), NoLinks, FakeCommonSenseRatings(), FakeCommonSenseSync(), clock)

    @Test
    fun startLoadsTheMovieAndPicksDefaults() = runTest {
        val state = runPresenter(presenter(library()), RecordingNavigator(), key = details).state
        assertEquals("Akira", state.itemInfo!!.title)
        assertNull(state.loadingMessage)
        // First version; its default audio (Japanese) and its forced subtitles.
        assertEquals("v4k", state.playback[PlaybackSetting.Version]!!.selectedId)
        assertEquals("2", state.playback[PlaybackSetting.Audio]!!.selectedId)
        assertEquals("3", state.playback[PlaybackSetting.Subtitles]!!.selectedId)
        assertEquals(ShelfContent.Titles(listOf(similar)), state.shelves[DetailsShelf.MoreLikeThis])
        // A trailer extra means the Trailer button shows.
        assertTrue(state.actions.buttons.any { it.label == "Trailer" })
    }

    @Test
    fun pickingAVersionResetsItsTracksAndIsRemembered() = runTest {
        val repository = FakeLibraryRepository(library())
        val navigator = RecordingNavigator()
        val running = runPresenter(presenter(library(), repository), navigator, key = details)
        running.send(MovieDetailsEvent.OptionPicked(PlaybackSetting.Version, "v1080"))
        assertEquals("1", running.state.playback[PlaybackSetting.Audio]!!.selectedId)
        assertNull(running.state.playback[PlaybackSetting.Subtitles]!!.selectedId)
        assertEquals("v1080", repository.choices["m1"]?.versionId)

        running.send(MovieDetailsEvent.ButtonClicked(DetailsAction.Play))
        assertEquals(listOf(Push(Player("m1", "v1080", "1", null, startMs = 0, fromDetails = true))), navigator.calls)
    }

    @Test
    fun favouritesHideWhenTheServerHasNone() = runTest {
        val running = runPresenter(presenter(library(favorite = ApiResult.Error(ApiError.NotSupported("keep favourites")))), RecordingNavigator(), key = details)
        assertTrue(running.state.actions.buttons.any { it.action == DetailsAction.Favorite })
        running.send(MovieDetailsEvent.ButtonClicked(DetailsAction.Favorite))
        assertTrue(running.state.actions.buttons.none { it.action == DetailsAction.Favorite })
        assertNull(running.state.actions.notice)
    }

    @Test
    fun aRefusedWatchedMarkGoesBackAndSaysSo() = runTest {
        val running = runPresenter(presenter(library(played = ApiResult.Error(ApiError.Unreachable("http://den")))), RecordingNavigator(), key = details)
        running.send(MovieDetailsEvent.ButtonClicked(DetailsAction.Watched))
        assertEquals("Mark watched", running.state.actions.buttons.first { it.action == DetailsAction.Watched }.label)
        assertEquals("Couldn't mark as watched", running.state.actions.notice)
    }

    @Test
    fun aShowListsItsEpisodesAndPlaysTheFirst() = runTest {
        val navigator = RecordingNavigator()
        val running = runPresenter(presenter(library(item = show, episodes = listOf(special, pilot))), navigator, key = MovieDetails("s1"))
        val state = running.state
        val episodes = state.shelves[DetailsShelf.Episodes] as ShelfContent.Stills
        assertEquals(listOf("Session XX", "Asteroid Blues"), episodes.stills.map { it.title })
        assertEquals("S1 · E1", episodes.stills[1].subtitle)
        // The first shelf; no chapters, Restart or Media info for a show.
        assertEquals(DetailsShelf.Episodes, state.shelves.keys.first())
        assertTrue(state.actions.buttons.none { it.label == "Restart" || it.label == "Media info" })
        // Play skips the special and starts the first episode; OK on a card plays that one.
        assertEquals("Play S1 · E1", state.actions.buttons.first().label)
        running.send(MovieDetailsEvent.ButtonClicked(DetailsAction.Play))
        running.send(MovieDetailsEvent.CardClicked(DetailsShelf.Episodes, index = 0, id = "e0"))
        assertEquals(listOf("e1", "e0"), navigator.calls.map { ((it as Push).destination as Player).itemId })
    }

    @Test
    fun comingBackKeepsThePageAndRefreshesWhereItStopped() = runTest {
        val repository = FakeLibraryRepository(library())
        val entry = TestEntry()
        val running = runPresenter(presenter(library(), repository), RecordingNavigator(), key = details, entry = entry)
        running.send(MovieDetailsEvent.OverviewClicked)
        assertEquals(DetailsSheet.Overview, running.state.sheet)

        // The player, over it, watched the first half hour.
        entry.cover()
        repository.library = library(item = movie.copy(userData = UserData(resumePosition = 30.minutes)))
        entry.show()
        runCurrent()
        assertEquals("Resume from 30:00", running.state.actions.buttons.first().label)
        assertEquals(DetailsSheet.Overview, running.state.sheet)
    }

    @Test
    fun withoutAReviewTheBadgeLinksItsPageByHand() = runTest {
        val running = runPresenter(presenter(library()), RecordingNavigator(), key = details)
        running.send(MovieDetailsEvent.CommonSenseClicked)
        assertTrue((running.state.sheet as DetailsSheet.LinkPage).address.contains("akira"))
        running.send(MovieDetailsEvent.LinkAddressChanged("nope"))
        running.send(MovieDetailsEvent.LinkLookUpClicked)
        assertTrue((running.state.sheet as DetailsSheet.LinkPage).notice!!.startsWith("That isn't"))
        running.send(MovieDetailsEvent.SheetClosed)
        assertNull(running.state.sheet)
    }

    @Test
    fun whatDoesntFitTheTimeLeftSaysSoAndDoesntPlay() = runTest {
        val navigator = RecordingNavigator()
        val long = movie.copy(runtime = 96.minutes)
        val running = runPresenter(presenter(library(item = long), clock = FakeWatchClock(left = 30.minutes)), navigator, key = details)

        running.send(MovieDetailsEvent.ButtonClicked(DetailsAction.Play))

        assertEquals("Needs 96 min, only 30 min left", running.state.actions.notice)
        assertEquals(emptyList<RecordingNavigator.Call>(), navigator.calls)
    }

    @Test
    fun startingOverIsRefusedWhenLowOnTimeOrOutOfIt() = runTest {
        val navigator = RecordingNavigator()
        val clock = FakeWatchClock(left = 4.minutes)
        val running = runPresenter(presenter(library(item = partWay), clock = clock), navigator, key = details)

        running.send(MovieDetailsEvent.ButtonClicked(DetailsAction.Restart))
        assertEquals("Rewind is off: less than 5 minutes left", running.state.actions.notice)

        clock.session.value = WatchSession.Ended(EndReason.NO_TIME_LEFT)
        runCurrent()
        running.send(MovieDetailsEvent.ButtonClicked(DetailsAction.Restart))
        assertEquals("Rewind is off: time's up", running.state.actions.notice)
        assertEquals(emptyList<RecordingNavigator.Call>(), navigator.calls)
    }

    @Test
    fun startingOverPlaysWithPlentyOfTimeAndWithoutALimit() = runTest {
        for (clock in listOf(FakeWatchClock(left = 180.minutes), FakeWatchClock())) {
            val navigator = RecordingNavigator()
            val running = runPresenter(presenter(library(item = partWay), clock = clock), navigator, key = details)

            running.send(MovieDetailsEvent.ButtonClicked(DetailsAction.Restart))

            assertNull(running.state.actions.notice)
            assertEquals(1, navigator.calls.size)
        }
    }

    @Test
    fun lowOnTimeAChapterBeforeTheResumePointIsRefusedAndALaterOnePlays() = runTest {
        val navigator = RecordingNavigator()
        val running = runPresenter(presenter(library(item = partWay), clock = FakeWatchClock(left = 4.minutes)), navigator, key = details)

        running.send(MovieDetailsEvent.CardClicked(DetailsShelf.Chapters, index = 0, id = "chapter-0"))
        assertEquals("Rewind is off: less than 5 minutes left", running.state.actions.notice)
        assertEquals(emptyList<RecordingNavigator.Call>(), navigator.calls)
        running.send(MovieDetailsEvent.CardClicked(DetailsShelf.Chapters, index = 1, id = "chapter-1"))

        assertNull(running.state.actions.notice)
        assertEquals(1, navigator.calls.size)
    }

    @Test
    fun timeUpShowsHereToo() = runTest {
        val clock = FakeWatchClock(left = 30.minutes)
        val running = runPresenter(presenter(library(), clock = clock), RecordingNavigator(), key = details)
        clock.session.value = WatchSession.Ended(EndReason.NO_TIME_LEFT)
        runCurrent()
        assertEquals(EndReason.NO_TIME_LEFT, running.state.timeUp)
    }

    @Test
    fun aSubAccountCantLinkAReview() = runTest {
        val sub = SubAccountSession(TestSession as PrimaryAccountOwner, SubProfile("sub-1", "Sam", maxAge = null, look = SubAccountLook.FULL))
        val running = runPresenter(presenter(library(), active = sub), RecordingNavigator(), key = details)

        running.send(MovieDetailsEvent.CommonSenseClicked)

        assertNull(running.state.sheet)
        assertTrue(!running.state.canLinkReview)
    }

    /** The movie's (or [item]'s) page answers; [favorite] is what setFavorite says. */
    private fun library(
        favorite: ApiResult<Unit> = ApiResult.Content(Unit),
        played: ApiResult<Unit> = ApiResult.Content(Unit),
        item: MediaItem = movie,
        episodes: List<MediaItem> = emptyList(),
    ) = FakeLibraryApi(
        details = ApiResult.Content(item),
        similar = ApiResult.Content(listOf(similar)),
        extras = ApiResult.Content(listOf(Extra("t", "Trailer", ExtraKind.TRAILER))),
        episodes = ApiResult.Content(episodes),
        setPlayed = played,
        setFavorite = favorite,
    )
}

/** No other apps: every link fails to open. */
private object NoLinks : ExternalLinks {
    override fun open(url: String): Boolean = false
}
