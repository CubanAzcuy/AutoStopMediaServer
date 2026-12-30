import SdkJellyfin
import SdkSession
import SwiftMultiplatformRuntime

/// What nearly every browser plays. The player for the web will say more.
func platformDevicePlayback() -> DevicePlayback { DevicePlayback { .basic } }

/// A browser is not asked yet: there is no player.
@Composable
func KnowsWhatThisDevicePlays() {}
