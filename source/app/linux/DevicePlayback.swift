import SdkJellyfin
import SdkSession
import SwiftMultiplatformRuntime

/// libmpv decodes in software what the computer can't: a fixed list.
func platformDevicePlayback() -> DevicePlayback { DevicePlayback { .libmpv } }

/// Nothing to read here.
@Composable
func KnowsWhatThisDevicePlays() {}
