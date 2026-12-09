import AppIntents
import SwiftUI
import SwiftData
import WidgetKit

@main
struct DuesApp: App {

    @StateObject var tabManager: TabManager
    @StateObject var navigationManager: NavigationManager
    @StateObject var toastManager = ToastManager()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Shared with intents, so Open Receipt can switch tabs and push the receipt.
        let tabManager = TabManager()
        let navigationManager = NavigationManager()
        _tabManager = StateObject(wrappedValue: tabManager)
        _navigationManager = StateObject(wrappedValue: navigationManager)
        AppDependencyManager.shared.add(dependency: tabManager)
        AppDependencyManager.shared.add(dependency: navigationManager)
        // The store on disk is seeded for the widgets, so it is kept off iCloud.
        if ScreenshotScreen.current == .widgets {
            defaults.set(false, forKey: "EnableCloudSync")
        }
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(tabManager)
                .environmentObject(navigationManager)
                .environmentObject(toastManager)
                .task { EntityIndexer.reindex() }
        }
        .onChange(of: scenePhase) { _, newValue in
            if newValue == .background {
                EntityIndexer.reindex()
            }
        }
        .modelContainer(ScreenshotScreen.current?.modelContainer ?? sharedModelContainer)
    }

    static func reloadWidget() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}
