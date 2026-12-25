package gives.robert.lgtv.ui.shelf

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Border
import androidx.tv.material3.ClickableSurfaceDefaults
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Surface
import androidx.tv.material3.Text
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.ui.RemoteImage
import gives.robert.lgtv.ui.format.hoursAndMinutes
import gives.robert.lgtv.ui.glass.OnBackgroundText
import gives.robert.lgtv.ui.glass.rememberOnBackgroundColor
import gives.robert.lgtv.ui.requestWhenReady
import gives.robert.lgtv.ui.showItem
import kotlin.time.Duration

/** How faint a tile that can't play now is (it still opens, to say why). */
private const val UNAVAILABLE_ALPHA = 0.3f

/** How faint the show's poster is behind an episode's still. */
private const val SHOW_POSTER_ALPHA = 0.35f

/**
 * One tile in a [PosterGrid]: [mediaItem], its [title] ("S1 · E3 · Swiper's big adventure" or the
 * movie's), its [length] ("22 min", or what's left), whether it can play now ([available]), and OK.
 */
data class PosterTile(
    val mediaItem: MediaItem,
    val title: String,
    val length: String?,
    val available: Boolean,
    val onClick: () -> Unit,
)

/** What's left of this to watch (all of it, when it's not started); null when its length isn't known. */
fun MediaItem.lengthLeft(): Duration? =
    runtime?.let { length -> (length - (userData.resumePosition ?: Duration.ZERO)).coerceAtLeast(Duration.ZERO) }

/** A movie's title; an episode's "S1 · E3 · Its title". */
fun MediaItem.tileTitle(): String {
    if (type != ItemType.EPISODE) return name
    val number = listOfNotNull(seasonNumber?.let { "S$it" }, episodeNumber?.let { "E$it" }).joinToString(" · ")
    return if (number.isEmpty()) name else "$number · $name"
}

/** [item] as a tile: its title, what's left of it, whether it can play now, and its OK. */
fun posterTileOf(item: MediaItem, available: Boolean, onClick: () -> Unit) =
    PosterTile(item, item.tileTitle(), item.lengthLeft()?.hoursAndMinutes(), available, onClick)

/**
 * [tiles] [columns] across, every one the same size (2:3, the width shared out) with its title
 * under it, in the order given and never moving: a tile that can't play now is faded, not taken
 * out. A movie is its poster; an episode, its own still across the middle of its show's faded
 * poster (the show's poster alone looks the same for every episode). The length sits in the
 * corner. The first tile takes focus when the grid appears ([focusFirst]; off where something
 * else has it, like a search field). Back from a tile's screen, focus is on that tile again, or
 * on the one now in its place when it has gone. [header]: a full-width line above the tiles (a button…).
 */
@Composable
fun PosterGrid(
    tiles: List<PosterTile>,
    modifier: Modifier = Modifier,
    columns: Int = 5,
    sideGap: Dp = 48.dp,
    gap: Dp = 20.dp,
    focusFirst: Boolean = true,
    header: (@Composable () -> Unit)? = null,
) {
    val spot = rememberShelfSpot()
    val gridState = rememberLazyGridState()
    val shown = remember(tiles) { tiles.oncePerTile() }
    val ids = remember(shown) { shown.map { tile -> tile.mediaItem.id } }
    val returnId = rememberReturnTile(gridState, spot, ids, focusFirst, headers = if (header != null) 1 else 0)
    // Once for the grid, not in every tile.
    val ink = rememberOnBackgroundColor()
    LazyVerticalGrid(
        columns = GridCells.Fixed(columns),
        state = gridState,
        modifier = modifier.fillMaxSize().shelfFocus(spot),
        contentPadding = PaddingValues(start = sideGap, end = sideGap, top = 24.dp, bottom = 48.dp),
        horizontalArrangement = Arrangement.spacedBy(gap),
        verticalArrangement = Arrangement.spacedBy(gap),
    ) {
        if (header != null) item(key = "header", span = { GridItemSpan(maxLineSpan) }, contentType = "header") { header() }
        itemsIndexed(shown, key = { _, tile -> tile.mediaItem.id }, contentType = { _, _ -> "tile" }) { index, tile ->
            val id = tile.mediaItem.id
            PosterTileCard(
                tile,
                ink,
                onClick = {
                    spot.openedId = id
                    tile.onClick()
                },
                modifier = Modifier.cardFocus(spot, id, index, isReturn = id == returnId),
            )
        }
    }
}

