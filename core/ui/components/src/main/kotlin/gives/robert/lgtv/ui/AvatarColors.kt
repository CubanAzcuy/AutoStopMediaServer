package gives.robert.lgtv.ui

import androidx.compose.ui.graphics.Color
import kotlin.math.absoluteValue

/** Muted colours that read well behind white text on the glass. */
private val AvatarColors = listOf(
    Color(0xFF5B4B8A), // violet
    Color(0xFF2F6F7E), // teal
    Color(0xFF8A4B5B), // rose
    Color(0xFF4B6B8A), // slate blue
    Color(0xFF6B7A3A), // olive
    Color(0xFF8A6A3A), // amber
)

/** The colour behind a user's initial when they have no picture: the same user always gets the same one. */
fun avatarColorFor(userId: String): Color = AvatarColors[userId.hashCode().absoluteValue % AvatarColors.size]
