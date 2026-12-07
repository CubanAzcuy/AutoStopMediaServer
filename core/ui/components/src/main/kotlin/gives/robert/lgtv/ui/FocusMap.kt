package gives.robert.lgtv.ui

import androidx.compose.ui.focus.FocusRequester

class FocusMap {
    private val requesters = mutableMapOf<String, FocusRequester>()

    fun get(id: String): FocusRequester {
        return requesters.getOrPut(id) { FocusRequester() }
    }

    fun requestFocus(id: String) {
        requesters[id]?.requestFocus()
    }
}