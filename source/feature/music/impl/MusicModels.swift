import CorePresenter

public struct MusicState: UiState {
    public var title: String
    public var opened: Bool

    public init(title: String = "Music", opened: Bool = false) {
        self.title = title
        self.opened = opened
    }
}

/// The tab's events. None yet: Settings is in Main's bar.
public enum MusicEvent: UiEvent {}
