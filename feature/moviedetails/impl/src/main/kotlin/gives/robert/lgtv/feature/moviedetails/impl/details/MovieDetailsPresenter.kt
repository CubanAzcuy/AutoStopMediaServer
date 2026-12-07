package gives.robert.lgtv.feature.moviedetails.impl.details

import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.choiceOf
import gives.robert.lgtv.data.library.api.defaultAudio
import gives.robert.lgtv.data.library.api.defaultSubtitle
import gives.robert.lgtv.data.library.api.picksFor
import android.util.Log
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.commonsense.api.CommonSenseRatings
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.commonsense.api.CommonSenseSync
import gives.robert.lgtv.commonsense.api.commonSenseReviewUrl
import gives.robert.lgtv.commonsense.api.isCommonSenseReviewUrl
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.navigation.ExternalLinks
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.AudioTrack
import gives.robert.lgtv.sdk.api.library.Chapter
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.ExtraKind
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.sdk.api.library.Person
import gives.robert.lgtv.sdk.api.library.PersonKind
import gives.robert.lgtv.sdk.api.library.SubtitleTrack
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.R
import gives.robert.lgtv.ui.boardAccent
import gives.robert.lgtv.ui.format.clock
import gives.robert.lgtv.ui.format.hoursAndMinutes
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.playback.playbackChoicesOf
import gives.robert.lgtv.ui.shelf.CardFacts
import gives.robert.lgtv.ui.shelf.FactsStyle
import gives.robert.lgtv.ui.shelf.InteractiveMediaItem
import gives.robert.lgtv.ui.shelf.PersonCardItem
import gives.robert.lgtv.ui.shelf.StillCardItem
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlin.time.Duration

/**
 * A movie's or a show's details page: loads the item (with its versions, people and chapters),
 * its extras and similar titles together (and a show's episodes), keeps which version / audio /
 * subtitles are picked, and runs the buttons. Play opens the player (a show: its first episode);
 * Trailer and extras play in the player, a YouTube trailer opens in the YouTube app.
 */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(MovieDetailsPresenter::class)
