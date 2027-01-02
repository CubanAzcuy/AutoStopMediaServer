import SdkJellyfin
import SdkSession
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

import let CoreUI.runOnce

/// Android's application, which `DeviceMedia` asks; set once the app shows. Main thread only.
@MainActor private var application: JavaObject?

/// Read on every playback, as the Kotlin app does: a cable or headphones change the screen and the
/// sound.
func platformDevicePlayback() -> DevicePlayback {
    DevicePlayback { await readCapabilities() }
}

@MainActor private func readCapabilities() -> JellyfinCapabilities {
    guard let application else { return .basic }
    let media = DeviceMedia(context: application)
    let decoders = media.decoders.map { decoder in
        DeviceFormats.Decoder(
            mimeType: decoder.mimeType,
            isHardware: decoder.isHardware,
            maxWidth: decoder.maxWidth,
            maxHeight: decoder.maxHeight,
            profiles: decoder.profiles.map { .init(profile: $0.profile, level: $0.maxLevel) },
        )
    }
    return JellyfinCapabilities(
        DeviceFormats(
            decoders: decoders,
            passThrough: media.audioPassThrough,
            hdrTypes: Set(media.hdr.map(hdrType)),
        )
    )
}

private func hdrType(_ hdr: DeviceMedia.Hdr) -> JellyfinHdrType {
    switch hdr {
        case .dolbyVision: .dolbyVision
        case .hdr10: .hdr10
        case .hlg: .hlg
        case .hdr10Plus: .hdr10Plus
    }
}

@Composable
func KnowsWhatThisDevicePlays() {
    let context = LocalContext.current
    LaunchedEffect(runOnce) { _ in
        application = context.call("getApplicationContext").object
    }
}
