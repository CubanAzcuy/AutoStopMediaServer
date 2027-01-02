import CorePresenter
import CoreUI
import CoreUILogic
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The tabs as the bars show them; an item's key is the tab's place in `state.tabs`.
func tabItems(_ state: MainState) -> [TabItem] {
    state.tabs.enumerated()
        .map { index, tab in
            TabItem(
                key: index,
                label: tab.label,
                icon: iconOf(tab),
                selected: tab == state.selected,
            )
        }
}

/// The tab with this key was picked in a bar.
func tabPicked(_ key: Int, state: MainState, events: EventSink<MainEvent>) {
    if key < state.tabs.count { events(.tabSelected(state.tabs[key])) }
}

/// A toggle per tab except Search; its key is the tab's place in `tabs`.
func toggles(for tabs: [MainTab], selected: MainTab) -> [Toggle] {
    var made: [Toggle] = []
    for (index, tab) in tabs.enumerated() where tab != .search {
        made.append(Toggle(label: tab.label, key: index, selected: tab == selected))
    }
    return made
}

private func iconOf(_ tab: MainTab) -> CircleIcon {
    switch tab {
        case .home: .home
        case .movies: .movies
        case .shows: .shows
        case .search: .search
    }
}

/// What's at the tray's end: the gear (Settings), then the account.
@Composable
func BarEnd(account: MainAccount?, hazeState: HazeState, events: EventSink<MainEvent>) {
    SettingsAction(hazeState: hazeState, onClick: { events(.settingsClicked) })
    if let account {
        AccountAvatar(account, onClick: { events(.accountClicked) })
    }
}

func eventOf(_ row: AccountMenuRow) -> MainEvent {
    switch row {
        case .settings: .settingsClicked
        case .switchAccount: .switchAccountClicked
        case .signOut: .signOutClicked
    }
}

@Composable
func AccountAvatar(_ account: MainAccount, onClick: @escaping () -> Void) {
    Avatar(
        userId: account.id,
        name: account.name,
        imageUrl: account.pictureUrl,
        size: avatarSize,
        onClick: onClick,
    )
}

@Composable
func SigningOut(hazeState: HazeState) {
    let colors = LocalGlassColors.current
    Box(Modifier.empty.fillMaxSize(), contentAlignment: .center) {
        HourGlassCard(hazeState: hazeState, contentPadding: 16, tint: colors.shade(0.55)) {
            BasicText(
                "Signing out…",
                style: LocalAppTypography.current.titleMedium.copy(color: colors.onGlass),
            )
        }
    }
}
