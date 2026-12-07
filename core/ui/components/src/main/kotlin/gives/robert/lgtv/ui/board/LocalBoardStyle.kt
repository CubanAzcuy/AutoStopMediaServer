package gives.robert.lgtv.ui.board

import androidx.compose.runtime.compositionLocalOf

/**
 * The loading board's look for the whole app, picked in Settings and provided at the top
 * (MainActivity). [LoadingBoard] uses it unless it's given a style.
 */
val LocalBoardStyle = compositionLocalOf { BoardStyle.Flap }

/** What a [BoardStyle] is saved as. */
val BoardStyle.code: String
    get() = when (this) {
        BoardStyle.Led -> "led"
        BoardStyle.Flap -> "flip"
    }

/** The saved [code]'s style; Flip when nothing (or something unknown) is saved. */
fun boardStyleOf(code: String?): BoardStyle = BoardStyle.entries.firstOrNull { it.code == code } ?: BoardStyle.Flap
