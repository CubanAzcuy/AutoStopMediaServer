import SdkJellyfin
import SdkSession

/// mpv plays the file as it is: what the Linux app tells a server for libmpv, so the server
/// converts only what mpv can't read.
func platformDevicePlayback() -> DevicePlayback { DevicePlayback { .libmpv } }
