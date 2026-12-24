package gives.robert.lgtv.feature.moviedetails.impl.details

import gives.robert.lgtv.sdk.api.library.ExtraKind
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PersonKind
import gives.robert.lgtv.ui.format.clock
import gives.robert.lgtv.ui.format.hoursAndMinutes
import gives.robert.lgtv.ui.shelf.CardFacts
import gives.robert.lgtv.ui.shelf.FactsStyle
import gives.robert.lgtv.ui.shelf.PersonCardItem
import gives.robert.lgtv.ui.shelf.StillCardItem

// What a title's page says, made from what's loaded: its header, buttons and shelves.

/** At most this many cast and crew (Jellyfin lists everyone). */
private const val MAX_PEOPLE = 30

/** The top of [item]'s page. */
internal fun itemInfoOf(item: MediaItem) = MovieItemInfo(
    artwork = item.artwork,
    title = item.name,
    overview = item.overview?.takeIf { it.isNotBlank() },
    tagline = item.tagline?.takeIf { it.isNotBlank() },
    facts = CardFacts.of(item, FactsStyle.Badges),
)

/**
 * Play (or Resume), Restart (always: from the start, whatever the server remembers), Trailer,
 * Watched, Favourite, Media info; the ones that apply. A show: Play its first episode, no
 * Restart or Media info (the episodes have the files).
 */
internal fun buttonsOf(page: DetailsPage, favoritesSupported: Boolean): List<DetailsButton> {
    val item = page.item
    val series = item.type == ItemType.SERIES
    val first = page.firstEpisode
    val resume = if (series) first?.userData?.resumePosition else item.userData.resumePosition
    val hasTrailer = page.extras.any { it.kind == ExtraKind.TRAILER } || item.remoteTrailers.isNotEmpty()
    val playLabel = if (series && first != null) "Play ${first.episodeLabel()}" else "Play"
    return listOfNotNull(
        if (resume != null) DetailsButton(DetailsAction.Play, "Resume from ${resume.clock()}")
        else DetailsButton(DetailsAction.Play, playLabel).takeIf { !series || first != null },
        DetailsButton(DetailsAction.Restart, "Restart").takeIf { !series },
        DetailsButton(DetailsAction.Trailer, "Trailer").takeIf { hasTrailer },
        DetailsButton(DetailsAction.Watched, if (item.userData.played) "Watched" else "Mark watched", on = item.userData.played),
        favoriteButton(item).takeIf { favoritesSupported },
        DetailsButton(DetailsAction.MediaInfo, "Media info").takeIf { !series },
    )
}

internal fun favoriteButton(item: MediaItem) =
    DetailsButton(DetailsAction.Favorite, if (item.userData.isFavorite) "Favourite" else "Add to favourites", on = item.userData.isFavorite)

/** The shelves under the buttons. A show's episodes come first. */
internal fun shelvesOf(page: DetailsPage): DetailsShelves = buildMap {
    page.episodes.map { episode ->
        StillCardItem(
            id = episode.id,
            title = episode.name,
            subtitle = listOfNotNull(episode.episodeLabel(), episode.runtime?.hoursAndMinutes()).joinToString(" · "),
            imageUrl = episode.artwork.thumb ?: episode.artwork.wide,
        )
    }.ifNotEmpty { put(DetailsShelf.Episodes, ShelfContent.Stills(it)) }
    page.item.people.take(MAX_PEOPLE).distinctBy { "${it.id}-${it.kind}-${it.role}" }.map { person ->
        PersonCardItem(
            id = "${person.id}-${person.kind}-${person.role}",
            name = person.name,
            role = person.role?.takeIf { it.isNotBlank() } ?: person.kind.label(),
            imageUrl = person.imageUrl,
        )
    }.ifNotEmpty { put(DetailsShelf.CastAndCrew, ShelfContent.People(it)) }
    page.item.chapters.mapIndexed { index, chapter ->
        StillCardItem(
            id = "chapter-$index",
            title = chapter.name?.takeIf { it.isNotBlank() } ?: "Chapter ${index + 1}",
            subtitle = chapter.start.clock(),
            imageUrl = chapter.imageUrl,
        )
    }.ifNotEmpty { put(DetailsShelf.Chapters, ShelfContent.Stills(it)) }
    page.extras.map { extra ->
        StillCardItem(
            id = extra.id,
            title = extra.name,
            subtitle = listOfNotNull(extra.kind.label(), extra.runtime?.takeIf { it.isPositive() }?.clock()).joinToString(" · "),
            // Its own frame (a screenshot); the movie's backdrop if it has none.
            imageUrl = extra.artwork.thumb ?: extra.artwork.wide,
        )
    }.ifNotEmpty { put(DetailsShelf.Extras, ShelfContent.Stills(it)) }
    page.similar.ifNotEmpty { put(DetailsShelf.MoreLikeThis, ShelfContent.Titles(it)) }
}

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
