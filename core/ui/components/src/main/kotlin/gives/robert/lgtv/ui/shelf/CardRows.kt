package gives.robert.lgtv.ui.shelf

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.gestures.LocalBringIntoViewSpec
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Border
import androidx.tv.material3.ClickableSurfaceDefaults
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Surface
import androidx.tv.material3.Text
import gives.robert.lgtv.ui.RemoteImage
import gives.robert.lgtv.ui.glass.onBackgroundColor

// Shelf rows for things that aren't titles: people (round faces) and stills (16:9 pictures, for
// chapters, extras, episodes). Each card is a picture with a caption under it. Titles use
// StandardRow (MediaRows.kt). All rows line up: same title, same side gap.

/** Space between cards in a row. */
private val CardGap = 14.dp

/** Space between faces in the cast & crew row: closer, so more of the cast fits on screen. */
private val PeopleGap = 4.dp

/** Someone on a [PeopleRow]: [name], [role] ("William Munny", "Director"), their photo. */
data class PersonCardItem(
    val id: String,
    val name: String,
    val role: String?,
    val imageUrl: String?,
    val onClick: () -> Unit,
)

/** A picture on a [StillRow]: [title] ("Chapter 3", "Making of"), [subtitle] ("12:34", "Featurette · 4:10"). */
data class StillCardItem(
    val id: String,
    val title: String,
    val subtitle: String?,
    val imageUrl: String?,
    val onClick: () -> Unit,
)

/** A titled row of round faces with names and roles: cast and crew. */
@Composable
fun PeopleRow(title: String, people: List<PersonCardItem>, modifier: Modifier = Modifier, sideGap: Dp = MediaRowDefaults.SideGap) {
    CardRow(title, people, key = { it.id }, modifier, sideGap, spacing = PeopleGap) { person ->
        CaptionedCard(person.name, person.role, person.imageUrl, person.onClick, width = 100.dp, height = 100.dp, CircleShape)
    }
}

/** A titled row of 16:9 pictures with captions: chapters, extras, episodes. */
@Composable
fun StillRow(title: String, stills: List<StillCardItem>, modifier: Modifier = Modifier, sideGap: Dp = MediaRowDefaults.SideGap) {
    CardRow(title, stills, key = { it.id }, modifier, sideGap) { still ->
        CaptionedCard(still.title, still.subtitle, still.imageUrl, still.onClick, width = 200.dp, height = 112.dp, RoundedCornerShape(8.dp))
    }
}

/** A shelf's title, lined up with its first card. */
@Composable
fun ShelfTitle(title: String, sideGap: Dp = MediaRowDefaults.SideGap) {
    Text(
        title,
        style = MaterialTheme.typography.titleLarge,
        color = onBackgroundColor(),
        modifier = Modifier.padding(horizontal = sideGap, vertical = 8.dp),
    )
}

/** The rows' frame: a title, then [items] in a row; the focused card stops near the left. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun <T> CardRow(
    title: String,
    items: List<T>,
    key: (T) -> Any,
    modifier: Modifier,
    sideGap: Dp,
    spacing: Dp = CardGap,
    card: @Composable (T) -> Unit,
) {
    if (items.isEmpty()) return
    Column(modifier) {
        ShelfTitle(title, sideGap)
        CompositionLocalProvider(LocalBringIntoViewSpec provides rememberPeekOnFocus(sideGap)) {
            LazyRow(
                // Vertical room for the focused card's border and growth.
                contentPadding = PaddingValues(horizontal = sideGap, vertical = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(spacing),
            ) {
                // One kind of card per row, so one content type: cards are reused as it scrolls.
                items(items, key = key, contentType = { "card" }) { card(it) }
            }
        }
    }
}

/** A picture in [shape], focusable (grows a little, white edge), with a title and subtitle under it. */
@Composable
private fun CaptionedCard(
    title: String,
    subtitle: String?,
    imageUrl: String?,
    onClick: () -> Unit,
    width: Dp,
    height: Dp,
    shape: Shape,
) {
    Column(Modifier.width(width), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Surface(
            onClick = onClick,
            modifier = Modifier.size(width, height),
            shape = ClickableSurfaceDefaults.shape(shape),
            scale = ClickableSurfaceDefaults.scale(focusedScale = 1.06f),
            border = ClickableSurfaceDefaults.border(focusedBorder = Border(BorderStroke(3.dp, Color.White), shape = shape)),
            colors = ClickableSurfaceDefaults.colors(
                containerColor = Color.White.copy(alpha = 0.08f),
                focusedContainerColor = Color.White.copy(alpha = 0.08f),
            ),
        ) {
            RemoteImage(imageUrl, contentDescription = title, modifier = Modifier.fillMaxSize())
        }
        Caption(title, subtitle)
    }
}

/** The title in the buttons font, the subtitle in the metadata font. */
@Composable
private fun Caption(title: String, subtitle: String?) {
    val ink = onBackgroundColor()
    Text(title, style = MaterialTheme.typography.labelLarge, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
    subtitle?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = ink.copy(alpha = 0.75f), maxLines = 1, overflow = TextOverflow.Ellipsis) }
}