@Inject
class MovieDetailsPresenter(
    /** Who's signed in, where. */
    private val active: AccountSession,
    /** The account's picks per title (version, audio, subtitles), remembered on this TV. */
    private val library: LibraryRepository,
    private val phrases: LoadingPhrases,
    private val links: ExternalLinks,
    private val commonSense: CommonSenseRatings,
    private val sync: CommonSenseSync,
) :
    StatefulPresenter<SharedEvents, MovieDetailsState, MovieDetailsPresenter.Internal>(Internal()) {

    companion object {
        /** At most this many cast and crew (Jellyfin lists everyone). */
        private const val MAX_PEOPLE = 30

        private const val TAG = "MovieDetailsPresenter"
    }

    /**
     * What the page tracks. [versionId] / [audioId] / [subtitleId] are the picks (null subtitle =
     * off); they start from the server's defaults once [item] loads. [favoritesSupported] turns
     * false if the server says it has none (Plex).
     */
    data class Internal(
        val loading: Boolean = true,
        val error: String? = null,
        val item: MediaItem? = null,
        val extras: List<Extra> = emptyList(),
        val similar: List<MediaItem> = emptyList(),
        /** A show's episodes, season by season; empty for a movie. */
        val episodes: List<MediaItem> = emptyList(),
        val versionId: String? = null,
        val audioId: String? = null,
        val subtitleId: String? = null,
        val mediaInfoOpen: Boolean = false,
        val overviewOpen: Boolean = false,
        val commonSense: CommonSenseReview? = null,
        /** The age set by hand for the title; it shows in place of Common Sense's. */
        val ownAge: Int? = null,
        val commonSenseOpen: Boolean = false,
        /** The address being typed to link its page by hand (null: not started, use the guess). */
        val linkAddress: String? = null,
        val linkNotice: String? = null,
        /** Made once per load (each card's click is made then), not on every state. */
        val shelves: DetailsShelves = emptyMap(),
        val favoritesSupported: Boolean = true,
        val notice: String? = null,
    )

    // Callbacks the state carries, made once so every state holds the same instances.
    private val onPlay: () -> Unit = { sink(MovieDetailsEvent.Play(fromStart = false)) }
    private val onRestart: () -> Unit = { sink(MovieDetailsEvent.Play(fromStart = true)) }
    private val onVersionId: (String?) -> Unit = { id -> id?.let { sink(MovieDetailsEvent.VersionSelected(it)) } }
    private val onAudioId: (String?) -> Unit = { id -> id?.let { sink(MovieDetailsEvent.AudioSelected(it)) } }
    private val onSubtitleId: (String?) -> Unit = { sink(MovieDetailsEvent.SubtitleSelected(it)) }
    private val onTrailer: () -> Unit = { sink(MovieDetailsEvent.TrailerClicked) }
    private val onToggleWatched: () -> Unit = { sink(MovieDetailsEvent.WatchedToggled) }
    private val onToggleFavorite: () -> Unit = { sink(MovieDetailsEvent.FavoriteToggled) }
    private val onMediaInfo: () -> Unit = { sink(MovieDetailsEvent.MediaInfoShown(open = true)) }
    private val onCloseMediaInfo: () -> Unit = { sink(MovieDetailsEvent.MediaInfoShown(open = false)) }
    private val onPersonClick: (Person) -> Unit = { sink(MovieDetailsEvent.PersonClicked(it)) }
    private val onChapterClick: (Chapter) -> Unit = { sink(MovieDetailsEvent.ChapterClicked(it)) }
    private val onExtraClick: (Extra) -> Unit = { sink(MovieDetailsEvent.ExtraClicked(it)) }
    private val onEpisodeClick: (MediaItem) -> Unit = { sink(MovieDetailsEvent.EpisodeClicked(it)) }
    private val onMoreLikeThisClick: (MediaItem) -> Unit = { sink(SharedEvents.MediaSelected(it)) }
    private val onShowOverview: () -> Unit = { sink(MovieDetailsEvent.OverviewShown(open = true)) }
    private val onCloseOverview: () -> Unit = { sink(MovieDetailsEvent.OverviewShown(open = false)) }
    private val onCommonSense: () -> Unit = { sink(MovieDetailsEvent.CommonSenseShown(open = true)) }
    private val onCloseCommonSense: () -> Unit = { sink(MovieDetailsEvent.CommonSenseShown(open = false)) }
    private val onLinkAddressChange: (String) -> Unit = { address -> sink(MovieDetailsEvent.LinkAddressChanged(address)) }
    private val onLinkLookUp: () -> Unit = { sink(MovieDetailsEvent.LinkLookUpClicked) }

    // ── Start ──────────────────────────────────────────────────────────────────────────────────────

    /** Background work, by key. */
    private enum class Work { Load, Refresh, Watched, Favorite, CommonSense, OwnAge }

    override suspend fun PresenterScope<Internal>.onStart() {
        val itemId = key<MovieDetails>().itemId
        // First time only: coming back (from a player, a similar title…) keeps what it loaded.
        launchOnce(Work.Load) { load(itemId) }
        // From the database; shows up mid-visit if a background sync rates it.
        launchOnce(Work.CommonSense) {
            commonSense.review(itemId).collect { review -> updateInternal { copy(commonSense = review) } }
        }
        launchOnce(Work.OwnAge) {
            commonSense.ownAge(itemId).collect { age -> updateInternal { copy(ownAge = age) } }
        }
        // Coming back: the player may have moved the resume point, or finished it.
        if (internalState.item != null) launch(Work.Refresh) { refreshUserData(itemId) }
    }

    // ── Self mutations ─────────────────────────────────────────────────────────────────────────────

    /**
     * The user's state for the item again (resume point, watched, favourite), and a show's
     * episodes (one may have been watched); the rest is kept.
     */
    private suspend fun PresenterScope<Internal>.refreshUserData(itemId: String) {
        val fresh = (library.details(itemId) as? ApiResult.Content)?.value ?: return
        val episodes = if (fresh.type == ItemType.SERIES) episodesOf(itemId) else emptyList()
        updateInternal {
            val item = item?.copy(userData = fresh.userData) ?: return@updateInternal this
            copy(item = item, episodes = episodes, shelves = shelvesOf(item, extras, similar, episodes))
        }
    }

    /**
     * The item, its extras and similar titles, all at once (then a show's episodes). Only the
     * item itself is needed: if the others fail, those shelves are just empty.
     */
    private suspend fun PresenterScope<Internal>.load(itemId: String) = coroutineScope {
        val details = async { library.details(itemId) }
        val extras = async { library.extras(itemId) }
        val similar = async { library.similar(itemId) }
        when (val result = details.await()) {
            is ApiResult.Error -> {
                Log.w(TAG, "details failed: ${result.type}")
                updateInternal { copy(loading = false, error = result.type.message) }
            }
            is ApiResult.Content -> {
                val item = result.value
                val picks = library.choice(item.id).picksFor(item.versions)
                val extrasList = (extras.await() as? ApiResult.Content)?.value.orEmpty()
                val similarList = (similar.await() as? ApiResult.Content)?.value.orEmpty()
                val episodes = if (item.type == ItemType.SERIES) episodesOf(itemId) else emptyList()
                updateInternal {
                    copy(
                        loading = false,
                        error = null,
                        item = item,
                        extras = extrasList,
                        similar = similarList,
                        episodes = episodes,
                        shelves = shelvesOf(item, extrasList, similarList, episodes),
                        versionId = picks.versionId,
                        audioId = picks.audioId,
                        subtitleId = picks.subtitleId,
                    )
                }
            }
        }
    }

    /** A show's episodes; none if they can't be loaded. */
    private suspend fun episodesOf(seriesId: String): List<MediaItem> =
        when (val result = library.episodes(seriesId)) {
            is ApiResult.Content -> result.value
            is ApiResult.Error -> {
                Log.w(TAG, "episodes failed: ${result.type}")
                emptyList()
            }
        }

    // ── Events in ──────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onEvent(event: SharedEvents) {
        when (event) {
            is SharedEvents.MediaSelected -> openItem(event.media)
            is MovieDetailsEvent.Play -> play(fromStart = event.fromStart)
            is MovieDetailsEvent.VersionSelected -> selectVersion(event.versionId)
            is MovieDetailsEvent.AudioSelected -> {
                updateInternal { copy(audioId = event.trackId) }
                rememberPicks()
            }
            is MovieDetailsEvent.SubtitleSelected -> {
                updateInternal { copy(subtitleId = event.trackId) }
                rememberPicks()
            }
            MovieDetailsEvent.TrailerClicked -> playTrailer()
            MovieDetailsEvent.WatchedToggled -> toggleWatched()
            MovieDetailsEvent.FavoriteToggled -> toggleFavorite()
            is MovieDetailsEvent.MediaInfoShown -> updateInternal { copy(mediaInfoOpen = event.open) }
            is MovieDetailsEvent.OverviewShown -> updateInternal { copy(overviewOpen = event.open) }
            is MovieDetailsEvent.CommonSenseShown -> updateInternal { copy(commonSenseOpen = event.open, linkNotice = null) }
            is MovieDetailsEvent.LinkAddressChanged -> updateInternal { copy(linkAddress = event.address, linkNotice = null) }
            MovieDetailsEvent.LinkLookUpClicked -> lookUpLinkedPage()
            // No person screen yet.
            is MovieDetailsEvent.PersonClicked -> Log.d(TAG, "person: ${event.person.name}")
            is MovieDetailsEvent.ChapterClicked -> openPlayer(from = event.chapter.start)
            is MovieDetailsEvent.ExtraClicked -> playVideo(event.extra.id)
            is MovieDetailsEvent.EpisodeClicked -> playVideo(event.episode.id, from = event.episode.userData.resumePosition)
            else -> Unit
        }
    }

    // ── Handlers and work ──────────────────────────────────────────────────────────────────────────

    /** A similar title: a movie or show opens its own details page on top of this one. */
    private fun PresenterScope<Internal>.openItem(media: MediaItem) {
        when (media.type) {
            ItemType.MOVIE, ItemType.SERIES -> navigator.push(MovieDetails(media.id))
            ItemType.EPISODE, ItemType.VIDEO -> playVideo(media.id, from = media.userData.resumePosition)
        }
    }

    /** Picks a version, and resets audio / subtitles to that version's defaults (track ids differ per file). */
    private suspend fun PresenterScope<Internal>.selectVersion(versionId: String) {
        updateInternal {
            val version = item?.versions?.firstOrNull { it.id == versionId } ?: return@updateInternal this
            copy(versionId = versionId, audioId = version.defaultAudio()?.id, subtitleId = version.defaultSubtitle()?.id)
        }
        rememberPicks()
    }

    /** Keeps this account's picks for the title, for next time (here and in the player). */
    private suspend fun PresenterScope<Internal>.rememberPicks() {
        val state = internalState
        val item = state.item ?: return
        library.saveChoice(item.id, choiceOf(item.versions, state.versionId, state.audioId, state.subtitleId))
    }

    /** Play: from the resume point unless [fromStart]. A show plays its first episode (not a special). */
    private fun PresenterScope<Internal>.play(fromStart: Boolean) {
        val state = internalState
        if (state.item?.type == ItemType.SERIES) {
            val first = state.firstEpisode() ?: return
            playVideo(first.id, from = if (fromStart) null else first.userData.resumePosition)
            return
        }
        openPlayer(from = if (fromStart) null else state.item?.userData?.resumePosition)
    }

    /** Plays [itemId] (an episode, a trailer, an extra) with the server's default tracks, at [from]. */
    private fun PresenterScope<Internal>.playVideo(itemId: String, from: Duration? = null) {
        navigator.push(Player(itemId, versionId = null, audioId = null, subtitleId = null, startMs = from?.inWholeMilliseconds ?: 0, fromDetails = true))
    }

    /** Opens the player with the picked version, audio and subtitles, at [from] (null: the start). */
    private fun PresenterScope<Internal>.openPlayer(from: Duration?) {
        val state = internalState
        val item = state.item ?: return
        navigator.push(Player(item.id, state.versionId, state.audioId, state.subtitleId, startMs = from?.inWholeMilliseconds ?: 0, fromDetails = true))
    }

    /** An on-server trailer first (it plays in our player), else the first linked one (YouTube's app). */
    private suspend fun PresenterScope<Internal>.playTrailer() {
        val state = internalState
        val local = state.extras.firstOrNull { extra -> extra.kind == ExtraKind.TRAILER }
        if (local != null) return playVideo(local.id)
        val remote = state.item?.remoteTrailers?.firstOrNull() ?: return
        if (!links.open(remote.url)) updateInternal { copy(notice = "No app here can play the trailer") }
    }

    /** Flips watched right away, and back if the server refuses. */
    private fun PresenterScope<Internal>.toggleWatched() {
        val item = internalState.item ?: return
        val played = !item.userData.played
        launch(Work.Watched) {
            updateInternal { copy(item = item.withUserData { copy(played = played) }, notice = null) }
            if (library.setPlayed(item.id, played) is ApiResult.Error) {
                updateInternal { copy(item = item, notice = "Couldn't mark as ${if (played) "watched" else "unwatched"}") }
            }
        }
    }

    /** Flips favourite right away, and back if the server refuses; hides it if the server has none. */
    private fun PresenterScope<Internal>.toggleFavorite() {
        val item = internalState.item ?: return
        val favorite = !item.userData.isFavorite
        launch(Work.Favorite) {
            updateInternal { copy(item = item.withUserData { copy(isFavorite = favorite) }, notice = null) }
            val result = library.setFavorite(item.id, favorite)
            if (result is ApiResult.Error) {
                val unsupported = result.type is ApiError.NotSupported
                updateInternal {
                    copy(item = item, favoritesSupported = !unsupported, notice = if (unsupported) null else "Couldn't update favourites")
                }
            }
        }
    }

    // ── Internal state out ─────────────────────────────────────────────────────────────────────────

    override fun Internal.toUiState() = MovieDetailsState(
        loadingMessage = phrases.message(Destination.Details, active.kind.boardAccent()).takeIf { loading },
        error = error,
        itemInfo = item?.let { itemInfoOf(it) },
        playback = playbackChoicesOf(
            versions = item?.versions.orEmpty(),
            versionId = versionId,
            audioId = audioId,
            subtitleId = subtitleId,
            onVersion = onVersionId,
            onAudio = onAudioId,
            onSubtitle = onSubtitleId,
        ),
        actions = DetailsActions(buttons = item?.let { buttonsOf(it) }.orEmpty(), notice = notice),
        // A sub account: only the top of the page (no cast, extras, chapters or more like this).
        shelves = shelves,
        sheets = DetailsSheets(
            overviewOpen = overviewOpen,
            onCloseOverview = onCloseOverview,
            mediaInfoOpen = mediaInfoOpen,
            onCloseMediaInfo = onCloseMediaInfo,
            commonSenseOpen = commonSenseOpen && commonSense != null,
            onCloseCommonSense = onCloseCommonSense,
            linkPage = item?.takeIf { commonSenseOpen && commonSense == null }?.let { shown ->
                LinkPageSheet(
                    address = linkAddress ?: guessedPage(shown),
                    notice = linkNotice,
                    onAddressChange = onLinkAddressChange,
                    onLookUp = onLinkLookUp,
                    onClose = onCloseCommonSense,
                )
            },
        ),
        commonSense = commonSense,
        ownAge = ownAge,
        onCommonSense = onCommonSense,
    )

    /** Sends the typed (or guessed) page to be read in the background; the badge shows when it's in. */
    private suspend fun PresenterScope<Internal>.lookUpLinkedPage() {
        val item = internalState.item ?: return
        val address = (internalState.linkAddress ?: guessedPage(item)).trim()
        if (!isCommonSenseReviewUrl(address)) {
            updateInternal { copy(linkNotice = "That isn't a Common Sense review address (…/movie-reviews/… or …/tv-reviews/…)") }
            return
        }
        sync.linkPage(item.id, address)
        updateInternal { copy(linkNotice = "Looking it up in the background: the rating shows here when it's in (a few minutes)") }
    }

    /** The likeliest review page for [item], to start the address from. */
    private fun guessedPage(item: MediaItem): String = commonSenseReviewUrl(item.name, show = item.type == ItemType.SERIES)

    // ── Display text ───────────────────────────────────────────────────────────────────────────────

    private fun itemInfoOf(item: MediaItem) = MovieItemInfo(
        artwork = item.artwork,
        title = item.name,
        overview = item.overview?.takeIf { it.isNotBlank() },
        tagline = item.tagline?.takeIf { it.isNotBlank() },
        facts = CardFacts.of(item, FactsStyle.Badges),
        onShowFullDescription = onShowOverview.takeIf { !item.overview.isNullOrBlank() },
    )

    /**
     * Play (or Resume), Restart (always: from the start, whatever the server remembers), Trailer,
     * Watched, Favourite, Media info; the ones that apply. A show: Play its first episode, no
     * Restart or Media info (the episodes have the files).
     */
    private fun Internal.buttonsOf(item: MediaItem): List<DetailsButton> {
        val series = item.type == ItemType.SERIES
        val first = firstEpisode()
        val resume = if (series) first?.userData?.resumePosition else item.userData.resumePosition
        val hasTrailer = extras.any { it.kind == ExtraKind.TRAILER } || item.remoteTrailers.isNotEmpty()
        val playLabel = if (series && first != null) "Play ${first.episodeLabel()}" else "Play"
        return listOfNotNull(
            if (resume != null) DetailsButton("Resume from ${resume.clock()}", R.drawable.ic_play, onPlay)
            else DetailsButton(playLabel, R.drawable.ic_play, onPlay).takeIf { !series || first != null },
            DetailsButton("Restart", R.drawable.ic_restart, onRestart).takeIf { !series },
            DetailsButton("Trailer", R.drawable.ic_trailer, onTrailer).takeIf { hasTrailer },
            if (item.userData.played) DetailsButton("Watched", R.drawable.ic_watched, onToggleWatched)
            else DetailsButton("Mark watched", R.drawable.ic_unwatched, onToggleWatched),
            if (!favoritesSupported) null
            else if (item.userData.isFavorite) DetailsButton("Favourite", R.drawable.ic_favorite, onToggleFavorite)
            else DetailsButton("Add to favourites", R.drawable.ic_favorite_border, onToggleFavorite),
            DetailsButton("Media info", R.drawable.ic_info, onMediaInfo).takeIf { !series },
        )
    }

    /** The shelves under the buttons; each card's click made here, once per load. A show's episodes come first. */
    private fun shelvesOf(item: MediaItem, extras: List<Extra>, similar: List<MediaItem>, episodes: List<MediaItem>): DetailsShelves = buildMap {
        episodes.map { episode ->
            StillCardItem(
                id = episode.id,
                title = episode.name,
                subtitle = listOfNotNull(episode.episodeLabel(), episode.runtime?.hoursAndMinutes()).joinToString(" · "),
                imageUrl = episode.artwork.thumb ?: episode.artwork.wide,
                onClick = { onEpisodeClick(episode) },
            )
        }.ifNotEmpty { put(DetailsShelf.Episodes, ShelfContent.Stills(it)) }
        item.people.take(MAX_PEOPLE).distinctBy { "${it.id}-${it.kind}-${it.role}" }.map { person ->
            PersonCardItem(
                id = "${person.id}-${person.kind}-${person.role}",
                name = person.name,
                role = person.role?.takeIf { it.isNotBlank() } ?: person.kind.label(),
                imageUrl = person.imageUrl,
                onClick = { onPersonClick(person) },
            )
        }.ifNotEmpty { put(DetailsShelf.CastAndCrew, ShelfContent.People(it)) }
        item.chapters.mapIndexed { index, chapter ->
            StillCardItem(
                id = "chapter-$index",
                title = chapter.name?.takeIf { it.isNotBlank() } ?: "Chapter ${index + 1}",
                subtitle = chapter.start.clock(),
                imageUrl = chapter.imageUrl,
                onClick = { onChapterClick(chapter) },
            )
        }.ifNotEmpty { put(DetailsShelf.Chapters, ShelfContent.Stills(it)) }
        extras.map { extra ->
            StillCardItem(
                id = extra.id,
                title = extra.name,
                subtitle = listOfNotNull(extra.kind.label(), extra.runtime?.takeIf { it.isPositive() }?.clock()).joinToString(" · "),
                // Its own frame (a screenshot); the movie's backdrop if it has none.
                imageUrl = extra.artwork.thumb ?: extra.artwork.wide,
                onClick = { onExtraClick(extra) },
            )
        }.ifNotEmpty { put(DetailsShelf.Extras, ShelfContent.Stills(it)) }
        similar.map { other -> InteractiveMediaItem.of(other) { onMoreLikeThisClick(other) } }
            .ifNotEmpty { put(DetailsShelf.MoreLikeThis, ShelfContent.Titles(it)) }
    }
}

