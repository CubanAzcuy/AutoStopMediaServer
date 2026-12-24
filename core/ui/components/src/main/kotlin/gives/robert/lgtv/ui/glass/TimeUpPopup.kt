package gives.robert.lgtv.ui.glass

import androidx.compose.runtime.Composable

/** A timed account's blocking "Time's up" over a page, while [message] (why) is set; nothing otherwise. [onOk] ends the session. */
@Composable
fun TimeUpPopup(message: String?, onOk: () -> Unit) {
    message ?: return
    NoticeSheet(title = "Time's up", message = message, okLabel = "OK", onOk = onOk)
}
