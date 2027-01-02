/// What a title's VHS spine shows besides its name.
public struct SpineLook: Hashable, Sendable {
    /// The window's picture: the title's own poster, with no fall back to another kind.
    public var posterUrl: String?
    /// The title art, turned on its side down the spine.
    public var logoUrl: String?
    /// The server's colour for the poster (0xRRGGBB). Nil: a rental case.
    public var color: Int?
    /// The rental label's second line: "Drama/Crime".
    public var category: String?
    public var badges: [MediaBadge]

    public init(
        posterUrl: String? = nil,
        logoUrl: String? = nil,
        color: Int? = nil,
        category: String? = nil,
        badges: [MediaBadge] = [],
    ) {
        self.posterUrl = posterUrl
        self.logoUrl = logoUrl
        self.color = color
        self.category = category
        self.badges = badges
    }
}

/// What a shelf or grid card shows. The presenter makes it ready to draw: the card only draws what
/// it is given. Picture addresses carry no token.
public struct ShelfCard: Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    /// The line under the title: "2024", "S1 · E3".
    public var subtitle: String?
    /// The 2:3 picture.
    public var posterUrl: String?
    /// The 16:9 picture for a wide card and for a focused one.
    public var wideUrl: String?
    /// The big picture of a spotlight card.
    public var backdropUrl: String?
    /// An episode's still: a grid draws it across the middle of its show's faded poster
    /// (`posterUrl`).
    public var stillUrl: String?
    /// A spotlight card's badges: age rating, resolution, HDR. A focused poster shows them in its
    /// corner.
    public var badges: [MediaBadge]
    /// What a spotlight card says beside the badges: "1992 · 2h 10m · Western".
    public var facts: String?
    public var overview: String?
    /// "22 min", on a pill in the corner of a grid's poster.
    public var length: String?
    /// How much of it has been watched, 0 to 1.
    public var progress: Double?
    public var watched: Bool
    /// False: it can't play now, so it is faded (it still opens, to say why).
    public var available: Bool
    public var spine: SpineLook

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        posterUrl: String? = nil,
        wideUrl: String? = nil,
        backdropUrl: String? = nil,
        stillUrl: String? = nil,
        facts: String? = nil,
        overview: String? = nil,
        length: String? = nil,
        progress: Double? = nil,
        watched: Bool = false,
        available: Bool = true,
        spine: SpineLook = SpineLook(),
        badges: [MediaBadge] = [],
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.posterUrl = posterUrl
        self.wideUrl = wideUrl
        self.backdropUrl = backdropUrl
        self.stillUrl = stillUrl
        self.badges = badges
        self.facts = facts
        self.overview = overview
        self.length = length
        self.progress = progress
        self.watched = watched
        self.available = available
        self.spine = spine
    }

    /// The picture of a 16:9 card: the wide one, else the backdrop, else the poster.
    public var widePicture: String? { wideUrl ?? backdropUrl ?? posterUrl }

    /// The part of the progress bar to fill; nil: no bar (nothing watched).
    public var shownProgress: Double? {
        guard let progress, progress > 0 else { return nil }
        return min(progress, 1)
    }
}

/// Someone on a `PeopleRow`: name, role ("William Munny", "Director"), their photo.
public struct PersonCardItem: Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var role: String?
    public var imageUrl: String?

    public init(id: String, name: String, role: String? = nil, imageUrl: String? = nil) {
        self.id = id
        self.name = name
        self.role = role
        self.imageUrl = imageUrl
    }
}

/// A picture on a `StillRow`: title ("Chapter 3", "Making of"), subtitle ("12:34", "Featurette ·
/// 4:10").
public struct StillCardItem: Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var subtitle: String?
    public var imageUrl: String?

    public init(id: String, title: String, subtitle: String? = nil, imageUrl: String? = nil) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.imageUrl = imageUrl
    }
}

extension Sequence where Element: Identifiable {
    /// The list with each title once: lazy lists crash on a repeated key, and a server can send one
    /// twice.
    public func oncePerTitle() -> [Element] {
        var seen = Set<Element.ID>()
        return filter { seen.insert($0.id).inserted }
    }
}
