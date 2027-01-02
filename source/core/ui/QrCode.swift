import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The quiet squares around a code. Scanners need at least 1; 2 is safer from across a room.
private let quietSquares = 2

/// A `size` square QR code for `data`, dark on light (many phone scanners can't read it inverted).
/// Text too long for a code is shown as text instead.
@Composable
public func QrCode(
    _ data: String,
    modifier: Modifier = .empty,
    size: CGFloat = 200,
    contentDescription: String = "QR code",
) {
    let matrix = remember(data) { QrMatrix(data) }
    if let matrix {
        Canvas(
            modifier.size(size).background(Color(1, 1, 1)),
            contentDescription: contentDescription,
        ) { scope in
            let cell = scope.size.width / CGFloat(matrix.size + 2 * quietSquares)
            for row in 0..<matrix.size {
                for column in 0..<matrix.size where matrix[column, row] {
                    // Edges on whole points, so no seams show between squares.
                    let left = (CGFloat(column + quietSquares) * cell).rounded(.down)
                    let top = (CGFloat(row + quietSquares) * cell).rounded(.down)
                    let right = (CGFloat(column + quietSquares + 1) * cell).rounded(.up)
                    let bottom = (CGFloat(row + quietSquares + 1) * cell).rounded(.up)
                    scope.drawRect(
                        Color(0, 0, 0),
                        topLeft: CGPoint(x: left, y: top),
                        size: CGSize(width: right - left, height: bottom - top),
                    )
                }
            }
        }
    } else {
        Box(modifier.size(size).background(Color(1, 1, 1)).padding(8), contentAlignment: .center) {
            BasicText(
                data,
                style: LocalAppTypography.current.bodySmall.copy(color: Color(0, 0, 0)),
            )
        }
    }
}
