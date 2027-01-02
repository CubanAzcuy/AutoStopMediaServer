// swiftlint:disable line_length - SVG path data, kept as one string each
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The Material icons the Kotlin app uses (Apache 2.0), as their paths on a 24 square.

private let lockData =
    "M18,8h-1V6c0,-2.76 -2.24,-5 -5,-5S7,3.24 7,6v2H6c-1.1,0 -2,0.9 -2,2v10c0,1.1 0.9,2 2,2h12c1.1,0 2,-0.9 2,-2V10c0,-1.1 -0.9,-2 -2,-2zM12,17c-1.1,0 -2,-0.9 -2,-2s0.9,-2 2,-2 2,0.9 2,2 -0.9,2 -2,2zM15.1,8H8.9V6c0,-1.71 1.39,-3.1 3.1,-3.1 1.71,0 3.1,1.39 3.1,3.1v2z"
private let plusData = "M19,13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z"
private let rewindData = "M11,18V6l-8.5,6 8.5,6zM11.5,12l8.5,6V6l-8.5,6z"
private let fastForwardData = "M4,18l8.5,-6L4,6v12zM13,6v12l8.5,-6L13,6z"
private let backData = "M20,11H7.83l5.59,-5.59L12,4l-8,8 8,8 1.41,-1.41L7.83,13H20v-2z"
private let viewport: CGFloat = 24

/// A closed padlock.
@Composable
public func LockIcon(
    size: CGFloat,
    color: Color,
    modifier: Modifier = .empty,
    contentDescription: String? = nil,
) {
    VectorIcon(
        data: lockData,
        size: size,
        color: color,
        contentDescription: contentDescription,
        modifier: modifier,
    )
}

/// A plus.
@Composable
public func PlusIcon(size: CGFloat, color: Color, modifier: Modifier = .empty) {
    VectorIcon(
        data: plusData,
        size: size,
        color: color,
        contentDescription: nil,
        modifier: modifier,
    )
}

/// An arrow pointing back.
@Composable
public func BackIcon(color: Color, modifier: Modifier = .empty, size: CGFloat = 20) {
    VectorIcon(
        data: backData,
        size: size,
        color: color,
        contentDescription: nil,
        modifier: modifier,
    )
}

/// Two triangles pointing back.
@Composable
public func RewindIcon(size: CGFloat, color: Color, modifier: Modifier = .empty) {
    VectorIcon(
        data: rewindData,
        size: size,
        color: color,
        contentDescription: nil,
        modifier: modifier,
    )
}

/// Two triangles pointing on.
@Composable
public func FastForwardIcon(size: CGFloat, color: Color, modifier: Modifier = .empty) {
    VectorIcon(
        data: fastForwardData,
        size: size,
        color: color,
        contentDescription: nil,
        modifier: modifier,
    )
}

@Composable
private func VectorIcon(
    data: String,
    size: CGFloat,
    color: Color,
    contentDescription: String?,
    modifier: Modifier = .empty,
) {
    let path = remember(data) { PathParser().parsePathString(data).toPath() }
    Canvas(
        modifier.size(size)
            .semantics { if let contentDescription { $0.contentDescription = contentDescription } }
    ) { scope in
        scope.scale(scope.size.width / viewport, scope.size.height / viewport, pivot: .zero) {
            scope.drawPath(path, color: color)
        }
    }
}
