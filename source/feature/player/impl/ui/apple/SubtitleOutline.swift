import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The black copy drawn under subtitle letters: their outline, stroked.
func subtitleOutline(_ style: TextStyle, width: CGFloat) -> TextStyle {
    style.copy(color: Color(0xFF00_0000), drawStyle: Stroke(width: width, join: .round))
}
