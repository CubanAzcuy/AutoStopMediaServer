package gives.robert.lgtv.feature.gallery.impl

import android.view.KeyEvent
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.nativeKeyCode
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.AppTextStyles
import gives.robert.lgtv.ui.GoogleFonts
import gives.robert.lgtv.ui.TextSpec
import gives.robert.lgtv.ui.appTypography
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.GlassButton
import gives.robert.lgtv.ui.glass.GlassStyle
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.glassPill
import gives.robert.lgtv.ui.glass.hazeGlass
import java.util.Locale

/** A font the screen can pick: its name, the family, and how to write it in code. */
private class FontChoice(val name: String, val family: FontFamily, val code: String)

/** The fonts every Android device has, then the Google Fonts (downloaded on first use). */
private val FontChoices: List<FontChoice> = listOf(
    FontChoice("Default", FontFamily.Default, "FontFamily.Default"),
    FontChoice("Serif", FontFamily.Serif, "FontFamily.Serif"),
    FontChoice("Mono", FontFamily.Monospace, "FontFamily.Monospace"),
    FontChoice("Cursive", FontFamily.Cursive, "FontFamily.Cursive"),
) + GoogleFonts.all.map { (name, family) -> FontChoice(name, family, "GoogleFonts.${name.replace(" ", "")}") }

/** The weights the Weight row cycles through. Null keeps each style's own weight. */
private val Weights: List<Pair<String, FontWeight?>> = listOf(
    "Default" to null,
    "Light" to FontWeight.Light,
    "Regular" to FontWeight.Normal,
    "Medium" to FontWeight.Medium,
    "SemiBold" to FontWeight.SemiBold,
    "Bold" to FontWeight.Bold,
    "Black" to FontWeight.Black,
)

/** The categories, as [appTypography] takes them. */
private enum class TypeCategory(val label: String) { Title("Title"), Subtitle("Subtitle"), Body("Body"), Buttons("Buttons"), Metadata("Metadata") }

/** One category's settings, by index into [FontChoices] and [Weights]. */
private data class CategoryStyle(
    val font: Int,
    val weight: Int = 0,
    val sizeDelta: Float = 0f,
    val letterSpacing: Float = 0f,
    val lineHeightDelta: Float = 0f,
) {
    fun spec() = TextSpec(FontChoices[font].family, Weights[weight].second, sizeDelta, letterSpacing, lineHeightDelta)

    /** One line for the category list: font plus any changes. */
    fun summary(): String = listOfNotNull(
        FontChoices[font].name,
        Weights[weight].takeIf { weight != 0 }?.first,
        sizeDelta.takeIf { it != 0f }?.let { "${signed(it, 0)}sp" },
        letterSpacing.takeIf { it != 0f }?.let { "${signed(it, 2)}em" },
        lineHeightDelta.takeIf { it != 0f }?.let { "lh ${signed(it, 0)}" },
    ).joinToString(" · ")

    /** This style as a `TextSpec(...)` call, leaving out defaults. */
    fun code(): String = listOfNotNull(
        FontChoices[font].code,
        Weights[weight].takeIf { weight != 0 }?.let { "weight = FontWeight.${it.first}" },
        sizeDelta.takeIf { it != 0f }?.let { "sizeDelta = ${formatted(it, 0)}f" },
        letterSpacing.takeIf { it != 0f }?.let { "letterSpacing = ${formatted(it, 2)}f" },
        lineHeightDelta.takeIf { it != 0f }?.let { "lineHeightDelta = ${formatted(it, 0)}f" },
    ).joinToString(", ", prefix = "TextSpec(", postfix = ")")
}

private fun formatted(value: Float, decimals: Int) = String.format(Locale.US, "%.${decimals}f", value)
private fun signed(value: Float, decimals: Int) = (if (value > 0) "+" else "") + formatted(value, decimals)

/** The screen starts from the app's own styles ([AppTextStyles]). */
private fun TextSpec.toStyle() = CategoryStyle(
    font = FontChoices.indexOfFirst { it.family == font }.coerceAtLeast(0),
    weight = Weights.indexOfFirst { it.second == weight }.coerceAtLeast(0),
    sizeDelta = sizeDelta,
    letterSpacing = letterSpacing,
    lineHeightDelta = lineHeightDelta,
)

