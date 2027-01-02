import SwiftMultiplatformRuntime

/// One component test screen. `onBack` is the phone style's Back button.
@Composable
// A table: one line for each screen.
// swiftlint:disable:next cyclomatic_complexity
public func ComponentDemoScreen(_ demo: Demo, onBack: @escaping () -> Void) {
    switch demo {
        case .tabTray: TabTrayDemo(onBack: onBack)
        case .searchField: SearchFieldDemo(onBack: onBack)
        case .textField: TextFieldDemo(onBack: onBack)
        case .topBar: TopBarDemo(onBack: onBack)
        case .stepDots: StepDotsDemo(onBack: onBack)
        case .buttons: ButtonsDemo(onBack: onBack)
        case .icons: IconsDemo(onBack: onBack)
        case .toggleGroup: ToggleGroupDemo(onBack: onBack)
        case .panels: PanelsDemo(onBack: onBack)
        case .playback: PlaybackDemo(onBack: onBack)
        case .backdrop: BackdropDemo(onBack: onBack)
        case .serverButtons: ServerButtonsDemo(onBack: onBack)
        case .typography: TypographyDemo(onBack: onBack)
        case .departureBoard: DepartureBoardDemo(onBack: onBack)
        case .badges: BadgesDemo(onBack: onBack)
        case .playbackChoices: PlaybackChoicesDemo(onBack: onBack)
        case .vhsSpines: VhsSpinesDemo(onBack: onBack)
        case .shelves: ShelvesDemo(onBack: onBack)
        case .posterGrid: PosterGridDemo(onBack: onBack)
        case .tabBars: TabBarsDemo(onBack: onBack)
        case .sheets: SheetsDemo(onBack: onBack)
        case .cardsAndStatus: CardsAndStatusDemo(onBack: onBack)
        case .scenes: ScenesDemo(onBack: onBack)
    }
}
