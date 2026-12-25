package gives.robert.lgtv.ui.shelf

import android.content.Context
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.gestures.LocalBringIntoViewSpec
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.tv.material3.Border
import androidx.tv.material3.ClickableSurfaceDefaults
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Surface
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.ui.RemoteImage
import gives.robert.lgtv.ui.badge.MediaBadge
import gives.robert.lgtv.ui.badge.MediaBadgeRow
import gives.robert.lgtv.ui.badge.badgesOf
import gives.robert.lgtv.ui.badge.factsBesideBadgesOf
import gives.robert.lgtv.ui.badge.factsLineOf
import gives.robert.lgtv.ui.glass.GlassCard
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.ProvideGlassBackground
import gives.robert.lgtv.ui.glass.glassFrame
import gives.robert.lgtv.ui.glass.hazeSource
import gives.robert.lgtv.ui.glass.rememberGlassFrame
import gives.robert.lgtv.ui.glass.showsInBackdrop
import gives.robert.lgtv.ui.rememberRemoteBitmap
import gives.robert.lgtv.ui.requestWhenReady

/**
 * An item as a card shows it, with its [facts] ready to draw; the presenter picks how they look
 * (see [of]), the card just draws what it's given.
 */
data class InteractiveMediaItem(
    val mediaItem: MediaItem,
    val onclick: () -> Unit,
    /** How [facts] look; null: the card shows none. */
    val style: FactsStyle? = null,
) {
    /**
     * Made the first time a card draws them, not with the item: a whole library's worth, up front,
     * held up the main thread.
     */
    val facts: CardFacts by lazy { style?.let { CardFacts.of(mediaItem, it) } ?: CardFacts.None }

    companion object {
        /** [item] as a card, its facts made in [style] ([FactsStyle.Badges] unless told otherwise). */
        fun of(item: MediaItem, style: FactsStyle = FactsStyle.Badges, onclick: () -> Unit) =
            InteractiveMediaItem(item, onclick, style)
    }
}

/** The list with each title once: lazy lists crash on a repeated key, and a server can send one twice. */
internal fun List<InteractiveMediaItem>.oncePerTitle(): List<InteractiveMediaItem> = distinctBy { item -> item.mediaItem.id }

/** [items] as cards, OK on one calling [onClick] with it: made again only when the list changes. */
@Composable
fun rememberInteractive(items: List<MediaItem>, onClick: (MediaItem) -> Unit): List<InteractiveMediaItem> =
    remember(items, onClick) { items.map { item -> InteractiveMediaItem.of(item) { onClick(item) } } }

/** How a title's facts look on its card: one line of text, or rating / resolution / HDR as badges. */
enum class FactsStyle { Text, Badges }

/** A title's facts, as its card shows them. */
sealed interface CardFacts {
    /** Everything as one line: "1992 · R · 2h 10m · 4K · Dolby Vision 7 · Western". */
    data class Line(val text: String) : CardFacts

    /** Rating, resolution and HDR as [badges], with the rest beside them: "1992 · 2h 10m · Western". */
    data class Badges(val badges: List<MediaBadge>, val text: String) : CardFacts

    data object None : CardFacts

    companion object {
        fun of(item: MediaItem, style: FactsStyle): CardFacts = when (style) {
            FactsStyle.Text -> Line(factsLineOf(item))
            FactsStyle.Badges -> Badges(badgesOf(item), factsBesideBadgesOf(item))
        }
    }
}

/**
 * The facts as one line: the text, or the badges then the text. [badgeHeight] sizes the badges;
 * [textStyle] defaults to labelMedium (cards), bigger on a details page.
 */
