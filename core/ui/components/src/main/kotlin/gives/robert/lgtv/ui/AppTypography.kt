package gives.robert.lgtv.ui

import androidx.compose.runtime.Immutable
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.tv.material3.Typography

/**
 * How one category of text looks. Everything but [font] adjusts the category's TV Material styles:
 * - [weight]: null keeps each style's own weight.
 * - [sizeDelta]: sp added to (or taken from) every size in the category.
 * - [letterSpacing]: extra em on top of the font's own extra spacing ([GoogleFonts.letterSpacing]).
 * - [lineHeightDelta]: sp added to every line height in the category.
 */
@Immutable
data class TextSpec(
    val font: FontFamily,
    val weight: FontWeight? = null,
    val sizeDelta: Float = 0f,
    val letterSpacing: Float = 0f,
    val lineHeightDelta: Float = 0f,
)

/**
 * The app's fonts, one per category. Picked in Settings → Component tests → Typography; that
 * screen starts from these and prints new values to paste here.
 */
object AppTextStyles {
    val title = TextSpec(GoogleFonts.BebasNeue, letterSpacing = 0.03f)
    val subtitle = TextSpec(GoogleFonts.Anton, weight = FontWeight.Normal, letterSpacing = 0.05f)
    val body = TextSpec(GoogleFonts.Figtree)
    val buttons = TextSpec(GoogleFonts.SpaceGrotesk, weight = FontWeight.SemiBold)
    val metadata = TextSpec(GoogleFonts.Unbounded, weight = FontWeight.SemiBold)
}

/**
 * The app's typography, set per category:
 *
 * | Category     | Styles                        | Used by                                       |
 * |--------------|-------------------------------|-----------------------------------------------|
 * | [title]      | display, headline             | screen titles, show names                     |
 * | [subtitle]   | titleLarge, Medium, Small     | section headings, "Continue watching · S2"    |
 * | [body]       | bodyLarge, bodyMedium         | synopsis, paragraphs, text fields             |
 * | [buttons]    | labelLarge, labelMedium       | glass buttons, toggle tabs, circle buttons    |
 * | [metadata]   | labelSmall, bodySmall         | badges (4K · HDR), captions, secondary lines  |
 *
 * With no arguments it's the app's own ([AppTextStyles]). MainActivity and previews use it.
 * The fonts are Google Fonts, downloaded on first use; until then (or without Play Services, as
 * in previews and screenshot tests) text shows in the default font.
 */
fun appTypography(
    title: TextSpec = AppTextStyles.title,
    subtitle: TextSpec = AppTextStyles.subtitle,
    body: TextSpec = AppTextStyles.body,
    buttons: TextSpec = AppTextStyles.buttons,
    metadata: TextSpec = AppTextStyles.metadata,
): Typography {
    val base = Typography().shrinkBy(1f)
    fun TextStyle.with(spec: TextSpec): TextStyle {
        val extra = (GoogleFonts.letterSpacing(spec.font)?.value ?: 0f) + spec.letterSpacing
        return copy(
            fontFamily = spec.font,
            fontWeight = spec.weight ?: fontWeight,
            fontSize = if (fontSize.isSp) (fontSize.value + spec.sizeDelta).coerceAtLeast(6f).sp else fontSize,
            letterSpacing = if (extra != 0f) extra.em else letterSpacing,
            lineHeight = if (lineHeight.isSp) (lineHeight.value + spec.sizeDelta + spec.lineHeightDelta).coerceAtLeast(6f).sp else lineHeight,
        )
    }
    return base.copy(
        displayLarge = base.displayLarge.with(title),
        displayMedium = base.displayMedium.with(title),
        displaySmall = base.displaySmall.with(title),
        headlineLarge = base.headlineLarge.with(title),
        headlineMedium = base.headlineMedium.with(title),
        headlineSmall = base.headlineSmall.with(title),
        titleLarge = base.titleLarge.with(subtitle),
        titleMedium = base.titleMedium.with(subtitle),
        titleSmall = base.titleSmall.with(subtitle),
        bodyLarge = base.bodyLarge.with(body),
        bodyMedium = base.bodyMedium.with(body),
        labelLarge = base.labelLarge.with(buttons),
        labelMedium = base.labelMedium.with(buttons),
        labelSmall = base.labelSmall.with(metadata),
        bodySmall = base.bodySmall.with(metadata),
    )
}
