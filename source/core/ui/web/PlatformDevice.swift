import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Narrower than this, the window is held like a phone.
private let phoneWidth: CGFloat = 600

/// A browser doesn't say what it runs on; the window's width chooses the sizes, and follows a
/// window that changes.
@Composable
public func platformDeviceKind() -> DeviceKind {
    LocalWindowInfo.current.containerSize.width < phoneWidth ? .phone : .desk
}
