import CoreAiApi
import CoreNavigation
import CorePresenter
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime

/// The cards last made and the titles they show. Used on the main thread.
final class SearchMadeResults {
    var items: [MediaItem] = []
    var cards: [ShelfCard] = []
}
