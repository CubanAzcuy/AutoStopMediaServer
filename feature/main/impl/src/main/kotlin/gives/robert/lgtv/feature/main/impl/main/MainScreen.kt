package gives.robert.lgtv.feature.main.impl.main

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
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.ui.CenterAlignedTopAppBar
import gives.robert.lgtv.ui.Scaffold
import gives.robert.lgtv.ui.SettingsAction
import gives.robert.lgtv.ui.glass.BackdropBackground
import gives.robert.lgtv.ui.glass.ConfirmSheet
import gives.robert.lgtv.ui.glass.LinkCodeSheet
import gives.robert.lgtv.ui.glass.SearchPosition
import gives.robert.lgtv.ui.glass.TabTray
import gives.robert.lgtv.ui.glass.TabTrayState
import gives.robert.lgtv.ui.glass.Toggle
import gives.robert.lgtv.ui.glass.rememberTabTrayState
import gives.robert.lgtv.ui.message

/**
 * Presentational only (a [Screen] in: its state to draw, its sink for events): the one top bar (tabs with Search at the end,
 * settings) and the shell's screens under it in [content]. The tab screens are content only.
 */
@Composable
fun MainScreen(screen: Screen<MainState, MainEvent>, content: @Composable (HazeState) -> Unit) {
    val state = screen.state
    val tray = rememberTabTrayState()
    SearchFieldFollowsTab(state.selected, tray)
    // Home only (an age-limited sub account): no bar, so Back goes straight to the accounts.
    // Back from the top of Main goes to the Accounts screen (instead of closing the app).
    val onLeave = { screen.eventSink(MainEvent.Left) }
    if (state.homeOnly) BackHandler(onBack = onLeave)
    else BackHandlers(tray, onSearchClosed = { screen.eventSink(MainEvent.SearchActiveChanged(false)) }, onLeave = onLeave)
    // Follows the focused card's colours (purple until one is focused).
    BackdropBackground { hazeState ->
        Scaffold(topBar = { if (!state.homeOnly) MainTopBar(state, screen.eventSink, tray, hazeState) }) { padding ->
            // Only clear of the bar: the screens run to the left, right and bottom edges (rows scroll
            // off-screen; give them their own start padding so the first card lines up with the bar).
            Box(Modifier.fillMaxSize().padding(top = padding.calculateTopPadding())) { content(hazeState) }
        }
    }
    state.settings?.let { rows ->
        AccountSettingsSheet(
            rows,
            onPick = { action -> screen.eventSink(MainEvent.SettingPicked(action)) },
            onClose = { screen.eventSink(MainEvent.SettingsShown(open = false)) },
        )
    }
    state.traktPanel?.let { panel ->
        LinkCodeSheet(
            panel.title,
            panel.message,
            panel.code,
            panel.url,
            actionLabel = if (panel.failed) "Try again" else "Cancel",
            onAction = { screen.eventSink(MainEvent.TraktPanelAnswered(retry = panel.failed)) },
            onClose = { screen.eventSink(MainEvent.TraktPanelAnswered(retry = false)) },
        )
    }
    state.unlinkConfirm?.let { confirm ->
        ConfirmSheet(
            confirm.title,
            confirm.message,
            confirmLabel = "Unlink",
            cancelLabel = "Keep linked",
            onConfirm = { screen.eventSink(MainEvent.UnlinkAnswered(unlink = true)) },
            onDismiss = { screen.eventSink(MainEvent.UnlinkAnswered(unlink = false)) },
        )
    }
    state.leaveConfirm?.let { confirm ->
        ConfirmSheet(
            confirm.title,
            confirm.message,
            confirmLabel = "Leave",
            cancelLabel = "Keep watching",
            onConfirm = { screen.eventSink(MainEvent.LeaveAnswered(leave = true)) },
            onDismiss = { screen.eventSink(MainEvent.LeaveAnswered(leave = false)) },
        )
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
private fun MainTopBar(state: MainState, eventSink: (MainEvent) -> Unit, tray: TabTrayState, hazeState: HazeState) {
    val toggles = rememberTabToggles(state.selected)
    CenterAlignedTopAppBar(
        center = {
            // Picking Search wipes the field across the bar, same size.
            TabTray(
                tabs = toggles,
                onTabSelected = { toggle -> eventSink(MainEvent.TabSelected(MainTabs[toggle.key].first)) },
                hazeState = hazeState,
                state = tray,
                searchPosition = SearchPosition.End,
                onSearchActiveChange = { active -> eventSink(MainEvent.SearchActiveChanged(active)) },
                onQueryChange = { query -> eventSink(MainEvent.SearchChanged(query)) },
                onSearch = { query -> eventSink(MainEvent.SearchChanged(query, submitted = true)) },
                onVoiceSearch = { spoken -> eventSink(MainEvent.SearchChanged(spoken, submitted = true, spoken = true)) },
            )
        },
        actions = { SettingsAction(hazeState, onClick = { eventSink(MainEvent.SettingsShown(open = true)) }) },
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
