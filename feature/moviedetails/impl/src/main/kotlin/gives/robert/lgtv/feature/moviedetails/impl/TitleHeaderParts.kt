package gives.robert.lgtv.feature.moviedetails.impl

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Icon
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.moviedetails.impl.details.DetailsAction
import gives.robert.lgtv.feature.moviedetails.impl.details.DetailsButton
import gives.robert.lgtv.feature.moviedetails.impl.details.MovieItemInfo
import gives.robert.lgtv.ui.R
import gives.robert.lgtv.ui.RemoteImage
import gives.robert.lgtv.ui.dpadScrollable
import gives.robert.lgtv.ui.glass.CircleGlassButton
import gives.robert.lgtv.ui.glass.GlassSheet
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.PanelSize
import gives.robert.lgtv.ui.glass.onBackgroundColor
import gives.robert.lgtv.ui.rememberRemoteBitmap
import gives.robert.lgtv.ui.requestWhenReady

// The top of a title's page, shared by the details page and the age-limited overview: the
// backdrop, title art, a few lines of the description, the buttons, and the whole description.

/** The backdrop, top right, fading out to the left and the bottom so the text stays readable. */
@Composable
internal fun BoxScope.Backdrop(url: String?) {
    RemoteImage(
        url,
        contentDescription = null,
        modifier = Modifier
            .align(Alignment.TopEnd)
            .fillMaxWidth(0.85f)
            .fillMaxHeight(0.85f)
            .fadeEdges(),
    )
}

/** The title art, or the title as text when there's none. */
@Composable
internal fun TitleArt(title: String, logoUrl: String?) {
    val logo = rememberRemoteBitmap(logoUrl, maxWidth = 640, maxHeight = 240)
    Box(Modifier.height(120.dp), contentAlignment = Alignment.BottomStart) {
        if (logo != null) {
            Image(
                logo,
                contentDescription = title,
                contentScale = ContentScale.Fit,
                alignment = Alignment.BottomStart,
                modifier = Modifier.fillMaxHeight().widthIn(max = 420.dp),
            )
        } else if (logoUrl == null) {
            Text(title, maxLines = 2, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.displayMedium, color = onBackgroundColor())
        }
    }
}

/** A few lines of the overview; OK on it opens all of it ([onShowAll]). */
@Composable
internal fun Overview(overview: String, onShowAll: () -> Unit, modifier: Modifier = Modifier) {
    var focused by remember { mutableStateOf(false) }
    Text(
        overview,
        style = MaterialTheme.typography.bodyLarge,
        color = onBackgroundColor(),
        maxLines = 4,
        overflow = TextOverflow.Ellipsis,
        modifier = modifier
            .onFocusChanged { focused = it.isFocused }
            .clickable(onClickLabel = "Show all", onClick = onShowAll)
            .background(if (focused) Color.White.copy(alpha = 0.12f) else Color.Transparent, RoundedCornerShape(8.dp))
            .padding(horizontal = 6.dp, vertical = 4.dp),
    )
}

/**
 * The buttons, in a row. The first (Play) takes focus when the page appears: after one frame,
 * since the row sits in a lazy list and isn't laid out yet when it's first composed.
 */
@Composable
internal fun ActionButtons(buttons: List<DetailsButton>, onClick: (DetailsAction) -> Unit, hazeState: HazeState) {
    val first = remember { FocusRequester() }
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
        buttons.forEachIndexed { index, button ->
            CircleGlassButton(
                label = button.label,
                hazeState = hazeState,
                onClick = { onClick(button.action) },
                modifier = if (index == 0) Modifier.focusRequester(first) else Modifier,
            ) {
                Icon(painterResource(button.icon()), contentDescription = null, tint = LocalGlassColors.current.onGlass, modifier = Modifier.size(20.dp))
            }
        }
    }
    LaunchedEffect(Unit) { first.requestWhenReady() }
}

@DrawableRes
private fun DetailsButton.icon(): Int = when (action) {
    DetailsAction.Play -> R.drawable.ic_play
    DetailsAction.Restart -> R.drawable.ic_restart
    DetailsAction.Trailer -> R.drawable.ic_trailer
    DetailsAction.Watched -> if (on) R.drawable.ic_watched else R.drawable.ic_unwatched
    DetailsAction.Favorite -> if (on) R.drawable.ic_favorite else R.drawable.ic_favorite_border
    DetailsAction.MediaInfo -> R.drawable.ic_info
}

/** The whole overview, with the title and tagline. */
@Composable
internal fun OverviewSheet(info: MovieItemInfo, onDismiss: () -> Unit) {
    GlassSheet(onDismiss, size = PanelSize.ExtraLarge) {
        val ink = LocalGlassColors.current.onGlass
        val focus = remember { FocusRequester() }
        Text(info.title, style = MaterialTheme.typography.headlineSmall, color = ink)
        info.tagline?.let { Text(it, style = MaterialTheme.typography.titleSmall, color = ink.copy(alpha = 0.8f)) }
        Spacer(Modifier.height(16.dp))
        // Focusable, so the sheet has somewhere for focus to be; UP and DOWN scroll a long one.
        Column(Modifier.focusRequester(focus).dpadScrollable(rememberScrollState())) {
            Text(info.overview.orEmpty(), style = MaterialTheme.typography.bodyLarge, color = ink)
        }
        LaunchedEffect(Unit) { focus.requestWhenReady() }
    }
}

/** Fades the picture out towards its left and bottom edges (draws it, then cuts it with two gradients). */
internal fun Modifier.fadeEdges(): Modifier = this
    .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
    .drawWithCache {
        val left = Brush.horizontalGradient(0f to Color.Transparent, 0.45f to Color.Black)
        val bottom = Brush.verticalGradient(0.55f to Color.Black, 1f to Color.Transparent)
        onDrawWithContent {
            drawContent()
            drawRect(left, blendMode = BlendMode.DstIn)
            drawRect(bottom, blendMode = BlendMode.DstIn)
        }
    }
