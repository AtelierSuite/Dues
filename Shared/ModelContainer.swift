import Combine
import Foundation
import SwiftData

@MainActor
final class ModelContainerManager: ObservableObject {

    static let shared = ModelContainerManager()

    @Published private(set) var container: ModelContainer
    @Published private(set) var generation = UUID()

    private let makeContainer: () -> ModelContainer

    init(makeContainer: @escaping () -> ModelContainer = newContainer) {
        self.makeContainer = makeContainer
        self.container = makeContainer()
    }

    func reload() {
        try? container.mainContext.save()
        container = makeContainer()
        generation = UUID()
    }
}

@MainActor
var sharedModelContainer: ModelContainer {
    ModelContainerManager.shared.container
}

func isCloudSyncEnabled() -> Bool {
    return defaults.object(forKey: "EnableCloudSync") == nil || defaults.bool(forKey: "EnableCloudSync")
}

private var isRunningInExtension: Bool {
    Bundle.main.bundleURL.pathExtension == "appex"
}

func newContainer() -> ModelContainer {
    let schema = Schema(versionedSchema: CurrentSchema.self)
    // Only the app mirrors the store to CloudKit. Extensions open the same app-group store locally,
    // and the app exports their changes from persistent history the next time it syncs.
    #if DEBUG && targetEnvironment(simulator)
    if UserDefaults.standard.bool(forKey: "ScreenshotMode") {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try! ModelContainer(for: schema, configurations: [configuration])
    }
    #endif
    let syncsToCloud = isCloudSyncEnabled() && !isRunningInExtension
    let cloudConfiguration = ModelConfiguration(schema: schema,
                                                isStoredInMemoryOnly: false,
                                                cloudKitDatabase: syncsToCloud ? .automatic : .none)
    if let container = try? ModelContainer(for: schema,
                                           migrationPlan: DuesMigrationPlan.self,
                                           configurations: [cloudConfiguration]) {
        return container
    }
    let localConfiguration = ModelConfiguration(schema: schema,
                                                isStoredInMemoryOnly: false,
                                                cloudKitDatabase: .none)
    if let container = try? ModelContainer(for: schema,
                                           migrationPlan: DuesMigrationPlan.self,
                                           configurations: [localConfiguration]) {
        return container
    }
    do {
        let memoryConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema,
                                  migrationPlan: DuesMigrationPlan.self,
                                  configurations: [memoryConfiguration])
    } catch {
        fatalError("Could not create ModelContainer: \(error)")
    }
}