/** A show's first episode, skipping specials (season 0) when there are others. */
private fun MovieDetailsPresenter.Internal.firstEpisode(): MediaItem? =
    episodes.firstOrNull { episode -> (episode.seasonNumber ?: 1) > 0 } ?: episodes.firstOrNull()

/** "S1 · E3", or "Special" for season 0; null when the server didn't number it. */
private fun MediaItem.episodeLabel(): String? {
    val season = seasonNumber
    val number = episodeNumber
    return when {
        season == 0 -> "Special"
        season != null && number != null -> "S$season · E$number"
        number != null -> "E$number"
        else -> null
    }
}

private inline fun <T> List<T>.ifNotEmpty(block: (List<T>) -> Unit) {
    if (isNotEmpty()) block(this)
}

private fun PersonKind.label(): String? = when (this) {
    PersonKind.ACTOR -> null
    PersonKind.DIRECTOR -> "Director"
    PersonKind.WRITER -> "Writer"
    PersonKind.PRODUCER -> "Producer"
    PersonKind.OTHER -> null
}

private fun ExtraKind.label(): String = when (this) {
    ExtraKind.TRAILER -> "Trailer"
    ExtraKind.BEHIND_THE_SCENES -> "Behind the scenes"
    ExtraKind.FEATURETTE -> "Featurette"
    ExtraKind.DELETED_SCENE -> "Deleted scene"
    ExtraKind.INTERVIEW -> "Interview"
    ExtraKind.SCENE -> "Scene"
    ExtraKind.SHORT -> "Short"
    ExtraKind.CLIP -> "Clip"
    ExtraKind.OTHER -> "Extra"
}
private inline fun MediaItem.withUserData(change: gives.robert.lgtv.sdk.api.library.UserData.() -> gives.robert.lgtv.sdk.api.library.UserData) =
    copy(userData = userData.change())
