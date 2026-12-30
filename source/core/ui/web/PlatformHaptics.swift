import CoreDeviceWeb
import SwiftMultiplatform

// Compose's haptic feedback, as much of it as the shared code asks for.

enum HapticFeedbackType {
    case segmentTick
}

protocol HapticFeedback {
    func performHapticFeedback(_ type: HapticFeedbackType)
}

private struct BrowserHaptics: HapticFeedback {
    func performHapticFeedback(_ type: HapticFeedbackType) { vibrate(milliseconds: 5) }
}

let LocalHapticFeedback = staticCompositionLocalOf { BrowserHaptics() as any HapticFeedback }
