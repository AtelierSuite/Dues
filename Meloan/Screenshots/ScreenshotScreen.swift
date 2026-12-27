import SwiftData
import SwiftUI

enum ScreenshotScreen: String {
    case receipts
    case receipt
    case pdf
    case iou
    case searchPeople = "search-people"
    case searchItems = "search-items"
    case more

    static let current: ScreenshotScreen? = {
        #if DEBUG && targetEnvironment(simulator)
        UserDefaults.standard.string(forKey: "ScreenshotScreen").flatMap(ScreenshotScreen.init)
        #else
        nil
        #endif
    }()

    @MainActor
    var modelContainer: ModelContainer? {
        #if DEBUG && targetEnvironment(simulator)
        DemoData.inMemoryContainer
        #else
        nil
        #endif
    }

    var tab: TabType {
        switch self {
        case .receipts, .receipt, .pdf: .receipts
        case .iou: .iou
        case .searchPeople, .searchItems: .search
        case .more: .more
        }
    }

    var searchTerm: String {
        #if DEBUG && targetEnvironment(simulator)
        switch self {
        case .searchPeople: DemoData.peopleSearchTerm
        case .searchItems: DemoData.itemsSearchTerm
        default: ""
        }
        #else
        ""
        #endif
    }

    /// The receipt pushed onto the Receipts tab.
    var receiptID: String? {
        #if DEBUG && targetEnvironment(simulator)
        switch self {
        case .receipt: DemoData.teamDinnerID
        case .pdf: DemoData.dinnerWithAliceID
        default: nil
        }
        #else
        nil
        #endif
    }

    @MainActor
    func stage(modelContext: ModelContext, tabManager: TabManager, navigationManager: NavigationManager) async {
        #if DEBUG && targetEnvironment(simulator)
        DemoData.seed(in: modelContext)
        if tabManager.selectedTab != tab {
            tabManager.selectedTab = tab
        }
        guard let receiptID else { return }
        // Pushed after the tab change settles, since reselecting a tab pops it to the root.
        try? await Task.sleep(for: .milliseconds(500))
        var descriptor = FetchDescriptor<Receipt>(predicate: #Predicate { $0.id == receiptID })
        descriptor.fetchLimit = 1
        if let receipt = try? modelContext.fetch(descriptor).first {
            navigationManager.push(.receiptDetail(receipt: receipt), for: tab)
        }
        #endif
    }
}
