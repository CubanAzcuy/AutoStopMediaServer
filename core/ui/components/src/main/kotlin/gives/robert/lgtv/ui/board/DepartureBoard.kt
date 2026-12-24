package gives.robert.lgtv.ui.board

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.glass.GlassStyle
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.hazeGlass
import kotlinx.coroutines.delay
import kotlin.math.floor
import kotlin.random.Random
import kotlin.time.Duration.Companion.milliseconds

/** Board colours. */
private val Frame = Color(0xFFE6E4EA)

private val FrameEdge = Color(0xFF8C8794)

private val Panel = Color(0xFF151515)

private val Tile = Color(0xFF2E2E2E)

private val TileText = Color(0xFFDADADA)

private val TileSplit = Color(0xFF0E0E0E)

private val LedPanel = Color(0xFF120D10)

private val LedOrange = Color(0xFFFF8A1F)

private val LedRed = Color(0xFFFF2D2D)

/** The board is designed at this width; at any other width everything scales with it. */
private val DesignWidth = 760.dp

private const val KANA = "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン駅線発車番"

private const val LATIN = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

/*
 * A departure board like the ones on Tokyo train platforms (laid out after the "発車ごあんない"
 * board watch, lettered like the old split-flap boards): a light frame, and a dark panel with
 * "行先: destination" over a message line. The changing text flips to new text character by
 * character, drawn as black-and-white split-flap tiles or as LED dots ([BoardStyle]). The fixed text (発車ごあんない, the platform number and 行先)
 * is in [accent], the server's colour.
 */

/** How the board draws its changing text. */
enum class BoardStyle {
    /** Orange and red LED dot-matrix letters on a black panel. */
    Led,

    /** Off-white letters on dark split-flap tiles, like the old flip boards. */
    Flap,
}

/** Accent colours for each server, for the board's fixed text. */
object BoardAccent {
    val Jellyfin = Color(0xFFAA5CC3)
    val Plex = Color(0xFFE5A00D)
}

/** The board's outer frame. */
enum class BoardFrame {
    /** Light grey, like the watch. */
    Solid,

    /** Translucent glass over whatever is behind the board (needs a HazeState). */
    Glass,
}

/** How the platform number ("1") is drawn, in the accent colour. */
enum class BadgeStyle {
    /** White number on an accent box. */
    Filled,

    /** Accent number inside an accent outline. */
    Outline,

    /** Just the accent number. */
    Plain,
}

/**
 * The board's fixed words in one language: the [header], the [destinationLabel] before the
 * destination, and whether the text needs [wideCells] (full-width tiles for Japanese; narrower
 * tiles suit Latin letters).
 */
data class BoardText(val header: String, val destinationLabel: String, val wideCells: Boolean) {
    companion object {
        val Japanese = BoardText(header = "発車ごあんない", destinationLabel = "行先:", wideCells = true)
        val English = BoardText(header = "Departures", destinationLabel = "To:", wideCells = false)
    }
}

/**
 * How big a board may get. The board scales from its width (the height follows), so a size is a
 * cap on the width: `widthIn(max = …)`. In a space narrower than the cap (a half-screen panel) it
 * still shrinks to fit; it never grows past the cap.
 *
 * | size   | max width | use                                          |
 * |--------|-----------|----------------------------------------------|
 * | Small  | 420dp     | corner loading indicator over a screen       |
 * | Medium | 560dp     | centred on an empty screen                   |
 * | Large  | 760dp     | the design size, 1:1 (the board as the hero) |
 * | Fill   | none      | as wide as its space (e.g. a panel)          |
 */
enum class BoardSize(val maxWidth: Dp) {
    Small(420.dp),
    Medium(560.dp),
    Large(DesignWidth),
    Fill(Dp.Unspecified),
    ;

    /** This size as a modifier; nothing for [Fill]. */
    internal fun modifier(): Modifier = if (maxWidth == Dp.Unspecified) Modifier else Modifier.widthIn(max = maxWidth)
}

