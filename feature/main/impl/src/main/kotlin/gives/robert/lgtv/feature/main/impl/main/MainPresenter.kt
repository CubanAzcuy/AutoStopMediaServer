package gives.robert.lgtv.feature.main.impl.main

import gives.robert.lgtv.trakt.api.TraktAccounts
import gives.robert.lgtv.trakt.api.TraktLink
import gives.robert.lgtv.feature.main.api.TraktText
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.isSimpleApp
import gives.robert.lgtv.sdk.session.timeAllowance
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.feature.commonsense.api.CommonSenseLibrary
import gives.robert.lgtv.feature.accounts.api.ParentalControls
import androidx.navigation3.runtime.NavKey
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.commonsense.api.CommonSenseSync
import gives.robert.lgtv.commonsense.api.SyncProgress
import gives.robert.lgtv.feature.accounts.api.Accounts
import gives.robert.lgtv.feature.gallery.api.ComponentGallery
import gives.robert.lgtv.feature.home.api.Home
import gives.robert.lgtv.feature.search.api.Search
import gives.robert.lgtv.feature.settings.api.Attributions
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.session.SearchQuery
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.storage.api.DisplaySettingsStore
import gives.robert.lgtv.ui.board.BoardStyle
import gives.robert.lgtv.ui.board.boardStyleOf
import gives.robert.lgtv.ui.board.code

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
    /** Settings → Trakt: this account's link. */
    private val trakt: TraktAccounts,
) : StatefulPresenter<MainEvent, MainState, MainPresenter.Internal>(Internal()) {

    /**
     * Everything the presenter tracks. [selected] mirrors the shell's stack (via [MainEvent.TabShown]),
     * so it's right however the tab changed.
     */
    data class Internal(
        val selected: NavKey? = null,
        /** The last tab that isn't Search: where closing the search field goes back to. */
        val lastTab: NavKey? = null,
        val settingsOpen: Boolean = false,
        val syncProgress: SyncProgress = SyncProgress.Idle,
        /** A timed account asked to leave, and is being asked if it's sure. */
        val confirmingLeave: Boolean = false,
        val loadingStyle: BoardStyle = BoardStyle.Flap,
        val traktLink: TraktLink = TraktLink.NotLinked,
    )

    private enum class Work { SyncProgress, LoadingStyle, Trakt }

    /** This account, for its Trakt link. */
    private val account = AccountKey(active.baseUrl, active.accountId)

    // ── Start ──────────────────────────────────────────────────────────────────────────────────────

    private val bar = MainBarActions(
        onTabSelected = { sink(MainEvent.TabSelected(it)) },
        onSettings = { sink(MainEvent.SettingsShown(open = true)) },
        onSearchActiveChanged = { sink(MainEvent.SearchActiveChanged(it)) },
        onQueryChanged = { sink(MainEvent.SearchChanged(it)) },
        onSearch = { sink(MainEvent.SearchChanged(it, submitted = true)) },
        onVoiceSearch = { spoken -> sink(MainEvent.SearchChanged(spoken, submitted = true, spoken = true)) },
    )

    private val onCloseSettings: () -> Unit = { sink(MainEvent.SettingsShown(open = false)) }
    private val onCommonSense: () -> Unit = { sink(MainEvent.SettingsScreenOpened(CommonSenseLibrary)) }
    private val onLeave: () -> Unit = { sink(MainEvent.Left) }
    private val onLeaveConfirmed: () -> Unit = { sink(MainEvent.LeaveAnswered(leave = true)) }
    private val onStay: () -> Unit = { sink(MainEvent.LeaveAnswered(leave = false)) }
    private val onComponents: () -> Unit = { sink(MainEvent.SettingsScreenOpened(ComponentGallery)) }
    private val onAttributions: () -> Unit = { sink(MainEvent.SettingsScreenOpened(Attributions)) }
    private val onAccounts: () -> Unit = { sink(MainEvent.SettingsScreenOpened(Accounts)) }
    private val onParental: () -> Unit = { sink(MainEvent.SettingsScreenOpened(ParentalControls)) }
    private val onLoadingStyle: () -> Unit = { sink(MainEvent.LoadingStyleSwitched) }
    private val onTrakt: () -> Unit = { sink(MainEvent.TraktPressed) }
    private val onTraktCancel: () -> Unit = { sink(MainEvent.TraktPanelAnswered(retry = false)) }
    private val onTraktRetry: () -> Unit = { sink(MainEvent.TraktPanelAnswered(retry = true)) }

    /** Follows the Common Sense sync (it runs in the background; this only shows it). */
    override suspend fun PresenterScope<Internal>.onStart() {
        launch(Work.SyncProgress) {
            commonSense.progress.collect { progress -> updateInternal { copy(syncProgress = progress) } }
        }
        launch(Work.LoadingStyle) {
            displaySettings.loadingStyle.collect { code -> updateInternal { copy(loadingStyle = boardStyleOf(code)) } }
        }
        launch(Work.Trakt) { trakt.link(account).collect { link -> updateInternal { copy(traktLink = link) } } }
    }

    // ── Events in ──────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onEvent(event: MainEvent) {
        when (event) {
            is MainEvent.TabShown -> updateInternal {
                copy(selected = event.tab, lastTab = if (event.tab == Search) lastTab else event.tab)
            }
            is MainEvent.TabSelected -> tabSelected(event.tab)
            is MainEvent.SettingsShown -> updateInternal { copy(settingsOpen = event.open) }
            // A timed account's time is only for this sign-in: leaving ends it, so ask first.
            MainEvent.Left -> if (isTimed) updateInternal { copy(confirmingLeave = true) } else navigator.goTo(Accounts)
            is MainEvent.LeaveAnswered -> {
                updateInternal { copy(confirmingLeave = false) }
                if (event.leave) {
                    clock.end("${active.displayName} left. Their time ended: pick a time again to come back.")
                    navigator.goTo(Accounts)
                }
            }
            is MainEvent.SettingsScreenOpened -> {
                updateInternal { copy(settingsOpen = false) }
                navigator.push(event.destination)
            }
            is MainEvent.SearchActiveChanged -> searchActiveChanged(event.active)
            is MainEvent.SearchChanged -> searchQuery.update(event.query, event.submitted, event.spoken)
            MainEvent.LoadingStyleSwitched -> {
                val next = if (internalState.loadingStyle == BoardStyle.Flap) BoardStyle.Led else BoardStyle.Flap
                displaySettings.setLoadingStyle(next.code)
            }
            MainEvent.TraktPressed -> when (internalState.traktLink) {
                TraktLink.NotLinked, is TraktLink.Failed -> trakt.startLinking(account)
                is TraktLink.Linked -> trakt.unlink(account)
                TraktLink.Unavailable, TraktLink.Starting, is TraktLink.Waiting -> Unit
            }
            is MainEvent.TraktPanelAnswered -> if (event.retry) trakt.startLinking(account) else trakt.cancelLinking(account)
        }
    }

    // ── Handlers + work ────────────────────────────────────────────────────────────────────────────

    /** Only navigates; the stack changing comes back as [MainEvent.TabShown]. */
    private fun PresenterScope<Internal>.tabSelected(tab: NavKey) {
        if (tab != internalState.selected) navigator.goTo(tab)
    }

    /** Opening search shows the Search screen; closing it goes back to the tab before. */
    private fun PresenterScope<Internal>.searchActiveChanged(active: Boolean) {
        if (active) tabSelected(Search)
        else if (internalState.selected == Search) tabSelected(internalState.lastTab ?: Home)
    }

    // ── Internal state out ─────────────────────────────────────────────────────────────────────────

    override fun Internal.toUiState() = MainState(
        homeOnly = active.isSimpleApp,
        selected = selected,
        bar = bar,
        settings = if (!settingsOpen) null else AccountSettings(rows = settingsRows(syncProgress, loadingStyle, traktLink), onClose = onCloseSettings),
        onLeave = onLeave,
        leaveConfirm = if (!confirmingLeave) null else LeaveConfirm(
            title = "Leave ${active.displayName}?",
            message = "The time picked for this sign-in ends. Coming back means picking a time again.",
            onLeave = onLeaveConfirmed,
            onStay = onStay,
        ),
        traktPanel = TraktText.panel(traktLink, onCancel = onTraktCancel, onRetry = onTraktRetry),
    )

    /** A timed sub account (its time is only for this sign-in). */
    private val isTimed: Boolean get() = active.timeAllowance != null

    /** The panel's rows; the owner's own (PIN, sub accounts, Common Sense) only for the primary account owner. */
    private fun settingsRows(syncProgress: SyncProgress, loadingStyle: BoardStyle, traktLink: TraktLink): List<SettingsRow> {
        val owner = active is PrimaryAccountOwner
        return listOfNotNull(
            SettingsRow("Switch account", "Every server and user saved on this TV", onAccounts),
            SettingsRow("Parental controls", "Your PIN, and sub accounts with an age limit", onParental).takeIf { owner },
            SettingsRow("Common Sense", syncDetailOf(syncProgress), onCommonSense).takeIf { owner },
            SettingsRow(TraktText.ROW_LABEL, TraktText.rowDetail(traktLink), onTrakt),
            SettingsRow("Loading board", loadingStyleLabel(loadingStyle), onLoadingStyle),
            SettingsRow("Component tests", null, onComponents),
            SettingsRow("Attributions", null, onAttributions),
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
