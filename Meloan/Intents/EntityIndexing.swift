import AppIntents
import CoreData
import CoreSpotlight
import CoreTransferable
import Foundation
import SwiftData
import UIKit
import UniformTypeIdentifiers

// Spotlight only gets names and dates, never amounts, since it's searchable while locked.
extension PersonEntity: IndexedEntity {
    var attributeSet: CSSearchableItemAttributeSet {
        let attributes = CSSearchableItemAttributeSet(contentType: .contact)
        attributes.displayName = name
        attributes.title = name
        return attributes
    }
}

extension ReceiptEntity: IndexedEntity {
    var attributeSet: CSSearchableItemAttributeSet {
        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        attributes.displayName = name
        attributes.title = name
        attributes.contentCreationDate = dateAdded
        attributes.keywords = [payerName].compactMap { $0 } + participantNames
        return attributes
    }
}

// Items are only indexed so Siri can find them; they'd clutter Spotlight's own results.
extension ReceiptItemEntity: IndexedEntity {
    var attributeSet: CSSearchableItemAttributeSet {
        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        attributes.displayName = name
        attributes.title = name
        attributes.containerTitle = receiptName
        attributes.keywords = [personName].compactMap { $0 }
        return attributes
    }

    var hideInSpotlight: Bool { true }
}

// Only the name: a reminder with the amount owed comes from Get Reminder Message, when asked for.
extension PersonEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: \.name)
    }
}

extension ReceiptEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .utf8PlainText) { entity in
            Data(await entity.shareText().utf8)
        }
    }

    @MainActor
    func shareText() -> String {
        (try? IntentStore.receipt(self))?.shareText() ?? name
    }
}

@MainActor
enum EntityIndexer {

    private static var pendingTask: Task<Void, Never>?
    private static var observers: [NSObjectProtocol] = []
    private static let indexedIDsKey = "Siri.IndexedEntityIDs"

    /// Indexes now, then again after every save in the app and every iCloud import.
    static func start() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        for name in [ModelContext.didSave, .NSPersistentStoreRemoteChange] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { reindex() }
            })
        }
        reindex()
    }

    /// Brings the app's Spotlight entities up to date, coalescing bursts of saves into one pass.
    static func reindex() {
        guard ScreenshotScreen.current == nil else { return }
        pendingTask?.cancel()
        pendingTask = Task {
            // Lets the pass finish if the app is sent to the background right after a change.
            let backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Spotlight")
            defer { UIApplication.shared.endBackgroundTask(backgroundTask) }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let receipts = ReceiptQuery().all()
            do {
                var indexedIDs: [String: [String]] = [:]
                indexedIDs["people"] = try await update(PersonQuery().all(), key: "people")
                indexedIDs["receipts"] = try await update(receipts, key: "receipts")
                indexedIDs["items"] = try await update(receipts.flatMap { $0.items }, key: "items")
                UserDefaults.standard.set(indexedIDs, forKey: indexedIDsKey)
            } catch {
                debugPrint(error.localizedDescription)
            }
        }
    }

    /// Indexes the entities first, then removes ones that no longer exist, so Siri never sees an empty index.
    private static func update<Entity: IndexedEntity>(_ entities: [Entity],
                                                      key: String) async throws -> [String] where Entity.ID == String {
        let index = CSSearchableIndex.default()
        let stored = UserDefaults.standard.dictionary(forKey: indexedIDsKey) as? [String: [String]]
        if stored?[key] == nil {
            // Nothing recorded yet, such as after updating from a build that didn't record what it indexed.
            try await index.deleteAppEntities(ofType: Entity.self)
        }
        try await index.indexAppEntities(entities)
        let currentIDs = entities.map { $0.id }
        let staleIDs = Array(Set(stored?[key] ?? []).subtracting(currentIDs))
        if !staleIDs.isEmpty {
            try await index.deleteAppEntities(identifiedBy: staleIDs, ofType: Entity.self)
        }
        return currentIDs
    }
}
