import CoreUILogic
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The parts of a list of titles that another feature draws, handed in by the app: a list knows
/// cards, not what a title's page is.
public struct TitleSlots {
    /// The page of the selected title, in the right panel.
    public var page:
        (_ card: ShelfCard, _ keys: TitlePageKeys?, _ scroll: ScrollState, _ modifier: Modifier) ->
            Void
    /// A show opened from the list, in place of the list: its episodes. `onLeave`: back to the
    /// list.
    public var show:
        (_ show: ShelfCard, _ kept: TitleListKept, _ onLeave: @escaping () -> Void) -> Void
    /// From now on Play shows the video the other way (in the terminal, or in the player's window).
    public var useOtherPicture: () -> Void

    public init(
        page: @escaping (ShelfCard, TitlePageKeys?, ScrollState, Modifier) -> Void,
        show: @escaping (ShelfCard, TitleListKept, @escaping () -> Void) -> Void,
        useOtherPicture: @escaping () -> Void,
    ) {
        self.page = page
        self.show = show
        self.useOtherPicture = useOtherPicture
    }
}
