package gives.robert.lgtv.ui.shelf

import android.content.Context
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Border
import androidx.tv.material3.ClickableSurfaceDefaults
import androidx.tv.material3.Surface
import gives.robert.lgtv.ui.badge.VhsSpine
import gives.robert.lgtv.ui.glass.showsInBackdrop

// A wall of VHS tapes, spine out: every item the same size, row after row, A–Z as given.

/** Spine width; a spine is about 5.6× as tall. */
private val SpineWidth = 40.dp
private val SpineShape = RoundedCornerShape(4.dp)
private val SpineGap = 6.dp
private val ShelfGap = 24.dp
private val SideGap = 48.dp

/** Space before the letter rail on the right (see VhsWall). */
private val RailGap = 16.dp

/**
 * [items] as VHS spines on shelves, filling the width (as many to a row as fit). OK on a spine
 * calls its click; focusing it recolours the background like other cards. [state] scrolls it
 * (the letter rail jumps with it).
 */
@Composable
fun VhsGrid(
    items: List<InteractiveMediaItem>,
    modifier: Modifier = Modifier,
    state: LazyGridState = rememberLazyGridState(),
) {
    // Read once here, not in every spine (a lazy item shouldn't look up composition locals).
    val context = LocalContext.current.applicationContext
    LazyVerticalGrid(
        columns = GridCells.Adaptive(SpineWidth),
        modifier = modifier,
        state = state,
        contentPadding = PaddingValues(start = SideGap, end = RailGap, top = 16.dp, bottom = 48.dp),
        horizontalArrangement = Arrangement.spacedBy(SpineGap),
        verticalArrangement = Arrangement.spacedBy(ShelfGap),
    ) {
        items(items.size, key = { items[it].mediaItem.id }, contentType = { "spine" }) { index ->
            VhsCard(items[index], context)
        }
    }
}

/** One tape: its spine (title art, poster window, badges), focusable like a card. */
@Composable
fun VhsCard(item: InteractiveMediaItem, context: Context, modifier: Modifier = Modifier) {
    val media = item.mediaItem
    Surface(
        onClick = item.onclick,
        modifier = modifier.showsInBackdrop(media.id, media.artwork.wide),
        shape = ClickableSurfaceDefaults.shape(SpineShape),
        scale = ClickableSurfaceDefaults.scale(focusedScale = 1.05f),
        border = ClickableSurfaceDefaults.border(focusedBorder = Border(BorderStroke(3.dp, Color.White), shape = SpineShape)),
        colors = ClickableSurfaceDefaults.colors(containerColor = Color.Transparent, focusedContainerColor = Color.Transparent),
    ) {
        VhsSpine(
            title = media.name,
            logoUrl = media.artwork.logo,
            pictureUrl = media.artwork.poster,
            badges = (item.facts as? CardFacts.Badges)?.badges.orEmpty(),
            // The server's colour for the poster when it has one (no waiting); else it's sampled.
            color = media.artwork.posterColor?.let { Color(0xFF000000.toInt() or it) },
            // The rental label's second line: its first two genres.
            category = media.genres.take(2).joinToString("/").ifEmpty { null },
            width = SpineWidth,
            context = context,
        )
    }
}
