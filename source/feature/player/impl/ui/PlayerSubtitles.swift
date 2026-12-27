import CoreUI
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

// The subtitles over the video, drawn here: text (SRT, ASS, WebVTT) as outlined white text at the bottom, pictures (PGS, DVD, DVB, where the
// player hands them over) where the file places them.

/// Sizes for a TV; in a window worked by touch or a mouse, for reading at arm's length.
private let subtitleSize: CGFloat = 30
private let subtitleLineHeight: CGFloat = 38
private let armsLength: CGFloat = 0.6
/// Thickness of the black outline round the letters, so they read on any picture.
private let outlineWidth: CGFloat = 6

/// Whatever `engine` is showing as subtitles right now, over the whole screen.
@Composable
func PlayerSubtitles(engine: any VideoEngine, modifier: Modifier = .empty) {
    let text = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.subtitleText } }.value
    let tv = LocalDeviceKind.current == .tv
    let side: CGFloat = tv ? 96 : 16
    let bottom: CGFloat = tv ? 56 : 32
    Box(modifier) {
        // Picture subtitles: the library draws them on Android and Linux only; on Apple the engine draws its own.
        #if os(Android) || os(Linux)
        if let library = engine as? LibraryVideoEngine {
            SubtitlePictures(engine: library.player, modifier: Modifier.empty.fillMaxSize())
        }
        #endif
        if !text.isEmpty {
            OutlinedText(text: text, scale: tv ? 1 : armsLength,
                         modifier: Modifier.empty.align(.bottomCenter).padding(start: side, end: side, bottom: bottom))
        }
    }
}

/// White text with a black outline: the outline drawn first, the text on top.
@Composable
private func OutlinedText(text: String, scale: CGFloat, modifier: Modifier) {
    let style = LocalAppTypography.current.bodyLarge.copy(fontSize: (subtitleSize * scale).sp, textAlign: .center,
                                                          lineHeight: (subtitleLineHeight * scale).sp)
    Box(modifier) {
        BasicText(text, style: style.copy(color: Color(0xFF000000), drawStyle: Stroke(width: outlineWidth * scale, join: .round)))
        BasicText(text, style: style.copy(color: Color(0xFFFFFFFF)))
    }
}
