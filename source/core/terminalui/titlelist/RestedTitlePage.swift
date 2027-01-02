import CoreUILogic
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// A title's page is asked for when the selection has rested this long on it, not for every row
/// passed on the way.
private let restMillis = 250

/// The page of `card` in the right panel: what the list knows at once, and its own page (`page`,
/// with a store of its own from `kept`) when the selection has rested on it.
@Composable
public func RestedTitlePage(
    _ card: ShelfCard?,
    kept: TitleListKept,
    modifier: Modifier = .empty,
    page: @escaping (ShelfCard) -> Void,
) {
    let rested = remember { mutableStateOf(String?.none) }
    LaunchedEffect(card?.id) { _ in
        guard let id = card?.id else { return }
        if rested.value != nil { try? await delay(restMillis) }
        if !Task.isCancelled { rested.value = id }
    }
    if let card {
        if rested.value == card.id {
            key(card.id) {
                CompositionLocalProvider(LocalViewModelStoreOwner.provides(kept.title(card.id))) {
                    page(card)
                }
            }
        } else {
            Panel(card.title, modifier: modifier) { CardSummary(card) }
        }
    } else {
        Panel("Title", modifier: modifier) { Text("Nothing selected.", style: .dim) }
    }
}
