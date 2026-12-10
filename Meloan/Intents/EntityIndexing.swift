import AppIntents
import CoreSpotlight
import CoreTransferable
import Foundation
import SwiftData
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

extension PersonEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .utf8PlainText) { entity in
            Data(await entity.reminderOrName().utf8)
        }
    }

    @MainActor
    func reminderOrName() -> String {
        guard !isMe, owesYou > 0, let person = try? IntentStore.person(self) else { return name }
        return hey(person, youOweMe: owesYou)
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

    /// Rebuilds the app's Spotlight entities, coalescing bursts of saves into one pass.
    static func reindex() {
        guard ScreenshotScreen.current == nil else { return }
        pendingTask?.cancel()
        pendingTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let people = PersonQuery().all()
            let receipts = ReceiptQuery().all()
            let index = CSSearchableIndex.default()
            do {
                try await index.deleteAppEntities(ofType: PersonEntity.self)
                try await index.deleteAppEntities(ofType: ReceiptEntity.self)
                try await index.indexAppEntities(people)
                try await index.indexAppEntities(receipts)
            } catch {
                debugPrint(error.localizedDescription)
            }
        }
    }
}