/** The list with each title once: the grid crashes on a repeated key. */
internal fun List<PosterTile>.oncePerTile(): List<PosterTile> = distinctBy { tile -> tile.mediaItem.id }

/**
 * Moves focus to a tile when the grid should: as it first appears ([focusFirst]), back from a
 * tile's screen, and when the tile that had focus is gone. Returns that tile's id, for [cardFocus].
 * [headers]: grid items before the first tile.
 */
@Composable
private fun rememberReturnTile(gridState: LazyGridState, spot: ShelfSpot, ids: List<String>, focusFirst: Boolean, headers: Int): String? {
    var returnId by remember { mutableStateOf<String?>(null) }
    var appeared by remember { mutableStateOf(false) }
    // Read while composing: the old tiles are still there, so this is where focus really is.
    val lost = remember(ids) { spot.hasFocus && spot.focusedId != null && spot.focusedId !in ids }
    LaunchedEffect(ids) {
        if (ids.isEmpty()) return@LaunchedEffect
        val returning = spot.openedId != null
        if (!returning && !lost && (appeared || !focusFirst)) return@LaunchedEffect
        val wanted = spot.openedId ?: spot.focusedId
        val index = ids.indexOfFirst { id -> id == wanted }.takeIf { it >= 0 } ?: spot.focusedIndex.coerceIn(0, ids.lastIndex)
        returnId = ids[index]
        gridState.showItem(index + headers)
        if (spot.requester.requestWhenReady()) {
            spot.requester.requestFocus() // past focusRestorer, see rememberReturnCard
            spot.openedId = null
            appeared = true
        }
    }
    return returnId
}

/** The picture (focusable), then the title under it; all faded when it can't play now. */
@Composable
private fun PosterTileCard(tile: PosterTile, ink: State<Color>, onClick: () -> Unit, modifier: Modifier) {
    val shape = RoundedCornerShape(10.dp)
    Column(Modifier.alpha(if (tile.available) 1f else UNAVAILABLE_ALPHA), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Surface(
            onClick = onClick,
            modifier = modifier.fillMaxWidth().aspectRatio(2f / 3f),
            shape = ClickableSurfaceDefaults.shape(shape),
            scale = ClickableSurfaceDefaults.scale(focusedScale = 1.06f),
            border = ClickableSurfaceDefaults.border(focusedBorder = Border(BorderStroke(3.dp, Color.White), shape = shape)),
            colors = ClickableSurfaceDefaults.colors(containerColor = Color.Black, focusedContainerColor = Color.Black),
        ) {
            TilePicture(tile.mediaItem)
            tile.length?.let { LengthBadge(it, Modifier.align(Alignment.BottomEnd).padding(8.dp)) }
        }
        OnBackgroundText(tile.title, ink, MaterialTheme.typography.bodyMedium, maxLines = 2)
    }
}

/** A movie's poster; an episode's still on its show's faded poster. */
@Composable
private fun androidx.compose.foundation.layout.BoxScope.TilePicture(item: MediaItem) {
    val still = item.artwork.thumb.takeIf { item.type == ItemType.EPISODE }
    if (still == null) {
        RemoteImage(item.artwork.tall, contentDescription = item.name, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        return
    }
    RemoteImage(item.artwork.poster, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize().alpha(SHOW_POSTER_ALPHA))
    RemoteImage(
        still,
        contentDescription = item.name,
        contentScale = ContentScale.Crop,
        modifier = Modifier.align(Alignment.Center).fillMaxWidth().aspectRatio(16f / 9f),
    )
}

/** "22 min", on a dark pill, readable on any picture. */
@Composable
private fun LengthBadge(text: String, modifier: Modifier) {
    Text(
        text,
        style = MaterialTheme.typography.labelMedium,
        color = Color.White,
        modifier = modifier
            .clip(RoundedCornerShape(6.dp))
            .background(Color.Black.copy(alpha = 0.7f))
            .padding(horizontal = 6.dp, vertical = 2.dp),
    )
}
