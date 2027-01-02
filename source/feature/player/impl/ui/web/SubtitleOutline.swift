import SwiftMultiplatform

/// The black copy drawn under subtitle letters. A web page strokes no text, so it is a dark glow
/// around them.
func subtitleOutline(_ style: TextStyle, width: CGFloat) -> TextStyle {
    style.copy(
        color: Color(0xFF00_0000),
        shadow: Shadow(color: Color(0xFF00_0000), blurRadius: width),
    )
}
