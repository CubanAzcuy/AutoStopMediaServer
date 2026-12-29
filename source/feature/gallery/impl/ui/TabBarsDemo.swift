import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let sections: [(label: String, icon: CircleIcon)] = [("Home", .home), ("Movies", .movies), ("Shows", .shows)]

/// The signed-in app's shape with made-up titles: the tabs at the bottom of a phone and at the top elsewhere, over the content.
@Composable
func TabBarsDemo(onBack: @escaping () -> Void) {
    let section = remember { mutableStateOf(0) }
    BackdropBackground(modifier: underPlatformTopBar()) { hazeState in
        CompositionLocalProvider(LocalHazeState.provides(hazeState)) {
            TabBarsShell(section: section, hazeState: hazeState, onBack: onBack)
        }
    }
}

@Composable
private func TabBarsShell(section: MutableState<Int>, hazeState: HazeState, onBack: @escaping () -> Void) {
    let phone = LocalLayoutStyle.current == .phone
    let tabs = sections.enumerated().map {
        TabItem(key: $0.offset, label: $0.element.label, icon: $0.element.icon, selected: section.value == $0.offset)
    }
    let top: CGFloat = phone ? glassTopBarHeight() : tabBarHeight()
    let bottom: CGFloat = phone ? glassTabBarHeight() : 16
    let windowLeading = windowButtonsInset().leading
    let side = screenSidePadding()
    Box(Modifier.empty.fillMaxSize()) {
        Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)) {
            key(section.value) {
                if section.value == 0 {
                    SampleShelves(top: top + 8, bottom: bottom)
                } else {
                    SampleGrid(prefix: sections[section.value].label, top: top, bottom: bottom)
                }
            }
        }
        if phone {
            GlassTopBar(sections[section.value].label, hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
                HourGlassButton("Back", hazeState: hazeState, onClick: onBack)
            }, end: {
                Avatar(userId: "Alex", name: "Alex", size: 36, onClick: {})
            })
            GlassTabBar(tabs, hazeState: hazeState, onClick: { section.value = $0.key }, modifier: Modifier.empty.align(.bottomCenter))
        } else {
            TabBar(tabs, hazeState: hazeState, onClick: { section.value = $0.key }, start: {
                GlassBackButton(hazeState: hazeState, onClick: onBack,
                                modifier: Modifier.empty.padding(start: max(windowLeading - side, 0)))
            }, end: {
                Avatar(userId: "Alex", name: "Alex", size: 40, onClick: {})
            })
        }
    }
}
