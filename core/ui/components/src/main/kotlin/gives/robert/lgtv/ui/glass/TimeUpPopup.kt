package gives.robert.lgtv.ui.glass

import androidx.compose.runtime.Composable

/** A timed account's blocking "Time's up": [message] says why; [onOk] ends the session. */
data class TimeUpNotice(val message: String, val onOk: () -> Unit)

/** The "Time's up" popup over a page, while [notice] is set; nothing otherwise. */
@Composable
fun TimeUpPopup(notice: TimeUpNotice?) {
    notice ?: return
    NoticeSheet(title = "Time's up", message = notice.message, okLabel = "OK", onOk = notice.onOk)
}
