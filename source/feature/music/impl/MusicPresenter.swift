import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatformRuntime

/// Nothing to load or do yet: Settings is in Main's bar.
@Instantiable
public struct MusicPresenter: Presenter, Instantiable {
    public init() {}

    @Composable
    public func present(navigator: any Navigator) -> Screen<MusicState, MusicEvent> {
        Screen(MusicState(opened: true), rememberEventSink { (_: MusicEvent) in })
    }
}
