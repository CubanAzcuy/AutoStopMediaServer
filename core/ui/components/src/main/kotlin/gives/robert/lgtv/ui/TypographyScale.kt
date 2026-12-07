package gives.robert.lgtv.ui

import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.sp
import androidx.tv.material3.Typography

/** Returns the same typography with every text size reduced by [points] (sp). */
fun Typography.shrinkBy(points: Float): Typography {
    fun TextStyle.shrink(): TextStyle =
        // A TextUnit with no size has a NaN value; leave those styles alone.
        if (fontSize.value.isNaN()) this else copy(fontSize = (fontSize.value - points).sp)
    return copy(
        displayLarge = displayLarge.shrink(),
        displayMedium = displayMedium.shrink(),
        displaySmall = displaySmall.shrink(),
        headlineLarge = headlineLarge.shrink(),
        headlineMedium = headlineMedium.shrink(),
        headlineSmall = headlineSmall.shrink(),
        titleLarge = titleLarge.shrink(),
        titleMedium = titleMedium.shrink(),
        titleSmall = titleSmall.shrink(),
        bodyLarge = bodyLarge.shrink(),
        bodyMedium = bodyMedium.shrink(),
        bodySmall = bodySmall.shrink(),
        labelLarge = labelLarge.shrink(),
        labelMedium = labelMedium.shrink(),
        labelSmall = labelSmall.shrink(),
    )
}
