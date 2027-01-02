import CoreFontsWeb
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import TileUI

/// What tests/web/run.ts asks the page to show.
final class Pictures {
    let shown = mutableStateOf([String]())
    let made = mutableStateOf(nil as ImageBitmap?)
    let decoded = mutableStateOf(nil as ImageBitmap?)
    /// What the last decoding came to.
    var result = ""
}

@Composable
func PicturePage(_ pictures: Pictures) {
    Column {
        BasicText(
            "Hamburgefonstiv 0123",
            style: TextStyle(
                fontSize: .sp(32),
                fontFamily: bundledFontFamily("Anton", [.normal]),
            ),
        )
        for (number, address) in pictures.shown.value.enumerated() {
            key(number) {
                AsyncImage(
                    urlString: address,
                    contentDescription: "picture \(number)",
                    modifier: Modifier.empty.size(40),
                    placeholder: ColorPainter(Color(0.5, 0.5, 0.5)),
                    error: ColorPainter(Color(1, 0, 0)),
                    contentScale: .crop,
                )
            }
        }
        if let made = pictures.made.value {
            Image(bitmap: made, contentDescription: "made", modifier: Modifier.empty.size(40))
        }
        if let decoded = pictures.decoded.value {
            Image(
                bitmap: decoded,
                contentDescription: "decoded",
                modifier: Modifier.empty.size(40),
            )
        }
    }
}
