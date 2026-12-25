package gives.robert.lgtv.feature.main.impl.main

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation3.runtime.NavKey
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.commonsense.api.CommonSenseSync
import gives.robert.lgtv.commonsense.api.SyncProgress
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.feature.accounts.api.Accounts
import gives.robert.lgtv.feature.accounts.api.ParentalControls
import gives.robert.lgtv.feature.commonsense.api.CommonSenseLibrary
import gives.robert.lgtv.feature.gallery.api.ComponentGallery
import gives.robert.lgtv.feature.home.api.Home
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.main.api.TraktText
import gives.robert.lgtv.feature.search.api.Search
import gives.robert.lgtv.feature.settings.api.Attributions
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.presenter.rememberRetainedScope
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SearchQuery
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.sdk.session.isSimpleApp
import gives.robert.lgtv.sdk.session.timeAllowance
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.DisplaySettingsStore
import gives.robert.lgtv.trakt.api.TraktAccounts
import gives.robert.lgtv.trakt.api.TraktLink
import gives.robert.lgtv.ui.board.BoardStyle
import gives.robert.lgtv.ui.board.boardStyleOf
import gives.robert.lgtv.ui.board.code
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * The shell's top bar. Its navigator is the [ShellNavigator]: picking a tab replaces the shell's
 * own stack with that tab (no tab history), Settings goes to the app's stack, over Main.
 */
