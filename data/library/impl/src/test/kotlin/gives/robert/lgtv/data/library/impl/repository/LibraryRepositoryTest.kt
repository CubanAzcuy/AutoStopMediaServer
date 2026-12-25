package gives.robert.lgtv.data.library.impl.repository

import kotlinx.coroutines.launch
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.CompletableDeferred
import gives.robert.lgtv.data.library.impl.clock.DefaultWatchClock
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.data.library.impl.rules.AgeRule
import gives.robert.lgtv.data.library.impl.rules.SavedCatalog
import gives.robert.lgtv.data.library.impl.rules.TimeRule
import gives.robert.lgtv.data.library.impl.watching.LocalWatching
import gives.robert.lgtv.data.library.impl.watching.ServerWatching
import gives.robert.lgtv.data.library.impl.watching.TraktStep
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.ExternalIds
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlayMethod
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.RemoteTrailer
import gives.robert.lgtv.sdk.api.library.ShelfKey
import gives.robert.lgtv.sdk.api.library.StreamFormat
import gives.robert.lgtv.sdk.api.library.UserData
import gives.robert.lgtv.sdk.api.onUnauthorized
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.sdk.session.SubProfile
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.CatalogItem
import gives.robert.lgtv.storage.api.CatalogKind
import gives.robert.lgtv.storage.api.LibraryOwner
import gives.robert.lgtv.testing.FakeAccountItemStore
import gives.robert.lgtv.testing.FakeCatalogStore
import gives.robert.lgtv.testing.FakeLibraryApi
import gives.robert.lgtv.testing.FakeSignInManager
import gives.robert.lgtv.testing.FakeTrakt
import gives.robert.lgtv.testing.TestSession
import gives.robert.lgtv.trakt.api.ScrobbleAction
import gives.robert.lgtv.trakt.api.TraktIds
import gives.robert.lgtv.trakt.api.TraktLink
import gives.robert.lgtv.trakt.api.TraktMedia
import gives.robert.lgtv.trakt.api.TraktWatched
import kotlin.time.Duration.Companion.minutes
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LibraryRepositoryTest {
    private val owner = LibraryOwner("http://den", "u1")
    private val rob = AccountKey("http://den", "u1")
    private val mia = AccountKey("http://den", "sub:mia")
    private val timedSam = SubAccountSession(
        TestSession as PrimaryAccountOwner,
        SubProfile("sub-1", "Sam", maxAge = 8, look = SubAccountLook.GRID, timed = true, allowance = 30.minutes),
    )

    private val untimedMia = SubAccountSession(
        TestSession as PrimaryAccountOwner,
        SubProfile("sub-2", "Mia", maxAge = null, look = SubAccountLook.GRID, timed = false, allowance = null),
    )

    private val dune = MediaItem("m1", "Dune", 2021, ItemType.MOVIE, libraryId = null)
    private val bluey = MediaItem("s1", "Bluey", 2018, ItemType.SERIES, libraryId = null, officialRating = "TV-Y")
    private val blueyEpisode = MediaItem("e1", "Magic Xylophone", 2018, ItemType.EPISODE, libraryId = null, seriesId = "s1")
    private val zootopia = MediaItem("m1", "Zootopia", 2016, ItemType.MOVIE, libraryId = null, officialRating = "PG")
    private val wanted = MediaItem("m2", "Wanted", 2008, ItemType.MOVIE, libraryId = null, officialRating = "R")
    private val homeVideo = MediaItem("m3", "Birthday", 2020, ItemType.MOVIE, libraryId = null)
    private val pg13ButGentle = MediaItem("m4", "Gentle", 2020, ItemType.MOVIE, libraryId = null, officialRating = "PG-13")

    // The parent's progress, as the server has it.
    private val parentsDune = MediaItem("m1", "Dune", 2021, ItemType.MOVIE, libraryId = null, userData = UserData(played = false, resumePosition = 90.minutes))
    private val stream = PlaybackStream(PlayMethod.DIRECT_PLAY, StreamFormat.FILE, "http://den/m1")

    private suspend fun ageCatalog() = FakeCatalogStore().apply {
        saveLibrary(
            owner,
            CatalogKind.MOVIE,
            listOf(catalogItem("s1", null), catalogItem("m4", "PG-13"), catalogItem("m1", "PG"), catalogItem("m2", "R")),
        )
        // m1 is rated PG, but Common Sense says 12, and that counts.
        saveCommonSense(
            owner.baseUrl,
            mapOf("s1" to review("s1", 4), "m4" to review("m4", 7), "m1" to review("m1", 12), "m2" to review("m2", 15)),
            notFound = emptyList(),
        )
        // Rated R, but set to 10 by hand, and that counts over both, and over the server's ceiling.
        setOwnAge(owner.baseUrl, "m2", 10)
    }

    private fun catalogItem(itemId: String, officialRating: String?) = CatalogItem(
        itemId, CatalogKind.MOVIE, title = itemId, sortName = itemId, year = null, overview = null, genres = emptyList(),
        officialRating = officialRating, posterUrl = null,
    )

    /** Bluey, and Wanted (rated R) with [ownAge] set by hand (null: none). */
    private suspend fun handSetCatalog(ownAge: Int?) = FakeCatalogStore().apply {
        saveLibrary(owner, CatalogKind.MOVIE, listOf(catalogItem("s1", "TV-Y"), catalogItem("m2", "R").copy(title = "Wanted", sortName = "Wanted")))
        setOwnAge(owner.baseUrl, "m2", ownAge)
    }

    private fun review(itemId: String, age: Int) = CommonSenseReview(
        url = "https://www.commonsensemedia.org/movie-reviews/$itemId", title = itemId, year = null, mediaType = null,
        ageRecommendation = age, officialRating = null, overallRating = null, parentsSay = null, kidsSay = null,
        verdict = null, contentAreas = emptyMap(),
    )

    private fun report(event: PlaybackEvent, minutes: Int) =
        PlaybackReport("m1", event, minutes.minutes, duration = 150.minutes, paused = false, stream = stream, versionId = null, audioId = null, subtitleId = null)

    /** The repository as [active] would get it; reports are sent at once. */
    private fun TestScope.repository(
        server: LibraryApi,
        active: AccountSession = TestSession,
        account: AccountKey = rob,
        maxAge: Int? = null,
        catalog: FakeCatalogStore = FakeCatalogStore(),
        items: FakeAccountItemStore = FakeAccountItemStore(),
        saveCatalog: Boolean = false,
        trakt: FakeTrakt = FakeTrakt(),
    ): DefaultLibraryRepository {
        val clock = DefaultWatchClock(active, FakeSignInManager(), backgroundScope)
        val saved = SavedCatalog(catalog, owner, backgroundScope, UnconfinedTestDispatcher(testScheduler))
        return DefaultLibraryRepository(
            server = server,
            age = AgeRule(saved, maxAge),
            time = TimeRule(clock, saved),
            watching = if (active is SubAccountSession) LocalWatching(items, account) else ServerWatching(server),
            trakt = TraktStep(trakt, account, server),
            clock = clock,
            outsideLinks = active !is SubAccountSession,
            items = items,
            account = account,
            catalogSaver = if (saveCatalog) CatalogSaver(catalog, owner) else null,
            sessionScope = CoroutineScope(SupervisorJob()),
            io = UnconfinedTestDispatcher(testScheduler),
        )
    }

    private fun <T> ApiResult<T>.value(): T = (this as ApiResult.Content).value
    private fun ApiResult<List<MediaItem>>.names() = value().map { title -> title.name }

    // ── Age ────────────────────────────────────────────────────────────────────────────────────

    @Test
    fun onlyTitlesUpToTheAgeAndNeverUnratedOnes() = runTest {
        val server = FakeLibraryApi(all = ApiResult.Content(listOf(bluey, zootopia, wanted, homeVideo, pg13ButGentle)))
        val library = repository(server, maxAge = 10, catalog = ageCatalog())
        // Zootopia: PG (10) but Common Sense says 12. Wanted: R, but set to 10 by hand. Gentle: PG-13, Common Sense 7.
        assertEquals(listOf("Bluey", "Wanted", "Gentle"), library.fetchAll(LibraryType.MOVIES).names())
    }

    @Test
    fun anAgeSetByHandWinsOverTheServersCeiling() = runTest {
        // The server, asked for up to PG-13, leaves the R film out of its lists and search.
        val server = FakeLibraryApi(
            all = ApiResult.Content(listOf(bluey, zootopia)),
            search = ApiResult.Content(emptyList()),
            details = ApiResult.Content(wanted),
        )
        val library = repository(server, maxAge = 10, catalog = handSetCatalog(ownAge = 10))

        assertEquals(listOf("Bluey", "Wanted", "Zootopia"), library.fetchAll(LibraryType.MOVIES).names())
        assertEquals(listOf("Wanted"), library.search("want").names())
        assertEquals(emptyList<String>(), library.search("bluey").names())
        assertTrue(library.details("m2") is ApiResult.Content)
    }

    @Test
    fun anAgeSetByHandAboveTheLimitOrOnlyCommonSensesStaysHidden() = runTest {
        for (ownAge in listOf(11, null)) {
            val server = FakeLibraryApi(
                all = ApiResult.Content(emptyList()),
                search = ApiResult.Content(emptyList()),
                details = ApiResult.Content(wanted),
            )
            // Common Sense says 4: that doesn't count over the ceiling.
            val catalog = handSetCatalog(ownAge).apply { saveCommonSense(owner.baseUrl, mapOf("m2" to review("m2", 4)), emptyList()) }
            val library = repository(server, maxAge = 10, catalog = catalog)

            assertEquals(emptyList<String>(), library.fetchAll(LibraryType.MOVIES).names())
            assertEquals(emptyList<String>(), library.search("m2").names())
            assertEquals(emptyList<String>(), server.detailsAsked)
            assertTrue(library.details("m2") is ApiResult.Error)
        }
    }

    @Test
    fun nothingExtraIsAskedForWhenNoAgeIsSetByHand() = runTest {
        val server = FakeLibraryApi(all = ApiResult.Content(listOf(bluey)), search = ApiResult.Content(listOf(bluey)))
        val library = repository(server, maxAge = 10, catalog = handSetCatalog(ownAge = null))

        library.fetchAll(LibraryType.MOVIES)
        library.search("m2")

        assertEquals(emptyList<String>(), server.detailsAsked)
    }

    @Test
    fun anAgeSetAfterTheFirstReadIsSeen() = runTest {
        val catalog = ageCatalog()
        val server = FakeLibraryApi(all = ApiResult.Content(listOf(zootopia)))
        catalog.setOwnAge(owner.baseUrl, "m2", null)
        val library = repository(server, maxAge = 10, catalog = catalog)
        assertEquals(emptyList<String>(), library.fetchAll(LibraryType.MOVIES).names())

        catalog.setOwnAge(owner.baseUrl, "m1", 8)
        runCurrent()

        assertEquals(listOf("Zootopia"), library.fetchAll(LibraryType.MOVIES).names())
    }

    @Test
    fun noAgeLimitKeepsEverything() = runTest {
        val server = FakeLibraryApi(all = ApiResult.Content(listOf(bluey, zootopia, homeVideo)))
        assertEquals(listOf("Bluey", "Zootopia", "Birthday"), repository(server, catalog = ageCatalog()).fetchAll(LibraryType.MOVIES).names())
    }

    @Test
    fun anEpisodeWithoutARatingTakesItsShows() = runTest {
        val server = FakeLibraryApi(randomEpisodes = ApiResult.Content(listOf(blueyEpisode)))
        assertEquals(listOf("Magic Xylophone"), repository(server, maxAge = 4, catalog = ageCatalog()).randomEpisodes(12).names())
        assertEquals(emptyList<String>(), repository(server, maxAge = 3, catalog = ageCatalog()).randomEpisodes(12).names())
    }

    @Test
    fun aTitleOverTheAgeCantBeOpened() = runTest {
        val server = FakeLibraryApi(details = ApiResult.Content(zootopia))
        assertTrue(repository(server, maxAge = 10, catalog = ageCatalog()).details("m1") is ApiResult.Error)
    }

    // ── Time ───────────────────────────────────────────────────────────────────────────────────

    @Test
    fun aTimedAccountOnlySeesWhatFits() = runTest {
        val short = MediaItem("e1", "Short", 2020, ItemType.EPISODE, libraryId = null, runtime = 22.minutes)
        val long = MediaItem("m1", "Long", 2020, ItemType.MOVIE, libraryId = null, runtime = 95.minutes)
        val unknown = MediaItem("m2", "No length", 2020, ItemType.MOVIE, libraryId = null)
        val show = MediaItem("s1", "A show", 2020, ItemType.SERIES, libraryId = null)
        val server = FakeLibraryApi(all = ApiResult.Content(listOf(short, long, unknown, show)))
        assertEquals(listOf("Short", "A show"), repository(server, active = timedSam, account = mia).fetchAll(LibraryType.MOVIES).names())
    }

    @Test
    fun theNextEpisodeHasToFitTheTimeLeft() = runTest {
        val long = blueyEpisode.copy(runtime = 45.minutes)
        val short = blueyEpisode.copy(runtime = 22.minutes)

        val tooLong = repository(FakeLibraryApi(nextEpisode = ApiResult.Content(long)), active = timedSam, account = mia)
        val fits = repository(FakeLibraryApi(nextEpisode = ApiResult.Content(short)), active = timedSam, account = mia)

        assertNull(tooLong.nextEpisode("e0").value())
        assertEquals("e1", fits.nextEpisode("e0").value()?.id)
    }

    @Test
    fun thePreviousEpisodeHasToBeWithinTheAgeButNeedNotFit() = runTest {
        val long = blueyEpisode.copy(runtime = 45.minutes, officialRating = "TV-Y")
        val adult = blueyEpisode.copy(officialRating = "TV-MA")

        val timed = repository(FakeLibraryApi(previousEpisode = ApiResult.Content(long)), active = timedSam, account = mia)
        val tooOld = repository(FakeLibraryApi(previousEpisode = ApiResult.Content(adult)), maxAge = 7)
        val young = repository(FakeLibraryApi(previousEpisode = ApiResult.Content(long)), maxAge = 7)

        assertEquals("e1", timed.previousEpisode("e2").value()?.id)
        assertNull(tooOld.previousEpisode("e2").value())
        assertEquals("e1", young.previousEpisode("e2").value()?.id)
    }

    // ── Links out of the app ───────────────────────────────────────────────────────────────────

    @Test
    fun onlyTheOwnerGetsRemoteTrailers() = runTest {
        val withTrailer = dune.copy(remoteTrailers = listOf(RemoteTrailer(name = "Trailer", url = "https://youtube.com/watch")))
        val server = FakeLibraryApi(details = ApiResult.Content(withTrailer), all = ApiResult.Content(listOf(withTrailer)))

        assertEquals(1, repository(server).details("m1").value().remoteTrailers.size)
        val sub = repository(server, active = untimedMia, account = mia)
        assertTrue(sub.details("m1").value().remoteTrailers.isEmpty())
        assertTrue(sub.fetchAll(LibraryType.MOVIES).value().single().remoteTrailers.isEmpty())
    }

    // ── Favourites ─────────────────────────────────────────────────────────────────────────────

    @Test
    fun favouritesBelongToTheAccount() = runTest {
        val items = FakeAccountItemStore()
        val server = FakeLibraryApi(details = ApiResult.Content(dune))
        val asRob = repository(server, account = rob, items = items)
        val asMia = repository(server, account = mia, items = items)

        asRob.setFavorite("m1", favorite = true)

        assertTrue(asRob.details("m1").value().userData.isFavorite)
        assertFalse(asMia.details("m1").value().userData.isFavorite)
        assertEquals(listOf("Dune"), asRob.favorites().names())
        assertEquals(emptyList<String>(), asMia.favorites().names())
    }

    // ── A sub account's own watching ───────────────────────────────────────────────────────────

    @Test
    fun theParentsProgressIsntTheSubAccounts() = runTest {
        val server = FakeLibraryApi(details = ApiResult.Content(parentsDune), home = ApiResult.Content(mapOf(ShelfKey.CONTINUE_WATCHING to listOf(parentsDune))))
        val library = repository(server, active = untimedMia, account = mia)

        assertNull(library.details("m1").value().userData.resumePosition)
        assertTrue("nothing started: no Continue watching", library.fetchHome().value().isEmpty())
    }

    @Test
    fun itsOwnWatchingStaysOnTheTv() = runTest {
        val server = FakeLibraryApi(details = ApiResult.Content(parentsDune), home = ApiResult.Content(emptyMap()))
        val library = repository(server, active = untimedMia, account = mia)

        library.reportPlayback(report(PlaybackEvent.PROGRESS, minutes = 20))
        assertEquals(emptyList<PlaybackReport>(), server.reports)
        assertEquals(20.minutes, library.fetchHome().value().getValue(ShelfKey.CONTINUE_WATCHING).single().userData.resumePosition)

        library.reportPlayback(report(PlaybackEvent.STOPPED, minutes = 140))
        val watched = library.details("m1").value()
        assertTrue(watched.userData.played)
        assertNull(watched.userData.resumePosition)
        assertFalse(library.fetchHome().value().containsKey(ShelfKey.CONTINUE_WATCHING))
    }

    @Test
    fun theOwnersReportsGoToTheServer() = runTest {
        val server = FakeLibraryApi(reportPlayback = ApiResult.Content(Unit))
        repository(server).reportPlayback(report(PlaybackEvent.PROGRESS, minutes = 20))
        assertEquals(1, server.reports.size)
    }

    // ── The owner's lists, saved ───────────────────────────────────────────────────────────────

    @Test
    fun theOwnersListsAreSavedForCommonSense() = runTest {
        val catalog = FakeCatalogStore()
        val server = FakeLibraryApi(all = ApiResult.Content(listOf(dune)))
        repository(server, catalog = catalog, saveCatalog = true).fetchAll(LibraryType.MOVIES)
        assertEquals(listOf("Dune"), catalog.libraries.values.flatten().map { saved -> saved.title })
    }

    // ── Trakt ──────────────────────────────────────────────────────────────────────────────────

    private val matrix = MediaItem("m9", "The Matrix", 1999, ItemType.MOVIE, libraryId = null, runtime = 136.minutes, externalIds = ExternalIds(tmdb = 603))
    private val pilot = MediaItem("e9", "Pilot", 2011, ItemType.EPISODE, libraryId = null, seriesId = "s9", seasonNumber = 1, episodeNumber = 1)
    private val thrones = MediaItem("s9", "Thrones", 2011, ItemType.SERIES, libraryId = null, externalIds = ExternalIds(tvdb = 121361))

    @Test
    fun watchedOnTraktShowsAsWatched() = runTest {
        val trakt = FakeTrakt().apply {
            watchedBy[rob] = TraktWatched(
                movies = listOf(TraktIds(tmdb = 603)),
                episodes = listOf(TraktMedia.Episode(TraktIds(tvdb = 121361), season = 1, number = 1)),
            )
        }
        val server = FakeLibraryApi(all = ApiResult.Content(listOf(matrix, dune, pilot)), details = ApiResult.Content(thrones))
        val titles = repository(server, trakt = trakt).fetchAll(LibraryType.MOVIES).value()
        assertEquals(listOf(true, false, true), titles.map { title -> title.userData.played })
    }

    @Test
    fun playingScrobblesOnlyWhenItChanges() = runTest {
        val trakt = FakeTrakt().apply { links.value = mapOf(rob to TraktLink.Linked("rob")) }
        val server = FakeLibraryApi(details = ApiResult.Content(matrix), reportPlayback = ApiResult.Content(Unit))
        val library = repository(server, trakt = trakt)
        fun at(event: PlaybackEvent, minutes: Int, paused: Boolean = false) =
            PlaybackReport("m9", event, minutes.minutes, duration = 136.minutes, paused = paused, stream = stream, versionId = null, audioId = null, subtitleId = null)

        library.reportPlayback(at(PlaybackEvent.STARTED, 0))
        library.reportPlayback(at(PlaybackEvent.PROGRESS, 10))
        library.reportPlayback(at(PlaybackEvent.PROGRESS, 20, paused = true))
        library.reportPlayback(at(PlaybackEvent.PROGRESS, 20, paused = true))
        library.reportPlayback(at(PlaybackEvent.STOPPED, 130))

        assertEquals(listOf(ScrobbleAction.START, ScrobbleAction.PAUSE, ScrobbleAction.STOP), trakt.scrobbles.map { (action, _, _) -> action })
        assertEquals(TraktMedia.Movie(TraktIds(tmdb = 603)), trakt.scrobbles.first().second)
    }

    @Test
    fun markingWatchedGoesToTrakt() = runTest {
        val trakt = FakeTrakt().apply { links.value = mapOf(rob to TraktLink.Linked("rob")) }
        val server = FakeLibraryApi(details = ApiResult.Content(matrix), setPlayed = ApiResult.Content(Unit))
        repository(server, trakt = trakt).setPlayed("m9", played = true)
        assertEquals(listOf(TraktMedia.Movie(TraktIds(tmdb = 603)) to true), trakt.marked)
    }

    // ── Saves outlive the screen ───────────────────────────────────────────────────────────────

    @Test
    fun aMarkFinishesAfterItsScreenIsGone() = runTest {
        val trakt = FakeTrakt().apply { links.value = mapOf(rob to TraktLink.Linked("rob")) }
        val answers = CompletableDeferred<Unit>()
        val fake = FakeLibraryApi(details = ApiResult.Content(matrix), setPlayed = ApiResult.Content(Unit))
        val slow = object : LibraryApi by fake {
            override suspend fun setPlayed(itemId: String, played: Boolean): ApiResult<Unit> {
                answers.await()
                return fake.setPlayed(itemId, played)
            }
        }
        val library = repository(slow, trakt = trakt)
        val screen = backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) { library.setPlayed("m9", played = true) }

        screen.cancelAndJoin()
        answers.complete(Unit)
        // Saves run in order, so this one is after it.
        library.setFavorite("m9", favorite = true)
        assertEquals(listOf(TraktMedia.Movie(TraktIds(tmdb = 603)) to true), trakt.marked)
    }

    @Test
    fun onlyA401CallsOnUnauthorized() = runTest {
        var rejected = 0
        ApiResult.Error(ApiError.Unauthorized).onUnauthorized { rejected++ }
        ApiResult.Error(ApiError.Timeout(null)).onUnauthorized { rejected++ }
        ApiResult.Content(Unit).onUnauthorized { rejected++ }

        assertEquals(1, rejected)
    }
}
