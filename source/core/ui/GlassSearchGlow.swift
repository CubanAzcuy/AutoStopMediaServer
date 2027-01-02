import SwiftMultiplatform
import SwiftMultiplatformRuntime

// What `HourGlassSearchField` draws while it listens.

/// The glow's layers, each a little larger and fainter.
private let glowLayers = 10
private let glowSpread: CGFloat = 3
private let glowAlpha: Float = 0.07
private let listeningEdge: CGFloat = 1.5

/// The soft red bloom around the field while it listens.
@Composable
func SearchGlow(
    strength: @escaping () -> Float,
    pulse: InfiniteTransitionAnimationState<Float>?,
) {
    Box(
        Modifier.empty.matchParentSize()
            .drawBehind { draw in
                let radius = draw.size.height / 2
                // Stacked translucent rounded rects, each a little larger and fainter: a cheap
                // glow.
                let pulseNow = pulse?.value ?? 1
                let spread = glowSpread * CGFloat(pulseNow)
                let alpha = glowAlpha * strength() * pulseNow
                for layer in stride(from: glowLayers, through: 1, by: -1) {
                    let grow = CGFloat(layer) * spread
                    draw.drawRoundRect(
                        voiceRed.copy(alpha: alpha),
                        topLeft: CGPoint(x: -grow, y: -grow),
                        size: CGSize(
                            width: draw.size.width + grow * 2,
                            height: draw.size.height + grow * 2,
                        ),
                        cornerRadius: radius + grow,
                    )
                }
            }
    ) {}
}

extension Modifier {
    /// The listening edge: drawn (not a border modifier) so the pulse is read while drawing only.
    __consuming func withListeningEdge(
        strength: @escaping () -> Float,
        pulse: InfiniteTransitionAnimationState<Float>?,
    ) -> Modifier {
        drawWithContent { draw in
            draw.drawContent()
            let alpha = strength() * (pulse?.value ?? 1)
            if alpha > 0 {
                draw.drawRoundRect(
                    voiceRed.copy(alpha: alpha),
                    topLeft: CGPoint(x: listeningEdge / 2, y: listeningEdge / 2),
                    size: CGSize(
                        width: draw.size.width - listeningEdge,
                        height: draw.size.height - listeningEdge,
                    ),
                    cornerRadius: draw.size.height / 2,
                    style: .stroke(width: listeningEdge),
                )
            }
        }
    }
}
