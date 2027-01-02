import CoreUILogic

/// Made-up names and titles for the demos of the cards.
public let gallerySampleUsers = ["Alex", "Blair", "Casey", "Devon"]

private let sampleTitles = [
    "The Long Harbour", "Paper Lanterns", "Copper Sky",
    "A Very Long Title That Will Not Fit on One Line",
    "Night Ferry", "Orchard Road", "Salt and Iron", "The Quiet Hour", "Winter Kites",
    "Blue Meridian",
    "Small Engines", "Lighthouse", "Red Orchard", "The Cartographer", "Glass River",
    "Summer Static", "Ninth Floor",
    "Harvest Moon",
]

/// Cards with every state a shelf shows: progress, watched, a length pill and one that can't play
/// now. `prefix` keeps the ids of two rows apart.
public func gallerySampleCards(_ prefix: String) -> [ShelfCard] {
    sampleTitles.enumerated()
        .map { index, title in
            ShelfCard(
                id: "\(prefix)\(index)",
                title: title,
                subtitle: index % 3 == 0 ? "S1 · E\(index + 1)" : "20\(10 + index)",
                facts: "1992 · PG · 1h 52m · 4K",
                overview:
                    """
                    A made-up story about a town by the sea, and the people who keep its lamps \
                    lit.
                    """,
                length: index % 4 == 0 ? "22 min" : nil,
                progress: index % 3 == 0 ? 0.35 : nil,
                watched: index % 5 == 1,
                available: index != 7,
            )
        }
}

public let gallerySamplePeople = gallerySampleUsers.map {
    PersonCardItem(id: $0, name: $0, role: "Director")
}

public let gallerySampleChapters = (1...6)
    .map { StillCardItem(id: "\($0)", title: "Chapter \($0)", subtitle: "12:34") }
