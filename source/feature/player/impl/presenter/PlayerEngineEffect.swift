import FeaturePlayerApi
import SwiftMultiplatformRuntime

/// Holds the video player for as long as it should live. Where the engines keep playing while
/// hidden (a web page or a Mac window that is covered or minimised: people keep watching or
/// listening), from the screen's opening until it goes. Elsewhere (a phone or a TV app sent to the
/// background) from start to stop, as the system expects.
func PlayerEngineEffect(
    _ engines: any VideoEngineFactory,
    file: StaticString = #fileID,
    line: UInt = #line,
    column: UInt = #column,
    effect: @escaping () -> (() -> Void),
) {
    if engines.keepsPlayingWhileHidden {
        DisposableEffect(2, file: file, line: line, column: column, effect: effect)
    } else {
        LifecycleStartEffect(2, file: file, line: line, column: column, effect: effect)
    }
}
