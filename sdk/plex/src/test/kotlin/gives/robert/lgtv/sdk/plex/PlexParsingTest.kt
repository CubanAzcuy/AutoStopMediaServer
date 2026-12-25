package gives.robert.lgtv.sdk.plex

import gives.robert.lgtv.network.ApiJson
import gives.robert.lgtv.network.jsonApiClient
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.plex.http.IdentityContainer
import gives.robert.lgtv.sdk.plex.http.MetadataContainer
import gives.robert.lgtv.sdk.plex.http.PlexEnvelope
import gives.robert.lgtv.sdk.plex.http.PlexMetadata
import gives.robert.lgtv.sdk.plex.http.PlexResource
import gives.robert.lgtv.sdk.plex.http.createPlex
import gives.robert.lgtv.sdk.plex.http.readAllPages
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.decodeFromString
import okhttp3.OkHttpClient
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class PlexParsingTest {

    private val client = PlexClient(createPlex { httpClient = jsonApiClient(OkHttpClient()) })
    private val session = Session(baseUrl = "http://plex.example:32400", accessToken = "token-placeholder", user = null)

    @Test
    fun identityIsInsideTheEnvelope() {
        val identity = ApiJson.decodeFromString<PlexEnvelope<IdentityContainer>>(PlexSamples.IDENTITY).mediaContainer

        assertEquals("machine-placeholder", identity.machineIdentifier)
        assertEquals("1.41.0.1234-abcdef", identity.version)
    }

    @Test
    fun aMovieListingBecomesMovies() {
        val movies = items(PlexSamples.MOVIES)

        assertEquals(listOf("The Paper Lantern", "Élite Harbour"), movies.map { it.name })
        val first = movies.first()
        assertEquals(listOf("Drama"), first.genres)
        assertEquals(101, first.externalIds.tmdb)
        assertEquals("tt0000101", first.externalIds.imdb)
        assertNull(movies.last().externalIds.imdb)
        val version = first.versions.single()
        assertEquals("701", version.video?.id)
        assertEquals(8, version.video?.dolbyVision?.profile)
        assertEquals(false, version.video?.dolbyVision?.hasEnhancementLayer)
        assertTrue(version.audio.single().isDefault)
        assertTrue(version.subtitles.single().isForced)
        assertFalse(version.subtitles.single().isDefault)
        assertNull(movies.last().year)
    }

    @Test
    fun pictureUrlsCarryNoToken() {
        val first = items(PlexSamples.MOVIES).first()

        assertEquals("http://plex.example:32400/library/metadata/101/thumb/1", first.artwork.poster)
        assertEquals("https://images.example/ada.jpg", first.people.single().imageUrl)
    }

    @Test
    fun aShowsEpisodes() {
        val episodes = items(PlexSamples.EPISODES)

        assertEquals(listOf(1, 2), episodes.map { it.episodeNumber })
        assertEquals(listOf("200", "200"), episodes.map { it.seriesId })
        assertTrue(episodes.first().userData.played)
        assertEquals(61_000L, episodes.last().userData.resumePosition?.inWholeMilliseconds)
        assertEquals("http://plex.example:32400/library/metadata/201/thumb/1?width=320", episodes.first().artwork.thumb)
    }

    @Test
    fun aRowWithoutAnIdIsSkippedNotFatal() {
        val reply = """{"MediaContainer": {"Metadata": [{"type": "movie"}, {"ratingKey": "1", "type": "movie"}]}}"""

        assertEquals(listOf("1"), items(reply).map { it.id })
    }

    @Test
    fun resourcesAreABareList() {
        val resources = ApiJson.decodeFromString<List<PlexResource>>(PlexSamples.RESOURCES)

        assertEquals(listOf(true, false), resources.map { it.isServer })
        assertTrue(resources.first().owned)
        assertEquals(listOf(true, false), resources.first().connections?.map { it.local })
        assertEquals(listOf(false, true), resources.first().connections?.map { it.relay })
        assertNull(resources.last().connections)
    }

    @Test
    fun everyPageIsRead() = runBlocking {
        val all = (1..5).map { number -> PlexMetadata(ratingKey = number.toString()) }

        val read = readAllPages(pageSize = 2) { start -> MetadataContainer(all.drop(start).take(2), totalSize = all.size) }

        assertEquals(all, read)
    }

    @Test
    fun aListThatStopsShortFails() {
        assertThrows(Exception::class.java) {
            runBlocking {
                readAllPages(pageSize = 2) { start ->
                    MetadataContainer(if (start == 0) listOf(PlexMetadata(ratingKey = "1")) else emptyList(), totalSize = 3)
                }
            }
        }
    }

    @Test
    fun titlesSortIgnoringCaseAndAccents() {
        val reply = """{"MediaContainer": {"Metadata": [
            {"ratingKey": "1", "type": "movie", "title": "Zulu"},
            {"ratingKey": "2", "type": "movie", "title": "eXistenZ"},
            {"ratingKey": "3", "type": "movie", "title": "Élite"},
            {"ratingKey": "4", "type": "movie", "title": "Falcon"}]}}"""

        assertEquals(listOf("Élite", "eXistenZ", "Falcon", "Zulu"), items(reply).sortedByTitle().map { it.name })
    }

    private fun items(reply: String): List<MediaItem> {
        val container = ApiJson.decodeFromString<PlexEnvelope<MetadataContainer>>(reply).mediaContainer
        return with(client) { container.metadata.mapNotNull { metadata -> metadata.toMediaItem(session, libraryId = "1") } }
    }
}