@Composable
fun CardFactsRow(
    facts: CardFacts,
    color: Color,
    modifier: Modifier = Modifier,
    badgeHeight: Dp = 18.dp,
    textStyle: TextStyle = MaterialTheme.typography.labelMedium,
) {
    val style = textStyle
    when (facts) {
        is CardFacts.Line -> if (facts.text.isNotEmpty()) {
            Text(facts.text, modifier, style = style, color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        is CardFacts.Badges -> Row(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            MediaBadgeRow(facts.badges, height = badgeHeight)
            if (facts.text.isNotEmpty()) Text(facts.text, style = style, color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        CardFacts.None -> Unit
    }
}

/** The rows' default sizes. */
@Immutable
object MediaRowDefaults {
    /** Inset at the start/end of each row, so the first card isn't flush with the screen edge. */
    val SideGap = 48.dp

    /** A shelf row's height (posters are 2:3 at this height). */
    val PosterHeight = 120.dp

    /** Fewer items than this wrap onto lines ([WrappedShelf]); this many or more make a row. */
    const val WrapBelow = 14

    /**
     * A [StandardRow] loops round from this many items. Fewer, and it's a plain row, each card
     * once: looping a short row shows the same few cards again within the screen.
     */
    const val LoopFrom = 11

    /** A spotlight card's size. */
    val SpotlightSize = DpSize(685.dp, 400.dp)
}

/**
 * A big looping row of backdrop cards, the focused one in the middle: each with its title, facts
 * and overview on a glass panel. OK on a card calls its onclick.
 *
 * [initialFocus]: set while the starting (centre) card should take focus when it appears; it then
 * calls [onInitialFocus]. Pass null once that's happened (e.g. coming back to the screen).
 *
 * Made to span the window's width (the cards centre on it): no BoxWithConstraints, which would
 * subcompose the whole row on every measure inside Home's list.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun SpotlightRow(
    items: List<InteractiveMediaItem>,
    modifier: Modifier = Modifier,
    initialFocus: FocusRequester? = null,
    onInitialFocus: () -> Unit = {},
    cardSize: DpSize = MediaRowDefaults.SpotlightSize,
) {
    if (items.isEmpty()) return
    // The row loops: start in the middle of a huge range, on a multiple of the list (item 0).
    val initialIndex = Int.MAX_VALUE / 2 - ((Int.MAX_VALUE / 2) % items.size)
    val spot = rememberShelfSpot()
    val ids = remember(items) { items.map { item -> item.mediaItem.id } }
    // A new length moves every card's index: start again, on the card focus was on.
    val listState = key(items.size) {
        rememberLazyListState(initialFirstVisibleItemIndex = initialIndex + ids.indexOfFirst { id -> id == spot.focusedId }.coerceAtLeast(0))
    }
    val returnCard = rememberReturnCard(listState, spot, ids, loops = true)

    // Padding: the starting card begins centred (the row loops, so the ends are never seen).
    val density = LocalDensity.current
    val windowWidth = with(density) { LocalWindowInfo.current.containerSize.width.toDp() }
    val side = ((windowWidth - cardSize.width) / 2).coerceAtLeast(0.dp)
    // Read once here, not in every card (a lazy item shouldn't look up composition locals).
    val context = LocalContext.current.applicationContext
    // Each card focus moves to scrolls to the centre. Only this row.
    CompositionLocalProvider(LocalBringIntoViewSpec provides CenterOnFocus) {
        LazyRow(
            state = listState,
            modifier = modifier
                .fillMaxWidth()
                .height(cardSize.height)
                .shelfFocus(spot),
            contentPadding = PaddingValues(horizontal = side),
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            items(Int.MAX_VALUE, key = { it }, contentType = { "spotlight" }) { virtualIndex ->
                val item = items[virtualIndex % items.size]
                // Only the starting (centre) card gets the requester; it's the one focused on load.
                SpotlightCard(
                    item,
                    size = cardSize,
                    context = context,
                    onClick = {
                        spot.openedId = item.mediaItem.id
                        item.onclick()
                    },
                    modifier = Modifier.cardFocus(spot, item.mediaItem.id, virtualIndex % items.size, isReturn = virtualIndex == returnCard),
                    focusRequester = initialFocus.takeIf { virtualIndex == initialIndex },
                    onFocused = onInitialFocus,
                )
            }
        }
    }
}

/**
 * A titled row of poster cards, looping round from [MediaRowDefaults.LoopFrom] items. The focused card widens to its backdrop with its title
 * on glass (and, when its facts are badges, the badges in the corner). Nothing for no [items].
 * [changesBackdrop]: focusing a card shows its picture as the screen's background (Home); off
 * where the background is already the page's own (a movie's details).
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun StandardRow(
    title: String,
    items: List<InteractiveMediaItem>,
    modifier: Modifier = Modifier,
    posterHeight: Dp = MediaRowDefaults.PosterHeight,
    sideGap: Dp = MediaRowDefaults.SideGap,
    changesBackdrop: Boolean = true,
) {
    if (items.isEmpty()) return
    val loops = items.size >= MediaRowDefaults.LoopFrom
    // The ids are the keys of a row that doesn't loop, so none may be there twice.
    val once = remember(items) { items.oncePerTitle() }
    val shown = if (loops) items else once
    val spot = rememberShelfSpot()
    val ids = remember(shown) { shown.map { item -> item.mediaItem.id } }
    // A looping row starts in the middle of a huge range, on a multiple of the list (item 0). A new
    // length moves every card's index there, so it starts again, on the card focus was on.
    val listState = key(if (loops) items.size else 0) {
        val initialIndex = if (loops) Int.MAX_VALUE / 2 - ((Int.MAX_VALUE / 2) % items.size) + ids.indexOfFirst { id -> id == spot.focusedId }.coerceAtLeast(0) else 0
        rememberLazyListState(initialFirstVisibleItemIndex = initialIndex)
    }
    val returnCard = rememberReturnCard(listState, spot, ids, loops)
    // Read once here, not in every card (a lazy item shouldn't look up composition locals).
    val context = LocalContext.current.applicationContext

    Column(modifier) {
        ShelfTitle(title, sideGap)
        // The focused poster's left edge lines up with the title (sideGap), and the poster before
        // it peeks in. Without it TV stops it 30% across.
        CompositionLocalProvider(LocalBringIntoViewSpec provides rememberPeekOnFocus(sideGap)) {
            LazyRow(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(posterHeight)
                    .shelfFocus(spot),
                state = listState,
                contentPadding = PaddingValues(horizontal = sideGap),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (loops) {
                    items(Int.MAX_VALUE, key = { it }, contentType = { "card" }) { virtualIndex ->
                        val item = items[virtualIndex % items.size]
                        MediaCard(
                            item, posterHeight, changesBackdrop, context,
                            onClick = {
                                spot.openedId = item.mediaItem.id
                                item.onclick()
                            },
                            modifier = Modifier.cardFocus(spot, item.mediaItem.id, virtualIndex % items.size, isReturn = virtualIndex == returnCard),
                        )
                    }
                } else {
                    itemsIndexed(once, key = { _, item -> item.mediaItem.id }, contentType = { _, _ -> "card" }) { index, item ->
                        MediaCard(
                            item, posterHeight, changesBackdrop, context,
                            onClick = {
                                spot.openedId = item.mediaItem.id
                                item.onclick()
                            },
                            modifier = Modifier.cardFocus(spot, item.mediaItem.id, index, isReturn = index == returnCard),
                        )
                    }
                }
            }
        }
    }
}

/**
 * A shelf of [items] sized to how many there are: under [MediaRowDefaults.WrapBelow] they wrap
 * onto as many lines as they need ([WrappedShelf]); more, and they're one looping row
 * ([StandardRow], which repeats its cards round and round: right for a full shelf, odd for three).
 */
@Composable
fun MediaShelf(
    title: String,
    items: List<InteractiveMediaItem>,
    modifier: Modifier = Modifier,
    posterHeight: Dp = MediaRowDefaults.PosterHeight,
    sideGap: Dp = MediaRowDefaults.SideGap,
    changesBackdrop: Boolean = true,
) {
    if (items.size < MediaRowDefaults.WrapBelow) {
        WrappedShelf(title, items, modifier, posterHeight, sideGap, changesBackdrop)
    } else {
        StandardRow(title, items, modifier, posterHeight, sideGap, changesBackdrop)
    }
}

/** A titled shelf whose [items] wrap onto new lines, each card once. For a few items (see [MediaShelf]). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun WrappedShelf(
    title: String,
    items: List<InteractiveMediaItem>,
    modifier: Modifier = Modifier,
    posterHeight: Dp = MediaRowDefaults.PosterHeight,
    sideGap: Dp = MediaRowDefaults.SideGap,
    changesBackdrop: Boolean = true,
) {
    if (items.isEmpty()) return
    val context = LocalContext.current.applicationContext
    val spot = rememberShelfSpot()
    // The card to go back to, read once, as the shelf comes on screen.
    val returnId = remember { spot.openedId }
    LaunchedEffect(Unit) {
        if (returnId != null && items.any { item -> item.mediaItem.id == returnId }) {
            spot.requester.requestWhenReady()
            spot.requester.requestFocus() // past focusRestorer, see rememberReturnCard
            spot.openedId = null
        }
    }
    Column(modifier) {
        ShelfTitle(title, sideGap)
        FlowRow(
            modifier = Modifier.fillMaxWidth().padding(horizontal = sideGap).shelfFocus(spot),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            items.forEachIndexed { index, item ->
                MediaCard(
                    item, posterHeight, changesBackdrop, context,
                    onClick = {
                        spot.openedId = item.mediaItem.id
                        item.onclick()
                    },
                    modifier = Modifier.cardFocus(spot, item.mediaItem.id, index, isReturn = item.mediaItem.id == returnId),
                )
            }
        }
    }
}

/**
 * One item as a focusable card: the D-pad can land on it (a plain Box/image can't take focus, so
 * down from the bar had nowhere to go). Grows and gets a white edge when focused.
 */
@Composable
private fun MediaCard(
    item: InteractiveMediaItem,
    posterHeight: Dp,
    changesBackdrop: Boolean,
    context: Context,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val mediaItem = item.mediaItem
    var isFocused by remember { mutableStateOf(false) }
    // Its glass, like SpotlightCard's: its own blur source, and for older Android its picture and
    // where it's drawn. The picture is only loaded while expanded (null, no load, otherwise).
    val cardHaze = remember { HazeState() }
    val cardFrame = rememberGlassFrame()
    val cardPicture = rememberRemoteBitmap(mediaItem.artwork.wide.takeIf { isFocused }, maxWidth = 320, maxHeight = 180, context = context)
    // Focused: 16:9 at the row's height; otherwise a 2:3 poster.
    val targetWidth = if (isFocused) posterHeight * (16f / 9f) else posterHeight * (2f / 3f)

    Surface(
        // A fixed size, not the picture's: a card whose image is missing or still loading keeps
        // its shape (it used to collapse to a sliver that stole focus from the row above).
        modifier = modifier
            .size(width = targetWidth, height = posterHeight)
            .then(if (changesBackdrop) Modifier.showsInBackdrop(mediaItem.id, mediaItem.artwork.tall) else Modifier)
            .onFocusChanged { isFocused = it.isFocused },
        onClick = onClick,
        shape = ClickableSurfaceDefaults.shape(RoundedCornerShape(8.dp)),
        scale = ClickableSurfaceDefaults.scale(focusedScale = 1.05f),
        border = ClickableSurfaceDefaults.border(
            focusedBorder = Border(BorderStroke(3.dp, Color.White), shape = RoundedCornerShape(8.dp)),
        ),
        colors = ClickableSurfaceDefaults.colors(containerColor = Color.Transparent, focusedContainerColor = Color.Transparent),
    ) {
        RemoteImage(
            if (isFocused) mediaItem.artwork.wide else mediaItem.artwork.tall,
            contentScale = ContentScale.FillBounds,
            contentDescription = mediaItem.name,
            modifier = Modifier
                .fillMaxSize()
                .hazeSource(cardHaze)
                .glassFrame(cardFrame),
        )
        // Expanded (focused): a mini spotlight, the title on a glass panel like the big cards'.
        if (isFocused) {
            // Badges style: rating, resolution and HDR, small, in the top corner. (The text style
            // has no room on a card this small; its line is on the spotlight cards.)
            (item.facts as? CardFacts.Badges)?.let {
                MediaBadgeRow(it.badges, height = 14.dp, modifier = Modifier.align(Alignment.TopEnd).padding(6.dp))
            }
            // Made here, in the Surface's box, so align() works (the provider's content isn't a box).
            // As wide as the title, up to 70% of the card (then the title ellipsizes).
            val panel = Modifier
                .align(Alignment.BottomStart)
                .padding(start = 6.dp, bottom = 6.dp)
                .widthIn(max = targetWidth * 0.7f)
            ProvideGlassBackground(cardPicture, cardFrame) {
                GlassCard(
                    hazeState = cardHaze,
                    modifier = panel,
                    contentPadding = 6.dp,
                    blurRadius = 8.dp,
                    shape = RoundedCornerShape(4.dp),
                    // The spotlight's darker shade: white text stays readable on any picture.
                    tint = LocalGlassColors.current.shade(0.4f),
                ) {
                    Text(
                        mediaItem.name,
                        // The display font (displaySmall: Bebas Neue) at a small size: body-small + 3sp.
                        style = MaterialTheme.typography.displaySmall.copy(
                            fontSize = (MaterialTheme.typography.bodySmall.fontSize.value + 3).sp,
                            lineHeight = (MaterialTheme.typography.bodySmall.lineHeight.value + 3).sp,
                        ),
                        color = LocalGlassColors.current.onGlass,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

/**
 * One spotlight card: the backdrop, and its title, facts and overview on a glass panel. Grows no
 * bigger when focused; the white edge shows it.
 */
@Composable
private fun SpotlightCard(
    item: InteractiveMediaItem,
    size: DpSize,
    context: Context,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    focusRequester: FocusRequester? = null,
    onFocused: () -> Unit = {},
) {
    val mediaItem = item.mediaItem
    // Given a requester, this card takes focus once it's on screen: after a frame, since a lazy
    // item is composed during the row's layout, before it's placed.
    if (focusRequester != null) {
        LaunchedEffect(focusRequester) {
            withFrameNanos { }
            if (focusRequester.requestFocus()) onFocused()
        }
    }
    // The card's own glass source: the title panel blurs this card's picture, not the screen's
    // background behind the whole row.
    val cardHaze = remember { HazeState() }
    // Older Android (the SHIELD) can't blur live: glass there blurs a copy of a picture instead.
    // Give it this card's picture (small: it's only blurred) and where it's drawn, so the panel
    // shows the card's picture rather than the screen's background.
    val cardFrame = rememberGlassFrame()
    val cardPicture = rememberRemoteBitmap(mediaItem.artwork.backdrop, maxWidth = 480, maxHeight = 270, context = context)
    // A TV Surface, not a Box: it's what takes focus and clicks (a Box has no onClick/border/scale),
    // and its content is a BoxScope, so children can still align().
    Surface(
        modifier = modifier
            .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
            .size(size)
            .showsInBackdrop(mediaItem.id, mediaItem.artwork.wide),
        onClick = onClick,
        shape = ClickableSurfaceDefaults.shape(RoundedCornerShape(8.dp)),
        // No growing on focus: the border alone shows it (TV Surface scales to 1.1 by default).
        scale = ClickableSurfaceDefaults.scale(focusedScale = 1f),
        border = ClickableSurfaceDefaults.border(
            focusedBorder = Border(BorderStroke(3.dp, Color.White), shape = RoundedCornerShape(8.dp)),
        ),
        colors = ClickableSurfaceDefaults.colors(containerColor = Color.Transparent, focusedContainerColor = Color.Transparent),
    ) {
        RemoteImage(
            mediaItem.artwork.backdrop,
            contentDescription = mediaItem.name,
            modifier = Modifier
                .fillMaxSize()
                .hazeSource(cardHaze)
                .glassFrame(cardFrame),
        )

        // Android 13+ blurs the card's picture live (cardHaze); older Android blurs cardPicture.
        // Until that has loaded the panel is tint only (not the screen's background, then a jump).
        val panel = Modifier
            .align(Alignment.BottomStart)
            .fillMaxWidth(.7f)
            .padding(start = 8.dp, bottom = 8.dp)
        ProvideGlassBackground(cardPicture, cardFrame) {
            GlassCard(
                hazeState = cardHaze,
                modifier = panel,
                contentPadding = 16.dp,
                spacing = 4.dp,
                shape = RoundedCornerShape(4.dp),
                // A darker shade of the picture's colour, not the default lightening tint: white text
                // stays readable over a bright patch (the SHIELD's blurred copy washed it out).
                tint = LocalGlassColors.current.shade(0.4f),
            ) {
                val ink = LocalGlassColors.current.onGlass
                Text(mediaItem.name, style = MaterialTheme.typography.displaySmall, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis)

                // The presenter's facts: one line of text, or badges + the rest.
                CardFactsRow(item.facts, color = ink)

                val description = mediaItem.overview ?: mediaItem.tagline
                if (description != null) {
                    Text(description, style = MaterialTheme.typography.bodyMedium, color = ink, maxLines = 3, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}
