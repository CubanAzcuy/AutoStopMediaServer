import CorePresenter
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Presentational only: the Music tab's content, under the shell's bar. The shell draws the
/// background, the tab bar and Settings, so this is just what goes below them, the same in the
/// phone and the TV style. Empty for now.
@Composable
public func MusicScreen(screen: Screen<MusicState, MusicEvent>, modifier: Modifier = .empty) {
    Box(modifier.fillMaxSize()) {}
}
