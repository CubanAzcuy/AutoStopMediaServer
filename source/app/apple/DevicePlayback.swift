import SdkJellyfin
import SdkSession
import SwiftMultiplatformRuntime

/// Apple's players don't say what they play: a fixed list for the one this build uses.
func platformDevicePlayback() -> DevicePlayback {
    #if targetEnvironment(macCatalyst) || os(macOS)
    DevicePlayback { .appleAVPlayer }
    #else
    DevicePlayback { .appleEngine }
    #endif
}

/// Nothing to read here.
@Composable
func KnowsWhatThisDevicePlays() {}
