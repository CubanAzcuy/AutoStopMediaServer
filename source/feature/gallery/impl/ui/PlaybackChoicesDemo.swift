import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// What will play, on a glass card; OK on a line opens its options, picking one updates the card.
@Composable
func PlaybackChoicesDemo(onBack: @escaping () -> Void) {
    // The demo plays the presenter: it keeps the picks.
    let choices = remember { mutableStateOf(samplePlaybackChoices) }
    let picking = remember { mutableStateOf(PlaybackSetting?.none) }
    DemoScreen(
        .playbackChoices,
        onBack: onBack,
        overlay: { _ in
            if let setting = picking.value {
                PlaybackOptionsSheet(
                    setting,
                    choices.value,
                    onSelect: { choices.value = choices.value.picking(setting, id: $0) },
                    onDismiss: { picking.value = nil },
                )
            }
        },
    ) { hazeState in
        HourGlassCard(
            hazeState: hazeState,
            modifier: Modifier.empty.widthIn(max: 560).fillMaxWidth(),
            contentPadding: 16,
        ) {
            PlaybackSummary(choices.value, onOpen: { picking.value = $0 })
        }
    }
}
