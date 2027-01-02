import CoreBasics
import CoreStorageImpl
import IntegrationsCommonSenseImpl
import SafeDI

/// Its ending says what SwiftMultiplatformStorage wants of a preferences file.
private let commonSenseRunsFile = "common-sense-runs.preferences_pb"

/// The unfinished Common Sense lookups are noted beside the database.
@Instantiable(fulfillingAdditionalTypes: [CommonSenseRunStore.self])
extension PreferencesCommonSenseRunStore: Instantiable {
    public static func instantiate(databaseFile: DatabaseFile) -> PreferencesCommonSenseRunStore {
        let folder = URL(fileURLWithPath: databaseFile.path).deletingLastPathComponent()
        return PreferencesCommonSenseRunStore(
            path: folder.appendingPathComponent(commonSenseRunsFile).path
        )
    }
}