private val StartingStyles = mapOf(
    TypeCategory.Title to AppTextStyles.title.toStyle(),
    TypeCategory.Subtitle to AppTextStyles.subtitle.toStyle(),
    TypeCategory.Body to AppTextStyles.body.toStyle(),
    TypeCategory.Buttons to AppTextStyles.buttons.toStyle(),
    TypeCategory.Metadata to AppTextStyles.metadata.toStyle(),
)

/**
 * Typography playground with a two-level menu on the left and a live sample on the right.
 *
 * Level 1 lists All and the five categories with their current settings; OK opens one.
 * Level 2 has the category's size, weight, letter spacing and line height (LEFT/RIGHT change them),
 * then its font list (focus previews a font, OK picks it). BACK returns to level 1.
 * "All" sets one font for every category. The code for the result is shown under the sample.
 */
@Composable
internal fun TypographyDemo() {
    var styles by remember { mutableStateOf(StartingStyles) }
    // null: level 1. Otherwise the category being edited; All is the null-category "All" row.
    var editing by remember { mutableStateOf<TypeCategory?>(null) }
    var editingAll by remember { mutableStateOf(false) }
    var lastRow by remember { mutableStateOf(0) }
    // A font being previewed (focused in the list, not picked yet).
    var preview by remember { mutableStateOf<Int?>(null) }

    val inLevel2 = editing != null || editingAll
    BackHandler(enabled = inLevel2) {
        editing = null
        editingAll = false
        preview = null
    }

    // What the sample shows: the picks, with the previewed font swapped in.
    fun shown(category: TypeCategory): CategoryStyle {
        val style = styles.getValue(category)
        return if (preview != null && (editingAll || editing == category)) style.copy(font = preview!!) else style
    }

    GeometricBackground { hazeState ->
        Row(
            modifier = Modifier.fillMaxSize().padding(horizontal = 48.dp, vertical = 27.dp),
            horizontalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            GlassPanel(hazeState, Modifier.width(270.dp).fillMaxHeight()) { input ->
                when {
                    editingAll -> CategoryEditor(
                        title = "All",
                        style = null,
                        selectedFont = styles.values.map { it.font }.distinct().singleOrNull() ?: -1,
                        input = input,
                        onPreview = { preview = it },
                        onChange = {},
                        onPickFont = { font -> styles = styles.mapValues { it.value.copy(font = font) } },
                    )
                    editing != null -> {
                        val category = editing!!
                        CategoryEditor(
                            title = category.label,
                            style = styles.getValue(category),
                            selectedFont = styles.getValue(category).font,
                            input = input,
                            onPreview = { preview = it },
                            onChange = { changed -> styles = styles + (category to changed) },
                            onPickFont = { font -> styles = styles + (category to styles.getValue(category).copy(font = font)) },
                        )
                    }
                    else -> CategoryMenu(
                        styles = styles,
                        focusRow = lastRow,
                        input = input,
                        onOpen = { row ->
                            lastRow = row
                            preview = null
                            if (row == 0) editingAll = true else editing = TypeCategory.entries[row - 1]
                        },
                    )
                }
            }
            Column(
                modifier = Modifier.weight(1f).fillMaxHeight(),
                verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
            ) {
                val typography = appTypography(
                    title = shown(TypeCategory.Title).spec(),
                    subtitle = shown(TypeCategory.Subtitle).spec(),
                    body = shown(TypeCategory.Body).spec(),
                    buttons = shown(TypeCategory.Buttons).spec(),
                    metadata = shown(TypeCategory.Metadata).spec(),
                )
                MaterialTheme(typography = typography) {
                    TypeSample(hazeState)
                }
                Text(
                    "appTypography(\n" + TypeCategory.entries.joinToString("") {
                        "    ${it.name.lowercase()} = ${styles.getValue(it).code()},\n"
                    } + ")",
                    style = MaterialTheme.typography.labelSmall,
                    fontFamily = FontFamily.Monospace,
                    fontSize = 10.sp,
                    letterSpacing = TextUnit.Unspecified,
                    color = LocalGlassColors.current.onGlass.copy(alpha = 0.7f),
                )
            }
        }
    }
}

