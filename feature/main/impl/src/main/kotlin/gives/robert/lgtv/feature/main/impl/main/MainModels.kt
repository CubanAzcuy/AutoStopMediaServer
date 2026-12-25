package gives.robert.lgtv.feature.main.impl.main

import androidx.navigation3.runtime.NavKey
import gives.robert.lgtv.feature.home.api.Home
import gives.robert.lgtv.feature.main.api.MainTab
import gives.robert.lgtv.feature.main.api.TraktText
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
 * it's known).
 */
data class MainState(
    val selected: NavKey? = null,
    /** The signed-in settings panel's rows, in order (the gear opens it); null while it's closed. */
    val settings: List<SettingsRow>? = null,
    /** A limited or timed sub account: Home only, no top bar (no tabs, no gear). */
    val homeOnly: Boolean = false,
    /** A timed account asked to leave: are you sure? (Leaving ends its time.) Null: not asking. */
    val leaveConfirm: LeaveConfirm? = null,
    /** Linking Trakt: the code to enter on a phone. Null: not linking. */
    val traktPanel: TraktText.Panel? = null,
    /** OK on a linked Trakt: are you sure? Null: not asking. */
    val unlinkConfirm: UnlinkConfirm? = null,
) : UiState

/** "Are you sure?" before Trakt is unlinked: [title], [message]. */
data class UnlinkConfirm(val title: String, val message: String)

/** "Are you sure?" before a timed account leaves: [title], [message]. */
data class LeaveConfirm(val title: String, val message: String)

/** One row: what OK does ([action]), its [label], and a second line ([detail], e.g. a sync's progress). */
data class SettingsRow(val action: SettingsAction, val label: String, val detail: String?)

/** What a settings row does: opens a screen, switches the loading board (Flip ⇄ LED), or links (or unlinks) Trakt. */
enum class SettingsAction { Accounts, Parental, CommonSense, Trakt, LoadingBoard, Components, Attributions }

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

    /** The answer to "unlink Trakt?": [unlink], or keep it. */
    data class UnlinkAnswered(val unlink: Boolean) : MainEvent

    /** OK on a settings row. */
    data class SettingPicked(val action: SettingsAction) : MainEvent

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
