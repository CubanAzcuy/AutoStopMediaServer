package gives.robert.lgtv.feature.moviedetails.impl

import gives.robert.lgtv.ui.badge.CommonSenseGreen
import gives.robert.lgtv.ui.badge.OwnAgeRed
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import gives.robert.lgtv.ui.glass.AddressSheet
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Button
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.commonsense.api.ContentArea
import gives.robert.lgtv.ui.badge.CommonSenseMark
import gives.robert.lgtv.ui.badge.MediaBadgeRow
import gives.robert.lgtv.ui.glass.GlassSheet
import gives.robert.lgtv.ui.glass.GlassTextField
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.onBackgroundColor
import gives.robert.lgtv.ui.shelf.CardFacts
import gives.robert.lgtv.ui.shelf.CardFactsRow
import gives.robert.lgtv.feature.moviedetails.impl.details.MovieItemInfo
import gives.robert.lgtv.feature.moviedetails.impl.details.LinkPageSheet

/** Ratings and content levels are out of this many. */
private const val SCALE = 5

/**
 * The facts line: the logos (TV-Y, 4K, HDR…), then once there's a review the Common Sense mark
 * with its age ("✓ 6+") as the last logo, then the text ("2006 · Animation"). The line is
 * focusable (a faint highlight, like the description): OK opens the breakdown, or with no review
 * yet, the sheet for linking its Common Sense page by hand. Without one it's plain text.
 */
@Composable
fun FactsLine(info: MovieItemInfo, review: CommonSenseReview?, ownAge: Int?, onCommonSense: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    // Focusable either way: OK opens the breakdown, or (no review yet) linking its page by hand.
    val focusable = Modifier
        .onFocusChanged { state -> focused = state.isFocused }
        .clickable(onClick = onCommonSense)
        // The description's focus look: a faint highlight, the text unchanged.
        .background(if (focused) Color.White.copy(alpha = 0.12f) else Color.Transparent, RoundedCornerShape(8.dp))
    FactsRow(info, review, ownAge, focusable)
}

/** The facts: logos, then the age badge (always last of the logos), then the text. Just drawn. */
@Composable
fun FactsRow(info: MovieItemInfo, review: CommonSenseReview?, ownAge: Int?, modifier: Modifier = Modifier) {
    val ink = onBackgroundColor()
    Row(
        modifier.padding(horizontal = 10.dp, vertical = 5.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val facts = info.facts
        if (facts is CardFacts.Badges) {
            MediaBadgeRow(facts.badges, height = 22.dp)
            AgeBadge(review, ownAge, ink)
            if (facts.text.isNotEmpty()) Text(facts.text, style = MaterialTheme.typography.labelLarge, color = ink, maxLines = 1)
        } else {
            AgeBadge(review, ownAge, ink)
            CardFactsRow(facts, color = ink, badgeHeight = 22.dp, textStyle = MaterialTheme.typography.labelLarge)
        }
    }
}

/**
 * The mark and the age the title suits from ("6+"): your own age when you've set one (the mark in
 * red), else Common Sense's (green; just the mark when the review gives no age). Nothing without either.
 */
@Composable
fun AgeBadge(review: CommonSenseReview?, ownAge: Int?, ink: Color) {
    if (review == null && ownAge == null) return
    val age = ownAge ?: review?.ageRecommendation
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        CommonSenseMark(size = 22.dp, checkColor = ink, ringColor = if (ownAge != null) OwnAgeRed else CommonSenseGreen)
        age?.let { Text("$it+", style = MaterialTheme.typography.labelLarge, color = ink) }
    }
}

/** The breakdown: age, verdict, the three ratings, then how much of each content area. BACK closes. */
@Composable
fun CommonSenseSheet(review: CommonSenseReview, onDismiss: () -> Unit) {
    GlassSheet(onDismiss) {
        val ink = LocalGlassColors.current.onGlass
        val focus = remember { FocusRequester() }
        Text("Common Sense Media", style = MaterialTheme.typography.headlineSmall, color = ink)
        Text(headlineOf(review), style = MaterialTheme.typography.titleMedium, color = ink.copy(alpha = 0.85f))
        Spacer(Modifier.height(12.dp))
        // Focusable and scrolling, so the sheet has somewhere for focus to be and the D-pad reaches the end.
        Column(
            Modifier.focusRequester(focus).focusable().verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            review.verdict?.let { verdict -> Text(verdict, style = MaterialTheme.typography.bodyLarge, color = ink) }
            Spacer(Modifier.height(4.dp))
            review.overallRating?.let { rating -> LevelLine("Common Sense rating", rating) }
            review.parentsSay?.let { rating -> LevelLine("Parents say", rating) }
            review.kidsSay?.let { rating -> LevelLine("Kids say", rating) }
            if (review.contentAreas.isNotEmpty()) {
                Spacer(Modifier.height(8.dp))
                Text("WHAT'S IN IT", style = MaterialTheme.typography.labelLarge, color = ink.copy(alpha = 0.7f))
                review.contentAreas.forEach { (area, level) -> LevelLine(area.label(), level) }
            }
        }
        SideEffect(Unit) { runCatching { focus.requestFocus() } }
    }
}

/** "Age 6+ · PG · 2019". */
private fun headlineOf(review: CommonSenseReview): String = listOfNotNull(
    review.ageRecommendation?.let { age -> "Age $age+" },
    review.officialRating,
    review.year?.toString(),
).joinToString(" · ")

/** A label and [level] of [SCALE] as filled dots. */
@Composable
private fun LevelLine(label: String, level: Int) {
    val ink = LocalGlassColors.current.onGlass
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = ink, modifier = Modifier.width(220.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            repeat(SCALE) { dot ->
                Box(Modifier.size(10.dp).background(if (dot < level) ink else ink.copy(alpha = 0.2f), CircleShape))
            }
        }
    }
}

private fun ContentArea.label(): String = when (this) {
    ContentArea.PositiveMessages -> "Positive messages"
    ContentArea.PositiveRoleModels -> "Positive role models"
    ContentArea.DiverseRepresentations -> "Diverse representations"
    ContentArea.Violence -> "Violence & scariness"
    ContentArea.Sex -> "Sex, romance & nudity"
    ContentArea.Language -> "Language"
    ContentArea.Consumerism -> "Products & purchases"
    ContentArea.DrinkingDrugsSmoking -> "Drinking, drugs & smoking"
}

/**
 * Linking the title's Common Sense page by hand (when the sync couldn't find it): the address,
 * starting from the likeliest page, and Look up. BACK closes.
 */
@Composable
fun LinkPageSheet(sheet: LinkPageSheet) {
    AddressSheet(
        title = "Common Sense Media",
        message = "Not rated yet. Find its review on commonsensemedia.org and enter the address.",
        address = sheet.address,
        label = "Review address",
        submitLabel = "Look up",
        notice = sheet.notice,
        onAddressChange = sheet.onAddressChange,
        onSubmit = sheet.onLookUp,
        onDismiss = sheet.onClose,
    )
}
