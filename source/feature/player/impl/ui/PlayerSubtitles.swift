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
/// Between the subtitles and the top of the controls while those show, and how long the subtitles take to move up or back.
private let aboveControls: CGFloat = 8
private let liftMillis = 200

/// Whatever `engine` is showing as subtitles right now, over the whole screen; above the controls while those show (`controlsShown`), which
/// take `controlsHeight` from the bottom of the safe area.
@Composable
func PlayerSubtitles(engine: any VideoEngine, controlsShown: Bool, controlsHeight: MutableState<CGFloat>, modifier: Modifier = .empty) {
    let text = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.subtitleText } }.value
    let tv = LocalDeviceKind.current == .tv
    let side: CGFloat = tv ? 96 : 16
    let rest: CGFloat = tv ? 56 : 32
    let lifted = controlsShown ? max(rest, controlsHeight.value + WindowInsets.safeDrawing.bottom + aboveControls) : rest
    let bottom = animateDpAsState(lifted, animationSpec: .tween(durationMillis: liftMillis))
    Box(modifier) {
        // Picture subtitles: the library draws them, over a video shown whole (fit) at this size. Not with the Mac's AVPlayer, where the
        // server puts them in the video (`VideoEngineFactory.drawsPictureSubtitles`).
        #if !targetEnvironment(macCatalyst)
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
