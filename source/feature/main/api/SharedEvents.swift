import CorePresenter

/// Events any screen under Main (Home, Movies, Shows) can send. Each tab's event enum conforms, with `case itemClicked(String)`, so what
/// draws a card can send the click for any of them.
public protocol SharedEvents: UiEvent {
    /// A card was clicked: open the title with this id.
    static func itemClicked(_ itemId: String) -> Self
}