/**
 * The board: "行先: destination" on the first line, the message under it. Both flip to new text
 * whenever they change, in [style]. [accent] colours the fixed text, the platform badge and the
 * destination. It scales to the width it's given (designed at 760dp), so it works as a small
 * corner loading indicator too. Uses the device font, so Japanese renders (the app's Google Fonts
 * are Latin only).
 *
 * [frame] Glass needs [hazeState], the glass source behind the board. [size] caps how wide (and
 * so how big) it gets; padding in [modifier] stays outside that cap.
 */
@Composable
fun DepartureBoard(
    destination: String,
    message: String,
    accent: Color,
    modifier: Modifier = Modifier,
    size: BoardSize = BoardSize.Fill,
    style: BoardStyle = BoardStyle.Flap,
    frame: BoardFrame = BoardFrame.Solid,
    badge: BadgeStyle = BadgeStyle.Filled,
    platform: String = "1",
    text: BoardText = BoardText.Japanese,
    hazeState: HazeState? = null,
) {
    BoxWithConstraints(modifier.then(size.modifier())) {
        // Everything is sized in design units: 1 unit is 1dp at the design width.
        val designScale = maxWidth / DesignWidth
        fun designDp(designUnits: Float) = (designUnits * designScale).dp
        fun designSp(designUnits: Float) = (designUnits * designScale).sp
        val led = style == BoardStyle.Led
        val glass = frame == BoardFrame.Glass && hazeState != null
        val shape = RoundedCornerShape(designDp(10f))
        val input = remember(hazeState) { hazeState?.let { HazeInput.Sources(it) } }
        val glassColors = LocalGlassColors.current
        // The tile rows fill the panel exactly: the board is trimmed to a whole number of tiles,
        // so no sliver of empty panel is left at the end of a row (it looked a tile short).
        // LED rows have no gap between cells (FlapText's spacing).
        val gap = if (led) 0.dp else designDp(3f)
        val pitch = cellWidthFor(with(LocalDensity.current) { designSp(30f).toDp() }, led, text.wideCells) + gap
        val rowSpace = maxWidth - designDp(22f) * 2 - designDp(16f) * 2 + gap
        val rowCells = floor(rowSpace / pitch).toInt()
        val leftover = rowSpace - pitch * rowCells
        // What's left of the first row after the label, with the row's own gap between the two (LED cells have none).
        val destinationCells = ((pitch * (rowCells - text.destinationLabel.length) - designDp(3f) + gap + 0.5.dp) / pitch).toInt().coerceAtLeast(1)
        Column(
            modifier = Modifier
                .width(maxWidth - leftover)
                .clip(shape)
                .then(
                    if (glass) Modifier.hazeGlass(input!!, GlassStyle.regular.then {
                        shape(shape)
                        tint(glassColors.tint(0.18f))
                        blurRadius(16.dp)
                        border(1.dp, Color.White.copy(alpha = 0.35f))
                    }) else Modifier.background(Frame).border(designDp(3f), FrameEdge, shape),
                )
                .padding(horizontal = designDp(22f), vertical = designDp(16f)),
            verticalArrangement = Arrangement.spacedBy(designDp(12f)),
        ) {
            // [1] 発車ごあんない
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(designDp(10f))) {
                PlatformBadge(platform, badge, accent, size = designDp(32f), fontSize = designSp(22f), corner = designDp(4f), stroke = designDp(2.5f))
                Text(text.header, color = accent, fontSize = designSp(28f), fontWeight = FontWeight.Bold, fontFamily = FontFamily.Default)
            }
            // The dark panel: 行先 and the destination, then the message.
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(designDp(4f)))
                    .background(if (led) LedPanel else Panel)
                    .padding(horizontal = designDp(16f), vertical = designDp(14f)),
                verticalArrangement = Arrangement.spacedBy(designDp(10f)),
            ) {
                // Both rows use the same tile size, so the tiles line up in one grid.
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(designDp(3f)), verticalAlignment = Alignment.CenterVertically) {
                    // 行先: on its own tiles in the accent colour; it never changes.
                    FlapText(text.destinationLabel, fontSize = designSp(30f), style = style, color = accent, gap = designDp(3f), ledPitch = designDp(3f), wide = text.wideCells)
                    FlapText(
                        destination, fontSize = designSp(30f), style = style, color = if (led) LedOrange else TileText,
                        gap = designDp(3f), ledPitch = designDp(3f), wide = text.wideCells, cells = destinationCells, modifier = Modifier.weight(1f),
                    )
                }
                FlapText(
                    message, fontSize = designSp(30f), style = style, color = if (led) LedRed else TileText,
                    gap = designDp(3f), ledPitch = designDp(3f), wide = text.wideCells, cells = rowCells.coerceAtLeast(1), modifier = Modifier.fillMaxWidth(),
                )
            }
        }
    }
}

