import SwiftMultiplatform
import SwiftMultiplatformRuntime

@Composable
public func platformDeviceKind() -> DeviceKind {
    #if os(tvOS)
    .tv
    #elseif targetEnvironment(macCatalyst)
    .desk
    #else
    .phone
    #endif
}
