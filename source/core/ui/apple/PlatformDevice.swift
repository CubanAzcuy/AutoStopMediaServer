import SwiftMultiplatform
import SwiftMultiplatformRuntime

@Composable
public func platformDeviceKind() -> DeviceKind {
    #if os(tvOS)
    return DeviceKind.tv
    #elseif targetEnvironment(macCatalyst)
    return DeviceKind.desk
    #else
    return DeviceKind.phone
    #endif
}