/** The left glass panel. */
@Composable
private fun GlassPanel(hazeState: HazeState, modifier: Modifier, content: @Composable (HazeInput) -> Unit) {
    val input = remember(hazeState) { HazeInput.Sources(hazeState) }
    val colors = LocalGlassColors.current
    val shape = RoundedCornerShape(20.dp)
    Column(
        modifier = modifier
            .hazeGlass(input, GlassStyle.regular.then { shape(shape); tint(colors.tint(0.12f)); blurRadius(12.dp); border(1.dp, Color.White.copy(alpha = 0.2f)) })
            .padding(10.dp),
    ) { content(input) }
}

/** Level 1: All, then each category with its settings. OK opens it. */
@Composable
private fun CategoryMenu(styles: Map<TypeCategory, CategoryStyle>, focusRow: Int, input: HazeInput, onOpen: (Int) -> Unit) {
    val focus = remember { FocusRequester() }
    PanelHeading("Typography")
    val rows = remember(styles) {
        listOf("All" to "One font for everything") + TypeCategory.entries.map { it.label to styles.getValue(it).summary() }
    }
    LazyColumn(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        itemsIndexed(rows, key = { _, row -> row.first }, contentType = { _, _ -> "category" }) { index, (label, detail) ->
            MenuRow(
                label = label,
                detail = detail,
                input = input,
                modifier = if (index == focusRow) Modifier.focusRequester(focus) else Modifier,
                onClick = { onOpen(index) },
            )
        }
    }
    // Coming back from level 2 lands on the category that was open.
    SideEffect(Unit) { runCatching { focus.requestFocus() } }
}

/**
 * Level 2: one category's adjusters, then its fonts. [style] null means "All": fonts only.
 * Focusing a font previews it ([onPreview]); OK picks it ([onPickFont]). Focusing an adjuster ends the preview.
 */
@Composable
private fun CategoryEditor(
    title: String,
    style: CategoryStyle?,
    selectedFont: Int,
    input: HazeInput,
    onPreview: (Int?) -> Unit,
    onChange: (CategoryStyle) -> Unit,
    onPickFont: (Int) -> Unit,
) {
    val firstRow = remember { FocusRequester() }
    PanelHeading("‹  $title")
    LazyColumn(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        if (style != null) {
            item(key = "size", contentType = "adjuster") {
                AdjustRow("Size", "${signed(style.sizeDelta, 0)} sp", input, Modifier.focusRequester(firstRow), onFocused = { onPreview(null) },
                    onStep = { onChange(style.copy(sizeDelta = (style.sizeDelta + it).coerceIn(-12f, 24f))) })
            }
            item(key = "weight", contentType = "adjuster") {
                AdjustRow("Weight", Weights[style.weight].first, input, onFocused = { onPreview(null) },
                    onStep = { onChange(style.copy(weight = (style.weight + it.toInt()).mod(Weights.size))) })
            }
            item(key = "spacing", contentType = "adjuster") {
                AdjustRow("Spacing", "${signed(style.letterSpacing, 2)} em", input, onFocused = { onPreview(null) },
                    onStep = { onChange(style.copy(letterSpacing = ((style.letterSpacing + it * 0.01f) * 100).let { hundredths -> Math.round(hundredths) / 100f }.coerceIn(-0.1f, 0.3f))) })
            }
            item(key = "line height", contentType = "adjuster") {
                AdjustRow("Line height", "${signed(style.lineHeightDelta, 0)} sp", input, onFocused = { onPreview(null) },
                    onStep = { onChange(style.copy(lineHeightDelta = (style.lineHeightDelta + it).coerceIn(-12f, 24f))) })
            }
        }
        item(key = "font-heading", contentType = "heading") { PanelHeading("Font", small = true) }
        itemsIndexed(FontChoices, key = { _, choice -> "font-${choice.name}" }, contentType = { _, _ -> "font" }) { index, choice ->
            FontRow(
                choice = choice,
                selected = index == selectedFont,
                input = input,
                modifier = if (style == null && index == maxOf(selectedFont, 0)) Modifier.focusRequester(firstRow) else Modifier,
                onFocused = { onPreview(index) },
                onClick = { onPickFont(index) },
            )
        }
    }
    SideEffect(Unit) { runCatching { firstRow.requestFocus() } }
}

