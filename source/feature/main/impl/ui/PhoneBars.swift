import CorePresenter
import CoreUI
import CoreUILogic
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The phone style's bars: one at the top that names the section, with the avatar at its end, and
/// the tabs floating at the bottom. Call it in the screen's `Box`.
@Composable
func PhoneBars(_ state: MainState, hazeState: HazeState, events: EventSink<MainEvent>) {
    GlassTopBar(
        state.homeOnly ? MainTab.home.label : state.selected.label,
        hazeState: hazeState,
        modifier: Modifier.empty.align(.topCenter),
        end: {
            if let account = state.account {
                AccountAvatar(account, onClick: { events(.accountClicked) })
            }
        },
        titleOnScroll: !state.homeOnly && (state.selected == .movies || state.selected == .shows),
    )
    if !state.homeOnly {
        GlassTabBar(
            tabItems(state),
            hazeState: hazeState,
            onClick: { tabPicked($0.key, state: state, events: events) },
            modifier: Modifier.empty.align(.bottomCenter),
        )
    }
}
