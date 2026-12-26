import Foundation
import Testing
@testable import Meloan

@MainActor
struct ReceiptDraftTests {

    @Test func removingAParticipantReleasesEverythingAssignedToThem() throws {
        let dinner = try DinnerFixture()
        dinner.wine.sharedWith = [dinner.alice, dinner.bob]
        dinner.wine.splitMode = ItemSplitMode.shares.rawValue
        dinner.wine.splitValues = [dinner.alice.id: 2, dinner.bob.id: 1]
        let draft = ReceiptDraft(from: dinner.receipt)
        draft.personWhoPaid = dinner.alice
        draft.peopleWhoParticipated?.removeAll { $0.id == dinner.alice.id }
        draft.removeNonParticipants()

        #expect(draft.personWhoPaid == nil)
        let steak = try #require(draft.receiptItems.first { $0.id == dinner.steak.id })
        let pasta = try #require(draft.receiptItems.first { $0.id == dinner.pasta.id })
        let wine = try #require(draft.receiptItems.first { $0.id == dinner.wine.id })
        #expect(steak.person == nil)
        #expect(pasta.person?.id == dinner.mePerson.id)
        #expect(wine.sharedWith.map(\.id) == [dinner.bob.id])
        #expect(wine.splitValues == [dinner.bob.id: 1])
    }

    @Test func undoneChangesCanBeRedoneAndUndoneAgain() throws {
        let dinner = try DinnerFixture()
        let draft = ReceiptDraft(from: dinner.receipt)
        let undoManager = UndoManager()
        draft.name = "Lunch"
        draft.registerUndo(\.name, restoring: "Dinner", in: undoManager)
        #expect(undoManager.canUndo)
        #expect(!undoManager.canRedo)

        undoManager.undo()
        #expect(draft.name == "Dinner")
        #expect(undoManager.canRedo)
        undoManager.redo()
        #expect(draft.name == "Lunch")
        undoManager.undo()
        #expect(draft.name == "Dinner")
    }
}