// Session-scoped: made from the signed-in user's graph, so it can inject the LibraryRepository.
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(MainPresenter::class)
@Inject
class MainPresenter(
    private val searchQuery: SearchQuery,
    private val commonSense: CommonSenseSync,
    private val active: AccountSession,
    /** A timed account's time: leaving ends it. */
    private val clock: WatchClock,
    /** The loading board's look (Settings → Loading board). */
    private val displaySettings: DisplaySettingsStore,
    /** Settings → Trakt: the owner's link (a sub account's is managed in Parental controls). */
    private val trakt: TraktAccounts,
) : Presenter<MainEvent, MainState> {

    /** This account, for its Trakt link. */
    private val account = AccountKey(active.baseUrl, active.accountId)

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<MainState, MainEvent> {
        // The tab showing mirrors the shell's stack (via TabShown), so it's right however it changed.
        // It starts on the key's, so the first frame has it.
        var selected by rememberRetained { mutableStateOf((key as? Main)?.tab?.key()) }
        // The last tab that isn't Search: where closing the search field goes back to.
        var lastTab by rememberRetained { mutableStateOf(selected.takeIf { it != Search }) }
        var settingsOpen by rememberRetained { mutableStateOf(false) }
        // A timed account asked to leave, and is being asked if it's sure.
        var confirmingLeave by rememberRetained { mutableStateOf(false) }
        // OK on a linked Trakt, and being asked if it's sure.
        var confirmingUnlink by rememberRetained { mutableStateOf(false) }
        // The sync runs in the background; this only shows it.
        val syncProgress by commonSense.progress.collectAsStateWithLifecycle()
        val loadingCode by displaySettings.loadingStyle.collectAsStateWithLifecycle(null)
        val traktLink by remember { trakt.link(account) }.collectAsStateWithLifecycle(TraktLink.NotLinked)
        val scope = rememberRetainedScope()
        val loadingStyle = boardStyleOf(loadingCode)

        val eventSink = rememberEventSink<MainEvent> { event ->
            when (event) {
                is MainEvent.TabShown -> {
                    selected = event.tab
                    if (event.tab != Search) lastTab = event.tab
                }
                is MainEvent.TabSelected -> navigator.open(event.tab, selected)
                is MainEvent.SettingsShown -> settingsOpen = event.open
                // A timed account's time is only for this sign-in: leaving ends it, so ask first.
                MainEvent.Left -> if (active.timeAllowance != null) confirmingLeave = true else navigator.goTo(Accounts)
                is MainEvent.LeaveAnswered -> {
                    confirmingLeave = false
                    if (event.leave) {
                        clock.end("${active.displayName} left. Their time ended: pick a time again to come back.")
                        navigator.goTo(Accounts)
                    }
                }
                // Opening search shows the Search screen; closing it goes back to the tab before.
                is MainEvent.SearchActiveChanged -> if (event.active) navigator.open(Search, selected) else if (selected == Search) navigator.open(lastTab ?: Home, selected)
                is MainEvent.SearchChanged -> searchQuery.update(event.query, event.submitted, event.spoken)
                is MainEvent.SettingPicked -> when (val action = event.action) {
                    SettingsAction.LoadingBoard -> scope.launch {
                        displaySettings.setLoadingStyle((if (loadingStyle == BoardStyle.Flap) BoardStyle.Led else BoardStyle.Flap).code)
                    }
                    SettingsAction.Trakt -> if (active is PrimaryAccountOwner) when (traktLink) {
                        TraktLink.NotLinked, is TraktLink.Failed -> trakt.startLinking(account)
                        is TraktLink.Linked -> confirmingUnlink = true
                        TraktLink.Unavailable, TraktLink.Starting, is TraktLink.Waiting -> Unit
                    }
                    else -> {
                        settingsOpen = false
                        screenOf(action)?.let { destination -> navigator.push(destination) }
                    }
                }
                is MainEvent.TraktPanelAnswered -> if (active is PrimaryAccountOwner) {
                    if (event.retry) trakt.startLinking(account) else trakt.cancelLinking(account)
                }
                is MainEvent.UnlinkAnswered -> {
                    confirmingUnlink = false
                    if (event.unlink && active is PrimaryAccountOwner) scope.launch { trakt.unlink(account) }
                }
            }
        }

        return Screen(
            MainState(
                homeOnly = active.isSimpleApp,
                selected = selected,
                settings = if (settingsOpen) settingsRows(syncProgress, loadingStyle, traktLink) else null,
                leaveConfirm = if (!confirmingLeave) null else LeaveConfirm(
                    title = "Leave ${active.displayName}?",
                    message = "The time picked for this sign-in ends. Coming back means picking a time again.",
                ),
                traktPanel = if (active is PrimaryAccountOwner) TraktText.panel(traktLink) else null,
                unlinkConfirm = if (!confirmingUnlink) null else unlinkConfirmOf(traktLink),
            ),
            eventSink,
        )
    }

    /** What unlinking asks; null once it isn't linked any more. */
    private fun unlinkConfirmOf(link: TraktLink): UnlinkConfirm? = (link as? TraktLink.Linked)?.let { linked ->
        UnlinkConfirm(
            title = "Unlink Trakt?",
            message = "What's watched on this TV stops being tracked for ${linked.username}. Linking again needs a new code.",
        )
    }

    /** Only navigates, and not to the tab [showing] already; the stack changing comes back as [MainEvent.TabShown]. */
    private fun Navigator.open(tab: NavKey, showing: NavKey?) {
        if (tab != showing) goTo(tab)
    }

    /** The screen a settings row opens; null for the ones that do something here. */
    private fun screenOf(action: SettingsAction): NavKey? = when (action) {
        SettingsAction.Accounts -> Accounts
        SettingsAction.Parental -> ParentalControls
        SettingsAction.CommonSense -> CommonSenseLibrary
        SettingsAction.Components -> ComponentGallery
        SettingsAction.Attributions -> Attributions
        SettingsAction.LoadingBoard, SettingsAction.Trakt -> null
    }

    /** The panel's rows; the owner's own (PIN, sub accounts, Common Sense, Trakt) only for the primary account owner. */
    private fun settingsRows(syncProgress: SyncProgress, loadingStyle: BoardStyle, traktLink: TraktLink): List<SettingsRow> {
        val owner = active is PrimaryAccountOwner
        return listOfNotNull(
            SettingsRow(SettingsAction.Accounts, "Switch account", "Every server and user saved on this TV"),
            SettingsRow(SettingsAction.Parental, "Parental controls", "Your PIN, and sub accounts with an age limit").takeIf { owner },
            SettingsRow(SettingsAction.CommonSense, "Common Sense", syncDetailOf(syncProgress)).takeIf { owner },
            SettingsRow(SettingsAction.Trakt, TraktText.ROW_LABEL, TraktText.rowDetail(traktLink)).takeIf { owner },
            SettingsRow(SettingsAction.LoadingBoard, "Loading board", loadingStyleLabel(loadingStyle)),
            SettingsRow(SettingsAction.Components, "Component tests", null),
            SettingsRow(SettingsAction.Attributions, "Attributions", null),
        )
    }

    /** The loading board row's second line: the look now (OK switches it). */
    private fun loadingStyleLabel(style: BoardStyle): String = when (style) {
        BoardStyle.Flap -> "Flip: split-flap tiles"
        BoardStyle.Led -> "LED: dot-matrix lights"
    }

    /** The sync row's second line: what it does, or how far it's got. */
    private fun syncDetailOf(progress: SyncProgress): String = when (progress) {
        SyncProgress.Idle -> "Age ratings for your movies and shows: sync, and fix any by hand"
        is SyncProgress.Running -> when {
            progress.total == 0 -> "Getting your library ready…"
            else -> "Rating in the background: ${progress.rated} of ${progress.total} rated so far"
        }
        is SyncProgress.Done ->
            if (progress.total == 0) "Up to date: every title has been looked up"
            else "Done: ${progress.rated} of ${progress.total} rated (the rest aren't on Common Sense)"
        is SyncProgress.Failed -> "Stopped: ${progress.reason}. Open it to try again"
    }
}
