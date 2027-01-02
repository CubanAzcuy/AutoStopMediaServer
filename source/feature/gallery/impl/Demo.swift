import FeatureGalleryApi

/// Every component test screen, in the order the gallery lists them: the Kotlin app's, then the
/// parts only this app's gallery shows. The raw value is the demo's name, which its key carries.
public enum Demo: String, CaseIterable, Equatable, Sendable {
    case tabTray = "TabTray"
    case searchField = "SearchField"
    case textField = "TextField"
    case topBar = "TopBar"
    case stepDots = "StepDots"
    case buttons = "Buttons"
    case icons = "Icons"
    case toggleGroup = "ToggleGroup"
    case panels = "Panels"
    case playback = "Playback"
    case backdrop = "Backdrop"
    case serverButtons = "ServerButtons"
    case typography = "Typography"
    case departureBoard = "DepartureBoard"
    case badges = "Badges"
    case playbackChoices = "PlaybackChoices"
    case vhsSpines = "VhsSpines"

    case shelves = "Shelves"
    case posterGrid = "PosterGrid"
    case tabBars = "TabBars"
    case sheets = "Sheets"
    case cardsAndStatus = "CardsAndStatus"
    case scenes = "Scenes"

    /// The demo `key` opens; nil for a name that isn't in the list.
    public init?(key: ComponentDemo) { self.init(rawValue: key.id) }

    public var key: ComponentDemo { ComponentDemo(id: rawValue) }

    public var title: String {
        switch self {
            case .tabTray: "Tab tray"
            case .searchField: "Search field"
            case .textField: "Text fields"
            case .topBar: "Top bar"
            case .stepDots: "Step dots"
            case .buttons: "Buttons"
            case .icons: "Icons"
            case .toggleGroup: "Toggle group"
            case .panels: "Side panels"
            case .playback: "Playback bar"
            case .backdrop: "Background image"
            case .serverButtons: "Server buttons"
            case .typography: "Typography"
            case .departureBoard: "Departure board"
            case .badges: "Badges"
            case .playbackChoices: "What will play"
            case .vhsSpines: "VHS spines"
            case .shelves: "Shelves"
            case .posterGrid: "Poster grid"
            case .tabBars: "Tab bars"
            case .sheets: "Sheets"
            case .cardsAndStatus: "Cards and status"
            case .scenes: "Scenes"
        }
    }

    public var hint: String {
        switch self {
            case .tabTray:
                """
                LEFT/RIGHT moves the highlight, OK selects. Search is the leftmost tab; BACK \
                closes it.
                """
            case .searchField: "OK to type. LEFT at the start of the text reaches the mic."
            case .textField:
                "Fields inside a glass card. OK starts typing; the keyboard's action key stops."
            case .topBar:
                """
                Scaffold + top app bar. Switch title placement and actions; the outline is the \
                content padding.
                """
            case .stepDots: "Progress through a short flow. Back and Next move the current step."
            case .buttons:
                "Glass buttons and circle buttons. Circle buttons show their label when focused."
            case .icons:
                "Every icon drawn in code, at button size and large. OK on Play morphs it to Pause."
            case .toggleGroup:
                """
                The tray without search, for any set of tabs. LEFT/RIGHT moves the highlight, OK \
                selects.
                """
            case .panels: "Open a panel from either side and cycle its width. BACK closes it."
            case .playback: "Previous, play/pause and next. OK on play/pause morphs the icon."
            case .backdrop:
                """
                Pick a picture (or its colour field) and a glass card or full-screen glass. The \
                slider sets the blur.
                """
            case .serverButtons:
                """
                Glass buttons with the Jellyfin and Plex icons. Focusing one recolours the \
                background.
                """
            case .typography: "Font, size, weight, spacing and line height for each kind of text."
            case .departureBoard:
                """
                A loading screen like a Tokyo platform board. Pick the language and where it is \
                heading.
                """
            case .badges:
                """
                Resolution, age rating and HDR badges, drawn in code. Each row is shown small and \
                large.
                """
            case .playbackChoices:
                """
                The version, audio and subtitles that Play will use. OK on a line opens its \
                options; BACK closes.
                """
            case .vhsSpines:
                """
                Tapes seen from the spine, drawn in code: the title runs down it, with its rating \
                and picture window.
                """
            case .shelves: "The spotlight and the rows of cards, with made-up titles."
            case .posterGrid: "The grid of posters, with made-up titles."
            case .tabBars:
                """
                The signed-in app's shape: tabs at the bottom of a phone and at the top \
                elsewhere, over the content.
                """
            case .sheets:
                "Every sheet: confirm, notice, PIN, address and link code. BACK closes one."
            case .cardsAndStatus: "Cards, avatars, a QR code, loading and error."
            case .scenes:
                """
                Both servers' backgrounds, the departure board in both styles, the marks and the \
                man on the sofa.
                """
        }
    }
}
