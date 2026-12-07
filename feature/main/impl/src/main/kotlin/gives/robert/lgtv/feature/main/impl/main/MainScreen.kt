package gives.robert.lgtv.feature.main.impl.main

import gives.robert.lgtv.ui.glass.LinkCodeSheet
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.navigation3.runtime.NavKey
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.search.api.Search
import gives.robert.lgtv.ui.CenterAlignedTopAppBar
import gives.robert.lgtv.ui.Scaffold
import gives.robert.lgtv.ui.SettingsAction
import gives.robert.lgtv.ui.glass.BackdropBackground
import gives.robert.lgtv.ui.glass.ConfirmSheet
import gives.robert.lgtv.ui.glass.SearchPosition
import gives.robert.lgtv.ui.glass.TabTray
import gives.robert.lgtv.ui.glass.TabTrayState
import gives.robert.lgtv.ui.glass.Toggle
import gives.robert.lgtv.ui.glass.rememberTabTrayState

/**
 * Presentational only (state in, no sink): the one top bar (tabs with Search at the end,
 * settings) and the shell's screens under it in [content]. The tab screens are content only.
 */
@Composable
fun MainScreen(state: MainState, content: @Composable (HazeState) -> Unit) {
    val tray = rememberTabTrayState()
    SearchFieldFollowsTab(state.selected, tray)
    // Home only (an age-limited sub account): no bar, so Back goes straight to the accounts.
    if (state.homeOnly) BackHandler(onBack = state.onLeave)
    else BackHandlers(tray, onSearchClosed = { state.bar.onSearchActiveChanged(false) }, onLeave = state.onLeave)
    // Follows the focused card's colours (purple until one is focused).
    BackdropBackground { hazeState ->
        Scaffold(topBar = { if (!state.homeOnly) MainTopBar(state, tray, hazeState) }) { padding ->
            // Only clear of the bar: the screens run to the left, right and bottom edges (rows scroll
            // off-screen; give them their own start padding so the first card lines up with the bar).
            Box(Modifier.fillMaxSize().padding(top = padding.calculateTopPadding())) { content(hazeState) }
        }
    }
    state.settings?.let { settings -> AccountSettingsSheet(settings) }
    state.traktPanel?.let { panel -> LinkCodeSheet(panel.title, panel.message, panel.code, panel.url, panel.actionLabel, panel.onAction, panel.onClose) }
    state.leaveConfirm?.let { confirm ->
        ConfirmSheet(confirm.title, confirm.message, confirmLabel = "Leave", cancelLabel = "Keep watching", onConfirm = confirm.onLeave, onDismiss = confirm.onStay)
    }
}

/** The search field follows the tab showing: open on Search (however it was reached), closed otherwise. */
@Composable
private fun SearchFieldFollowsTab(selected: NavKey?, tray: TabTrayState) {
    SideEffect(selected) {
        if (selected == Search) tray.openSearch() else if (tray.isSearchActive) tray.closeSearch()
    }
}

/**
 * Back with the field open closes it (and goes back to the tab before) instead of leaving Main.
 * Back from the content goes up to the bar (the selected tab). With the bar focused, Back goes to
 * the Accounts screen ([onLeave]) rather than closing the app. Screens inside the content with
 * their own BackHandler (composed later, deeper) still win.
 */
@Composable
private fun BackHandlers(tray: TabTrayState, onSearchClosed: () -> Unit, onLeave: () -> Unit) {
    BackHandler(enabled = tray.hasFocus && !tray.isSearchActive, onBack = onLeave)
    BackHandler(enabled = tray.isSearchActive) {
        tray.closeSearch()
        onSearchClosed()
    }
    BackHandler(enabled = !tray.hasFocus && !tray.isSearchActive) { tray.requestFocus() }
}

/** The bar: the tab tray in the middle (Search at the far end), Settings on the right. */
@Composable
private fun MainTopBar(state: MainState, tray: TabTrayState, hazeState: HazeState) {
    val toggles = rememberTabToggles(state.selected)
    val bar = state.bar
    CenterAlignedTopAppBar(
        center = {
            // Picking Search wipes the field across the bar, same size.
            TabTray(
                tabs = toggles,
                onTabSelected = { toggle -> bar.onTabSelected(MainTabs[toggle.key].first) },
                hazeState = hazeState,
                state = tray,
                searchPosition = SearchPosition.End,
                onSearchActiveChange = bar.onSearchActiveChanged,
                onQueryChange = bar.onQueryChanged,
                onSearch = bar.onSearch,
                onVoiceSearch = bar.onVoiceSearch,
            )
        },
        actions = { SettingsAction(hazeState, onClick = bar.onSettings) },
    )
}

/**
 * One toggle per tab except Search (the tray adds its own Search, which opens the field). The
 * key is the tab's index in MainTabs, so a click maps back to the tab.
 */
@Composable
private fun rememberTabToggles(selected: NavKey?): List<Toggle> = remember(selected) {
    MainTabs.mapIndexedNotNull { index, (tab, label) ->
        if (tab == Search) null else Toggle(label = label, key = index, selected = tab == selected)
    }
}
