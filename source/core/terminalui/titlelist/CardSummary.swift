import CoreUILogic
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// What the list already knows of a title, while its page is not asked for yet.
@Composable
public func CardSummary(_ card: ShelfCard, modifier: Modifier = .empty) {
    Column(modifier.fillMaxSize().padding(horizontal: 1), spacing: 1) {
        // The facts start with the year, which is all the subtitle says.
        if let facts = card.facts ?? card.subtitle { Text(facts, color: .cyan) }
        CardStatus(card)
        if let overview = card.overview { Text(overview) }
    }
}

/// Watched, or how far.
@Composable
public func CardStatus(_ card: ShelfCard, modifier: Modifier = .empty) {
    if card.watched {
        Text("✓ Watched", modifier: modifier, color: .green)
    } else if let progress = card.progress {
        Text(progressLine(progress), modifier: modifier, color: .green)
    }
}