/** The platform number, in [style]. */
@Composable
private fun PlatformBadge(number: String, style: BadgeStyle, accent: Color, size: Dp, fontSize: TextUnit, corner: Dp, stroke: Dp) {
    val shape = RoundedCornerShape(corner)
    Box(
        Modifier
            .size(size)
            .then(
                when (style) {
                    BadgeStyle.Filled -> Modifier.clip(shape).background(accent)
                    BadgeStyle.Outline -> Modifier.border(stroke, accent, shape)
                    BadgeStyle.Plain -> Modifier
                },
            ),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            number,
            color = if (style == BadgeStyle.Filled) Color.White else accent,
            fontSize = fontSize,
            fontWeight = FontWeight.Bold,
            fontFamily = FontFamily.Default,
        )
    }
}

/**
 * A [DepartureBoard] that loops through [phrases] on the message line, one every [intervalMillis].
 * The destination flips whenever [destination] changes, e.g. from 読み込み中 to the screen being loaded.
 */
@Composable
fun LoadingBoard(
    destination: String,
    phrases: List<String>,
    accent: Color,
    modifier: Modifier = Modifier,
    size: BoardSize = BoardSize.Fill,
    style: BoardStyle = LocalBoardStyle.current,
    frame: BoardFrame = BoardFrame.Solid,
    badge: BadgeStyle = BadgeStyle.Filled,
    text: BoardText = BoardText.Japanese,
    hazeState: HazeState? = null,
    intervalMillis: Long = 2_800,
) {
    var index by remember(phrases) { mutableIntStateOf(0) }
    // The loop reads the latest interval each time round, without restarting when it changes.
    val interval by rememberUpdatedState(intervalMillis)
    LaunchedEffect(phrases) {
        if (phrases.size < 2) return@LaunchedEffect
        while (true) {
            delay(interval.milliseconds)
            index = (index + 1) % phrases.size
        }
    }
    DepartureBoard(
        destination = destination,
        message = phrases.getOrElse(index) { "" },
        accent = accent,
        modifier = modifier,
        size = size,
        style = style,
        frame = frame,
        badge = badge,
        text = text,
        hazeState = hazeState,
    )
}

/**
 * Flipping text on a row of [cells] equal-width cells, one character each (as many as [text] has,
 * unless told otherwise): text longer than that is cut off, and cells past its end stay blank.
 *
 * When [text] changes, every changed cell folds shut, shows a couple of random characters, and
 * lands on the new one, staggered left to right.
 *
 * [BoardStyle.Flap]: [color] letters on dark split-flap tiles, [gap] apart. [BoardStyle.Led]:
 * [color] letters broken into LED dots [ledPitch] apart, no tiles.
 */
