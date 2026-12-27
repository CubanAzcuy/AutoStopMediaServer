import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Android phones and televisions run the same app: the UI mode says which, while it runs.
@Composable
public func platformDeviceKind() -> DeviceKind {
    // Configuration.UI_MODE_TYPE_MASK and UI_MODE_TYPE_TELEVISION.
    LocalConfiguration.current.uiMode & 0x0F == 4 ? .tv : .phone
}
