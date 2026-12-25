import CoreData
import Komponents
import StoreKit
import SwiftData
import SwiftUI
import TipKit

struct MainTabView: View {

    @Environment(\.scenePhase) var scenePhase
    @Environment(\.modelContext) var modelContext
    @Environment(\.requestReview) var requestReview
    @EnvironmentObject var tabManager: TabManager
    @EnvironmentObject var navigationManager: NavigationManager
    @EnvironmentObject var toastManager: ToastManager
    @AppStorage(wrappedValue: false, "ReviewPrompted", store: .standard) var hasReviewBeenPrompted: Bool
    @AppStorage(wrappedValue: 0, "LaunchCount", store: .standard) var launchCount: Int
    @Query var people: [Person]

    private static var hasRecordedLaunch = false

    var body: some View {
        TabView(selection: $tabManager.selectedTab) {
            Tab("TabTitle.Receipts", systemImage: "receipt", value: TabType.receipts) {
                ReceiptsView()
            }
            Tab(value: TabType.iou) {
                IOUView()
            } label: {
                Label("TabTitle.IOU", image: "Tab.IOU")
            }
            Tab("TabTitle.People", systemImage: "person.2", value: TabType.people) {
                PeopleView()
            }
            Tab("TabTitle.More", systemImage: "gearshape", value: TabType.more) {
                MoreView()
            }
            Tab("TabTitle.Search", systemImage: "magnifyingglass", value: TabType.search, role: searchTabRole) {
                SearchView()
            }
        }
        .undoToast()
        .task {
            if let screen = ScreenshotScreen.current {
                Tips.hideAllTipsForTesting()
                try? Tips.configure()
                await screen.stage(modelContext: modelContext, tabManager: tabManager,
                                   navigationManager: navigationManager)
                return
            }
            createMePerson()
            DiscountItem.repairDuplicateIDs(in: modelContext)
            DuesApp.reloadWidget()
            try? Tips.configure([
                .displayFrequency(.immediate),
                .datastoreLocation(.applicationDefault)
            ])
            if !Self.hasRecordedLaunch {
                Self.hasRecordedLaunch = true
                launchCount += 1
                if launchCount > 2 && !hasReviewBeenPrompted {
                    requestReview()
                    hasReviewBeenPrompted = true
                }
            }
        }
        .onReceive(tabManager.$selectedTab, perform: { newValue in
            if newValue == tabManager.previouslySelectedTab {
                navigationManager.popToRoot(for: newValue)
            }
            tabManager.previouslySelectedTab = newValue
        })
        .onChange(of: scenePhase) { _, newValue in
            if newValue == .active {
                checkForWidgetUpdates()
            }
        }
        .onReceive(NotificationCenter.default.publisher(
            for: NSPersistentCloudKitContainer.eventChangedNotification
        )) { notification in
            guard let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey] as? NSPersistentCloudKitContainer.Event else {
                return
            }
            if event.endDate != nil && event.type == .import {
                Person.deduplicateMe(in: modelContext)
                DiscountItem.repairDuplicateIDs(in: modelContext)
            }
        }
    }

    /// iOS 27 sets the search tab apart from the tab bar with the prominent role;
    /// iOS 26 only does so for the search role.
    var searchTabRole: TabRole {
        if #available(iOS 27.0, *) {
            return .prominent
        }
        return .search
    }

    func createMePerson() {
        if let mePerson = Person.deduplicateMe(in: modelContext) {
            mePerson.name = NSLocalizedString("People.Me", comment: "")
        } else {
            let mePerson = Person(name: NSLocalizedString("People.Me", comment: ""))
            mePerson.id = "ME"
            mePerson.photo = UIImage(named: "Profile.Me.Circle")!.pngData()
            modelContext.insert(mePerson)
            try? modelContext.save()
        }
    }

    /// The widget flips WidgetDidUpdate after an interactive toggle; the app
    /// only clears the flag — @Query views observe the store directly, so no
    /// manual fetch is needed.
    func checkForWidgetUpdates() {
        if defaults.bool(forKey: "WidgetDidUpdate") {
            defaults.set(false, forKey: "WidgetDidUpdate")
        }
    }
}