@Composable
fun FlapText(
    text: String,
    fontSize: TextUnit,
    modifier: Modifier = Modifier,
    style: BoardStyle = BoardStyle.Flap,
    color: Color = if (style == BoardStyle.Led) LedOrange else TileText,
    gap: Dp = 3.dp,
    ledPitch: Dp = 3.dp,
    wide: Boolean = true,
    cells: Int = text.length,
    staggerMillis: Long = 45,
) {
    val led = style == BoardStyle.Led
    val letterSize = with(LocalDensity.current) { fontSize.toDp() }
    val cellWidth = cellWidthFor(letterSize, led, wide)
    val spacing = if (led) 0.dp else gap
    Box(modifier) {
        Row(
            Modifier.then(if (led) Modifier.ledDots(pitch = ledPitch) else Modifier),
            horizontalArrangement = Arrangement.spacedBy(spacing),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            for (cell in 0 until cells) {
                FlapCell(
                    text.getOrElse(cell) { ' ' }, fontSize, cellWidth, height = letterSize * 1.35f,
                    delayMillis = staggerMillis * cell, tiles = !led, color = color,
                )
            }
        }
    }
}

/**
 * How wide one tile is for letters [letterSize] tall: every tile the same, like a real board's even tiles.
 * Full width for Japanese ([wide]), narrower for Latin letters; LED dots sit a little tighter.
 */
private fun cellWidthFor(letterSize: Dp, led: Boolean, wide: Boolean): Dp = letterSize * when {
    wide -> if (led) 1.02f else 1.12f
    else -> if (led) 0.6f else 0.72f
}

/** One cell. With [tiles], a dark tile with a split line across the middle behind the character. */
@Composable
private fun FlapCell(target: Char, fontSize: TextUnit, width: Dp, height: Dp, delayMillis: Long, tiles: Boolean, color: Color) {
    var shown by remember { mutableStateOf(target) }
    val fold = remember { Animatable(1f) }
    LaunchedEffect(target) {
        if (shown == target) return@LaunchedEffect
        delay(delayMillis.milliseconds)
        // Two random flaps, then the target.
        val pool = if (target.code >= 0x2E80 || shown.code >= 0x2E80) KANA else LATIN
        repeat(2) {
            flip(fold) { shown = pool[Random.nextInt(pool.length)] }
        }
        flip(fold) { shown = target }
    }
    Box(
        Modifier
            .width(width)
            .height(height)
            .then(
                if (!tiles) Modifier else Modifier
                    .clip(RoundedCornerShape(3.dp))
                    .background(Tile)
                    // The split between the top and bottom flap, drawn over the character.
                    .drawWithContent {
                        drawContent()
                        val splitY = size.height / 2
                        drawLine(TileSplit, Offset(0f, splitY), Offset(size.width, splitY), strokeWidth = 1.5.dp.toPx())
                    },
            ),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            shown.toString(),
            color = color,
            fontSize = fontSize,
            fontWeight = if (tiles) FontWeight.Medium else FontWeight.Bold,
            fontFamily = FontFamily.Default,
            maxLines = 1,
            softWrap = false,
            modifier = Modifier.graphicsLayer {
                scaleY = fold.value
                transformOrigin = TransformOrigin(0.5f, 0.5f)
            },
        )
    }
}

/** Folds the flap shut, swaps the character, and opens it again. */
private suspend fun flip(fold: Animatable<Float, *>, swap: () -> Unit) {
    fold.animateTo(0f, tween(55, easing = FastOutLinearInEasing))
    swap()
    fold.animateTo(1f, tween(70, easing = LinearOutSlowInEasing))
}

/**
 * Makes text look like an LED dot matrix: draws a fine grid of the panel colour over it, so
 * strokes break into dots. [pitch] is the dot spacing.
 */
fun Modifier.ledDots(pitch: Dp = 3.dp, panel: Color = LedPanel): Modifier = drawWithContent {
    drawContent()
    val step = pitch.toPx()
    val gap = step * 0.38f
    var columnX = 0f
    while (columnX < size.width) {
        drawLine(panel, Offset(columnX, 0f), Offset(columnX, size.height), strokeWidth = gap)
        columnX += step
    }
    var rowY = 0f
    while (rowY < size.height) {
        drawLine(panel, Offset(0f, rowY), Offset(size.width, rowY), strokeWidth = gap)
        rowY += step
    }
}
