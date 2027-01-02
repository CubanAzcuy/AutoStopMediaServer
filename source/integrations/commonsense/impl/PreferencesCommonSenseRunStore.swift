import IntegrationsCommonSenseApi
import SwiftMultiplatformStorage

/// In a preferences file at `path` (the app's data folder).
public struct PreferencesCommonSenseRunStore: CommonSenseRunStore {
    private let path: String

    public init(path: String) {
        self.path = path
    }

    public func record(work: String) async -> String? {
        (try? PreferencesStore.open(path))?.data[stringPreferencesKey(work)]
    }

    public func setRecord(_ record: String?, work: String) async throws {
        try await PreferencesStore.open(path)
            .edit { preferences in preferences[stringPreferencesKey(work)] = record }
    }
}