@Composable
private fun PanelHeading(text: String, small: Boolean = false) {
    Text(
        text,
        style = if (small) MaterialTheme.typography.labelSmall else MaterialTheme.typography.titleSmall,
        color = LocalGlassColors.current.onGlass.copy(alpha = if (small) 0.7f else 1f),
        modifier = Modifier.padding(start = 10.dp, top = if (small) 10.dp else 4.dp, bottom = 6.dp),
    )
}

/** A level 1 row: label, and the category's settings under it. */
@Composable
private fun MenuRow(label: String, detail: String, input: HazeInput, modifier: Modifier, onClick: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(12.dp)
    val color = LocalGlassColors.current.onGlass
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .onFocusChanged { focused = it.isFocused }
            .clickable(onClick = onClick)
            .glassPill(input, selected = false, focused = focused, shape = shape)
            .padding(horizontal = 12.dp, vertical = 8.dp),
    ) {
        Text(label, style = MaterialTheme.typography.titleSmall, color = color)
        Text(detail, fontSize = 11.sp, color = color.copy(alpha = 0.7f), maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** A level 2 adjuster: label and value; while focused, LEFT/RIGHT step the value by -1/+1. */
@Composable
private fun AdjustRow(
    label: String,
    value: String,
    input: HazeInput,
    modifier: Modifier = Modifier,
    onFocused: () -> Unit,
    onStep: (Float) -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(12.dp)
    val color = LocalGlassColors.current.onGlass
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .onFocusChanged {
                focused = it.isFocused
                if (it.isFocused) onFocused()
            }
            .onPreviewKeyEvent { event ->
                if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                when (event.key.nativeKeyCode) {
                    KeyEvent.KEYCODE_DPAD_LEFT -> { onStep(-1f); true }
                    KeyEvent.KEYCODE_DPAD_RIGHT -> { onStep(1f); true }
                    else -> false
                }
            }
            .focusable()
            .glassPill(input, selected = false, focused = focused, shape = shape)
            .padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = MaterialTheme.typography.titleSmall, color = color, modifier = Modifier.weight(1f))
        Text(if (focused) "‹  $value  ›" else value, fontSize = 13.sp, color = color.copy(alpha = if (focused) 1f else 0.8f))
    }
}

/** A font in the list, its name drawn in that font. Focus previews it; OK picks it. */
@Composable
private fun FontRow(choice: FontChoice, selected: Boolean, input: HazeInput, modifier: Modifier, onFocused: () -> Unit, onClick: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(12.dp)
    Text(
        (if (selected) "✓  " else "") + choice.name,
        fontFamily = choice.family,
        fontSize = 15.sp,
        letterSpacing = GoogleFonts.letterSpacing(choice.family) ?: TextUnit.Unspecified,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        color = LocalGlassColors.current.onGlass,
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .onFocusChanged {
                focused = it.isFocused
                if (it.isFocused) onFocused()
            }
            .clickable(onClick = onClick)
            .glassPill(input, selected = selected, focused = focused, shape = shape)
            .padding(horizontal = 12.dp, vertical = 7.dp),
    )
}

/** A slice of a real screen: one line per category, then buttons. */
@Composable
private fun TypeSample(hazeState: HazeState) {
    val color = LocalGlassColors.current.onGlass
    val type = MaterialTheme.typography
    Column(horizontalAlignment = Alignment.Start, verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
        Text("Setup Server", style = type.displaySmall, color = color)
        Text("Dune: Part Two", style = type.headlineMedium, color = color)
        Text("Continue watching · Season 2", style = type.titleMedium, color = color)
        Text(
            "Paul Atreides unites with Chani and the Fremen while seeking revenge against the conspirators " +
                "who destroyed his family.",
            style = type.bodyMedium,
            color = color.copy(alpha = 0.85f),
        )
        Text("4K · DOLBY VISION · ATMOS · 2024 · 2H 46M · PG-13", style = type.labelSmall, color = color.copy(alpha = 0.75f))
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.padding(top = 8.dp)) {
            GlassButton(label = "Play", hazeState = hazeState, onClick = {})
            GlassButton(label = "Resume 1:12:04", hazeState = hazeState, onClick = {})
            GlassButton(label = "Trailer", hazeState = hazeState, onClick = {})
        }
    }
}
