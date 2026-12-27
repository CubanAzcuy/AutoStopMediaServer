import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Which of the gallery's sheets is open.
private enum GallerySheetKind: Equatable {
    case confirm, notice, pin, address, linkCode
}

/// What the gallery's parts have been set to.
private struct GalleryPartsState: Equatable {
    var sheet: GallerySheetKind?
    var panelOpen = false
    var address = ""
    var query = ""
    var volume: Float = 0.4
    var playing = false
    var tab = 0
}

private let partsTabs = ["Home", "Movies", "Shows"]
private let longText = Array(repeating: "A made-up story about a town by the sea, and the people who keep its lamps lit.", count: 20)
    .joined(separator: " ")

/// The parts that no screen uses yet, and the sheets.
@Composable
func GalleryParts(hazeState: HazeState) {
    let state = remember { mutableStateOf(GalleryPartsState()) }
    let parts = state.value
    let colors = LocalGlassColors.current
    let typography = LocalAppTypography.current
    let scroll = rememberScrollState()

    Column(Modifier.empty.fillMaxWidth(), spacing: 20) {
        TabTray(partsTabs.enumerated().map { Toggle(label: $0.element, key: $0.offset, selected: parts.tab == $0.offset) },
                onTabSelected: { state.value.tab = $0.key }, hazeState: hazeState, searchPosition: .end)
        HourGlassSearchField(hazeState: hazeState, query: parts.query, onQueryChange: { state.value.query = $0 })
        HourGlassRow(onClick: { state.value.sheet = .confirm }) { ink in
            BasicText("Confirm sheet", style: typography.labelLarge.copy(color: ink))
        }
        HourGlassRow(onClick: { state.value.sheet = .notice }) { ink in
            BasicText("Notice sheet", style: typography.labelLarge.copy(color: ink))
        }
        HourGlassRow(onClick: { state.value.sheet = .pin }) { ink in
            BasicText("PIN sheet", style: typography.labelLarge.copy(color: ink))
        }
        HourGlassRow(onClick: { state.value.sheet = .address }) { ink in
            BasicText("Address sheet", style: typography.labelLarge.copy(color: ink))
        }
        HourGlassRow(onClick: { state.value.sheet = .linkCode }) { ink in
            BasicText("Link code sheet", style: typography.labelLarge.copy(color: ink))
        }
        HourGlassRow(onClick: { state.value.panelOpen = !parts.panelOpen }) { ink in
            BasicText("Side panel", style: typography.labelLarge.copy(color: ink))
        }
        Box(Modifier.empty.fillMaxWidth().height(160), contentAlignment: .centerEnd) {
            HourGlassSidePanel(visible: parts.panelOpen, side: .end, hazeState: hazeState) {
                BasicText("Options", style: typography.titleMedium.copy(color: colors.onGlass))
            }
        }
        PlaybackBar(hazeState: hazeState, onPrevious: {}, onPlayPause: { state.value.playing = !parts.playing }, onNext: {},
                    isPlaying: parts.playing, onPreviousChapter: {}, onNextChapter: {})
        SettingsAction(hazeState: hazeState, onClick: {})
        GlassSlider(value: parts.volume, onValueChange: { state.value.volume = $0 }, hazeState: hazeState,
                    modifier: Modifier.empty.widthIn(max: 420))
        HourGlassCard(hazeState: hazeState, modifier: Modifier.empty.widthIn(max: 420).height(140)) {
            Box(Modifier.empty.fillMaxSize().dpadScrollable(scroll)) {
                BasicText(longText, style: typography.bodyMedium.copy(color: colors.onGlass))
            }
        }
    }

    switch parts.sheet {
    case .confirm:
        ConfirmSheet(title: "Leave?", message: "Watching time keeps counting while you are away.", confirmLabel: "Leave",
                     cancelLabel: "Keep watching", onConfirm: { state.value.sheet = nil }, onDismiss: { state.value.sheet = nil })
    case .notice:
        NoticeSheet(title: "Can't play this now", message: "It is past bedtime.", onOk: { state.value.sheet = nil })
    case .pin:
        PinSheet("Enter Alex's PIN", message: "Any four digits.", onEntered: { _ in state.value.sheet = nil },
                 onDismiss: { state.value.sheet = nil })
    case .address:
        AddressSheet(title: "Where is the server?", message: "A made-up sheet: type an address.", address: parts.address, label: "Address",
                     submitLabel: "Look it up", notice: parts.address.isEmpty ? nil : "Looking it up…",
                     onAddressChange: { state.value.address = $0 }, onSubmit: {}, onDismiss: { state.value.sheet = nil })
    case .linkCode:
        LinkCodeSheet(title: "Link a service", message: "Scan the code, or type it at media.example/link.", code: "K7QX2M",
                      url: "https://media.example/link", actionLabel: "Cancel", onAction: { state.value.sheet = nil },
                      onClose: { state.value.sheet = nil })
    case nil:
        break
    }
}
