package gives.robert.lgtv.feature.main.impl.main

import gives.robert.lgtv.feature.main.api.TraktText
import androidx.navigation3.runtime.NavKey
import gives.robert.lgtv.feature.home.api.Home
import gives.robert.lgtv.feature.main.api.MainTab
import gives.robert.lgtv.feature.movies.api.Movies
import gives.robert.lgtv.feature.search.api.Search
import gives.robert.lgtv.feature.shows.api.Shows
import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState

/** The screen each [MainTab] opens. */
fun MainTab.key(): NavKey = when (this) {
    MainTab.Home -> Home
    MainTab.Search -> Search
    MainTab.Movies -> Movies
    MainTab.Shows -> Shows
}

/** The top bar's tabs, in order, with their labels. */
val MainTabs: List<Pair<NavKey, String>> = MainTab.entries.map { it.key() to it.name }

/** True for a key that's one of the [MainTabs]. */
fun NavKey.isMainTab(): Boolean = MainTabs.any { it.first == this }

/**
 * The shell's state: [selected], the tab showing (the bottom of the shell's stack; null before
 * it's known), and [bar], what the top bar's controls do.
 */
data class MainState(
    val selected: NavKey? = null,
    val bar: MainBarActions = MainBarActions(),
    /** The signed-in settings panel (the gear opens it); null while it's closed. */
    val settings: AccountSettings? = null,
    /** A limited or timed sub account: Home only, no top bar (no tabs, no gear). */
    val homeOnly: Boolean = false,
    /** Back from the top of Main: to the Accounts screen (instead of closing the app). */
    val onLeave: () -> Unit = {},
    /** A timed account asked to leave: are you sure? (Leaving ends its time.) Null: not asking. */
    val leaveConfirm: LeaveConfirm? = null,
    /** Linking Trakt: the code to enter on a phone. Null: not linking. */
    val traktPanel: TraktText.Panel? = null,
) : UiState

/** "Are you sure?" before a timed account leaves: [title], [message], and the two answers. */
data class LeaveConfirm(val title: String, val message: String, val onLeave: () -> Unit, val onStay: () -> Unit)

/** The settings panel: its [rows] in order, and [onClose] (BACK). */
data class AccountSettings(val rows: List<SettingsRow>, val onClose: () -> Unit)

/** One row: [label], a second line ([detail], e.g. a sync's progress), and what OK does. */
data class SettingsRow(val label: String, val detail: String?, val onClick: () -> Unit)

/** The top bar's controls, as callbacks the presenter made once. */
data class MainBarActions(
    val onTabSelected: (NavKey) -> Unit = {},
    val onSettings: () -> Unit = {},
    /** The search field opened (shows Search under it) or closed (back to the tab before). */
    val onSearchActiveChanged: (Boolean) -> Unit = {},
    /** The search text changed (typing or voice). */
    val onQueryChanged: (String) -> Unit = {},
    /** The user pressed search. */
    val onSearch: (String) -> Unit = {},
    /** The user finished speaking into the mic: a description of what they want. */
    val onVoiceSearch: (String) -> Unit = {},
)

sealed interface MainEvent : UiEvent {
    /** The bottom of the shell's stack changed (a tab was opened, from the bar or any screen). */
    data class TabShown(val tab: NavKey) : MainEvent
    data class TabSelected(val tab: NavKey) : MainEvent
    /** The gear (opens the settings panel) or BACK on the panel (closes it). */
    data class SettingsShown(val open: Boolean) : MainEvent

    /** Back from the top of Main: to the Accounts screen (a timed account is asked first). */
    data object Left : MainEvent

    /** The answer to "are you sure?": [leave], or stay. */
    data class LeaveAnswered(val leave: Boolean) : MainEvent

    /** A settings row that opens a screen: [destination]. */
    data class SettingsScreenOpened(val destination: NavKey) : MainEvent

    /** Settings → Loading board: Flip ⇄ LED. */
    data object LoadingStyleSwitched : MainEvent

    /** Settings → Trakt: link (or unlink) this account. */
    data object TraktPressed : MainEvent

    /** The Trakt code panel: stop linking ([retry] false), or start again. */
    data class TraktPanelAnswered(val retry: Boolean) : MainEvent

    /** The search field in the bar opened (shows Search under it) or closed (back to the tab before). */
    data class SearchActiveChanged(val active: Boolean) : MainEvent

    /**
     * The search text changed (typing or voice); [submitted] when the user pressed search,
     * [spoken] when it's what they said into the mic.
     */
    data class SearchChanged(val query: String, val submitted: Boolean = false, val spoken: Boolean = false) : MainEvent
}
