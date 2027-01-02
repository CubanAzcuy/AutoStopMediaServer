import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let sections: [(label: String, icon: CircleIcon)] = [
    ("Home", .home), ("Movies", .movies), ("Shows", .shows),
]

/// The signed-in app's shape with made-up titles: the tabs at the bottom of a phone and at the top
/// elsewhere, over the content.
@Composable
func TabBarsDemo(onBack: @escaping () -> Void) {
    let section = remember { mutableStateOf(0) }
    BackdropBackground(modifier: underPlatformTopBar()) { hazeState in
        CompositionLocalProvider(LocalHazeState.provides(hazeState)) {
            ProvideTopBarScroll {
                TabBarsShell(
                    section: section.value,
                    onSection: { section.value = $0 },
                    hazeState: hazeState,
                    onBack: onBack,
                )
            }
        }
    }
}

@Composable
private func TabBarsShell(
    section: Int,
    onSection: @escaping (Int) -> Void,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
    let phone = LocalLayoutStyle.current == .phone
    let tabs = sections.enumerated()
        .map {
            TabItem(
                key: $0.offset,
                label: $0.element.label,
                icon: $0.element.icon,
                selected: section == $0.offset,
            )
        }
    let top: CGFloat = phone ? glassTopBarHeight() : tabBarHeight()
    let bottom: CGFloat = phone ? glassTabBarHeight() : 16
    Box(Modifier.empty.fillMaxSize()) {
        SectionContent(section, top: top, bottom: bottom, hazeState: hazeState)
        if phone {
            PhoneBars(
                tabs,
                section: section,
                hazeState: hazeState,
                onSection: onSection,
                onBack: onBack,
            )
        } else {
            WideBar(tabs, hazeState: hazeState, onSection: onSection, onBack: onBack)
        }
    }
}

@Composable
private func SectionContent(
    _ section: Int,
    top: CGFloat,
    bottom: CGFloat,
    hazeState: HazeState,
) {
    Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)) {
        key(section) {
            if section == 0 {
                SampleShelves(top: top + 8, bottom: bottom)
            } else {
                SampleGrid(prefix: sections[section].label, top: top, bottom: bottom)
            }
        }
    }
}

/// The phone's bars: the title at the top, the tabs at the bottom.
@Composable
private func PhoneBars(
    _ tabs: [TabItem],
    section: Int,
    hazeState: HazeState,
    onSection: @escaping (Int) -> Void,
    onBack: @escaping () -> Void,
) {
    Box(Modifier.empty.fillMaxSize()) {
        GlassTopBar(
            sections[section].label,
            hazeState: hazeState,
            modifier: Modifier.empty.align(.topCenter),
            start: {
                TopBarBackButton(hazeState: hazeState, onClick: onBack)
            },
            end: {
                Avatar(userId: "Alex", name: "Alex", size: 36, onClick: {})
            },
        )
        GlassTabBar(
            tabs,
            hazeState: hazeState,
            onClick: { onSection($0.key) },
            modifier: Modifier.empty.align(.bottomCenter),
        )
    }
}

@Composable
private func WideBar(
    _ tabs: [TabItem],
    hazeState: HazeState,
    onSection: @escaping (Int) -> Void,
    onBack: @escaping () -> Void,
) {
    if showsBackButton(layout: LocalLayoutStyle.current, input: LocalInputStyle.current) {
        BarGlass(hazeState: hazeState)
    }
    TabBar(
        tabs,
        hazeState: hazeState,
        onClick: { onSection($0.key) },
        start: {
            GlassBackButton(hazeState: hazeState, onClick: onBack)
        },
        end: {
            Avatar(userId: "Alex", name: "Alex", size: 40, onClick: {})
        },
    )
}
