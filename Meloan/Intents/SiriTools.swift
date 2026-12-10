// swiftlint:disable file_length
import AppIntents
import Foundation

// Siri's versions of the intents, which require an unlocked device without changing the
// Shortcuts actions they call. Siri only uses tools that are also discoverable in Shortcuts.

@available(iOS 27.3, *)
struct CreateReceiptTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Create Receipt"
    static var description = IntentDescription(
        "Creates a new receipt to split. Add items to it afterwards with Add Item to Receipt.",
        categoryName: "Siri"
    )

    @Parameter(title: "Name", description: "A short name for the bill, such as the restaurant or occasion.",
               requestValueDialog: "What should the receipt be called?")
    var name: String

    @Parameter(title: "Paid By", description: "The person who paid the bill. Leave empty if you paid.")
    var payer: PersonEntity?

    @Parameter(title: "Participants", description: "Everyone splitting the receipt, besides the person who paid.")
    var participants: [PersonEntity]?

    static var parameterSummary: some ParameterSummary {
        Summary("Create a receipt named \(\.$name)") {
            \.$payer
            \.$participants
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ReceiptEntity> & ProvidesDialog {
        var intent = CreateReceiptIntent()
        intent.name = name
        intent.payer = payer
        intent.participants = participants
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct AddReceiptItemTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Add Item to Receipt"
    static var description = IntentDescription(
        "Adds an item to a receipt, either for one person or shared by everyone on it.",
        categoryName: "Siri"
    )

    @Parameter(title: "Receipt", description: "The receipt to add the item to.", query: ToolReceiptQuery())
    var receipt: ReceiptEntity

    @Parameter(title: "Item Name",
               description: "What was bought, as written on the receipt, such as Pad Thai.",
               requestValueDialog: "What's the item called?")
    var name: String

    @Parameter(title: "Price", description: "The total price for all of the quantity, in the currency Dues is set to.",
               requestValueDialog: "How much was it?")
    var price: Double

    @Parameter(title: "Quantity", default: 1, inclusiveRange: (1, 999))
    var quantity: Int

    @Parameter(title: "For", description: "Who the item is for. Leave empty to share it with everyone on the receipt.")
    var person: PersonEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$name) for \(\.$price) to \(\.$receipt)") {
            \.$quantity
            \.$person
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ReceiptItemEntity> & ProvidesDialog {
        var intent = AddReceiptItemIntent()
        intent.receipt = receipt
        intent.name = name
        intent.price = price
        intent.quantity = quantity
        intent.person = person
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct EditReceiptItemTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Edit Item"
    static var description = IntentDescription(
        "Changes an item's name, price or quantity, or who it's for. Leave anything you don't want to change empty.",
        categoryName: "Siri"
    )

    @Parameter(title: "Item", description: "The item to change.")
    var item: ReceiptItemEntity

    @Parameter(title: "New Name", description: "The item's new name. Leave empty to keep it.")
    var newName: String?

    @Parameter(title: "New Price",
               description: "The total price for all of the quantity, in the currency Dues is set to.")
    var newPrice: Double?

    @Parameter(title: "New Quantity", inclusiveRange: (1, 999))
    var newQuantity: Int?

    @Parameter(title: "For", description: "Who the item is for now.")
    var person: PersonEntity?

    @Parameter(title: "Share with Everyone", description: "Split the item between everyone on the receipt.",
               default: false)
    var shareWithEveryone: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Edit \(\.$item)") {
            \.$newName
            \.$newPrice
            \.$newQuantity
            \.$person
            \.$shareWithEveryone
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ReceiptItemEntity> & ProvidesDialog {
        var intent = EditReceiptItemIntent()
        intent.item = item
        intent.newName = newName
        intent.newPrice = newPrice
        intent.newQuantity = newQuantity
        intent.person = person
        intent.shareWithEveryone = shareWithEveryone
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct DeleteReceiptItemTool: DeleteIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Delete Item"
    static var description = IntentDescription(
        "Deletes items from their receipts. Asks before deleting.",
        categoryName: "Siri"
    )

    @Parameter(title: "Items", description: "The items to delete.")
    var entities: [ReceiptItemEntity]

    static var parameterSummary: some ParameterSummary {
        Summary("Delete \(\.$entities)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let models = try entities.map { try IntentStore.item($0) }
        let names = ListFormatter.localizedString(byJoining: models.map { $0.name })
        try await requestConfirmation(dialog: "Delete \(names)? This can't be undone.")
        try DeleteReceiptItemIntent.delete(models)
        return .result(dialog: "Deleted \(names).")
    }
}

@available(iOS 27.3, *)
struct DeleteReceiptTool: DeleteIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Delete Receipt"
    static var description = IntentDescription(
        "Deletes receipts, with their items, taxes and discounts. Asks before deleting.",
        categoryName: "Siri"
    )

    @Parameter(title: "Receipts", description: "The receipts to delete.", query: ToolReceiptQuery())
    var entities: [ReceiptEntity]

    static var parameterSummary: some ParameterSummary {
        Summary("Delete \(\.$entities)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let models = try entities.map { try IntentStore.receipt($0) }
        let names = ListFormatter.localizedString(byJoining: models.map { $0.name })
        try await requestConfirmation(dialog: "Delete \(names)? This can't be undone.")
        try DeleteReceiptIntent.delete(models)
        return .result(dialog: "Deleted \(names).")
    }
}

@available(iOS 27.3, *)
struct AddTipTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Add Tip"
    static var description = IntentDescription(
        "Adds a tip by percentage or by rounding the total up, replacing any tip already there.",
        categoryName: "Siri"
    )

    @Parameter(title: "Receipt", description: "The receipt to add the tip to.", query: ToolReceiptQuery())
    var receipt: ReceiptEntity

    @Parameter(title: "Method",
               description: "Percentage tips a share of the items' total. Round Up rounds the total up.",
               default: .percentage)
    var method: TipMethod

    @Parameter(title: "Percentage", description: "The tip as a percentage of the items, less discounts.",
               default: 15, inclusiveRange: (0.1, 100))
    var percentage: Double

    @Parameter(title: "Round Up To",
               description: "The total to round up to, in Dues's currency. Leave empty for the next whole amount.")
    var roundUpTarget: Double?

    static var parameterSummary: some ParameterSummary {
        Switch(\.$method) {
            Case(.roundUp) {
                Summary("Add a tip to \(\.$receipt) by \(\.$method)") {
                    \.$roundUpTarget
                }
            }
            DefaultCase {
                Summary("Add a \(\.$percentage)% tip to \(\.$receipt)") {
                    \.$method
                }
            }
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ReceiptEntity> & ProvidesDialog {
        var intent = AddTipIntent()
        intent.receipt = receipt
        intent.method = method
        intent.percentage = percentage
        intent.roundUpTarget = roundUpTarget
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct AddTaxTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Add Tax"
    static var description = IntentDescription(
        "Adds a tax or charge line to a receipt. Your own tax replaces the automatic tax and service charge.",
        categoryName: "Siri"
    )

    @Parameter(title: "Receipt", description: "The receipt to add the tax to.", query: ToolReceiptQuery())
    var receipt: ReceiptEntity

    @Parameter(title: "Value",
               description: "The tax in Dues's currency, or a percentage if Calculation is Percentage, such as 10.",
               requestValueDialog: "How much is the tax?")
    var value: Double

    @Parameter(title: "Calculation",
               description: "Amount if Value is money, or Percentage if it is a percentage of the items' total.",
               default: .amount)
    var calculation: ChargeCalculation

    @Parameter(title: "Name", description: "Leave empty to call it Tax.")
    var name: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Add tax of \(\.$value) to \(\.$receipt)") {
            \.$calculation
            \.$name
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ReceiptEntity> & ProvidesDialog {
        var intent = AddTaxIntent()
        intent.receipt = receipt
        intent.value = value
        intent.calculation = calculation
        intent.name = name
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct AddDiscountTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Add Discount"
    static var description = IntentDescription(
        "Adds a discount, such as a coupon, to a receipt. It's shared across the items by price.",
        categoryName: "Siri"
    )

    @Parameter(title: "Receipt", description: "The receipt to add the discount to.", query: ToolReceiptQuery())
    var receipt: ReceiptEntity

    @Parameter(title: "Value",
               description: "The discount in Dues's currency, or a percentage if Calculation is Percentage, such as 5.",
               requestValueDialog: "How much is the discount?")
    var value: Double

    @Parameter(title: "Calculation",
               description: "Amount if Value is money, or Percentage if it is a percentage of the items' total.",
               default: .amount)
    var calculation: ChargeCalculation

    @Parameter(title: "Name", description: "Leave empty to call it Discount.")
    var name: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Add a discount of \(\.$value) to \(\.$receipt)") {
            \.$calculation
            \.$name
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ReceiptEntity> & ProvidesDialog {
        var intent = AddDiscountIntent()
        intent.receipt = receipt
        intent.value = value
        intent.calculation = calculation
        intent.name = name
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct MarkReceiptItemPaidTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Mark Item as Paid"
    static var description = IntentDescription(
        "Marks an item on a receipt as paid or unpaid, for everyone or for one person's share.",
        categoryName: "Siri"
    )

    @Parameter(title: "Item", description: "The item to mark as paid or unpaid.")
    var item: ReceiptItemEntity

    @Parameter(title: "Status", description: "True to mark as paid, false to mark as unpaid.", default: true,
               displayName: Bool.IntentDisplayName(true: "paid", false: "unpaid"))
    var paid: Bool

    @Parameter(title: "Person",
               description: "Whose share of a shared item to settle. Leave empty to settle it for everyone.")
    var person: PersonEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Mark \(\.$item) as \(\.$paid)") {
            \.$person
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ReceiptItemEntity> & ProvidesDialog {
        var intent = MarkReceiptItemPaidIntent()
        intent.item = item
        intent.paid = paid
        intent.person = person
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct MarkReceiptPaidTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Mark Receipt as Paid"
    static var description = IntentDescription(
        "Marks every item on a receipt as paid or unpaid, or just the items one person owes.",
        categoryName: "Siri"
    )

    @Parameter(title: "Receipt", description: "The receipt to mark as paid or unpaid.", query: ToolReceiptQuery())
    var receipt: ReceiptEntity

    @Parameter(title: "Status", description: "True to mark as paid, false to mark as unpaid.", default: true,
               displayName: Bool.IntentDisplayName(true: "paid", false: "unpaid"))
    var paid: Bool

    @Parameter(title: "Person",
               description: "Settle only what this person owes. Leave empty to settle the whole receipt.")
    var person: PersonEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Mark \(\.$receipt) as \(\.$paid)") {
            \.$person
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ReceiptEntity> & ProvidesDialog {
        var intent = MarkReceiptPaidIntent()
        intent.receipt = receipt
        intent.paid = paid
        intent.person = person
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct AddPersonTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Add Person"
    static var description = IntentDescription(
        "Adds a person to split receipts with.",
        categoryName: "Siri"
    )

    @Parameter(title: "Name",
               description: "The person's name as it should appear in Dues, such as a first name.",
               requestValueDialog: "What's their name?")
    var name: String

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$name) to people")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<PersonEntity> & ProvidesDialog {
        var intent = AddPersonIntent()
        intent.name = name
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct GetPersonTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Get Person"
    static var description = IntentDescription(
        "Gets a person and how much they owe you and you owe them.",
        categoryName: "Siri"
    )

    @Parameter(title: "Person", description: "The person whose balances to get.")
    var person: PersonEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Get \(\.$person)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<PersonEntity> & ProvidesDialog {
        var intent = GetPersonIntent()
        intent.person = person
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct GetIOUSummaryTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Get IOU Summary"
    static var description = IntentDescription(
        "Gets everyone you still have money to settle with: who owes you and whom you owe.",
        categoryName: "Siri"
    )

    static var parameterSummary: some ParameterSummary {
        Summary("Get the IOU summary")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[PersonEntity]> & ProvidesDialog {
        var intent = GetIOUSummaryIntent()
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct GetReceiptTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Get Receipt"
    static var description = IntentDescription(
        "Gets a receipt with its total, what's still unpaid, who's splitting it and its items.",
        categoryName: "Siri"
    )

    @Parameter(title: "Receipt", description: "The receipt to summarize.", query: ToolReceiptQuery())
    var receipt: ReceiptEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Get \(\.$receipt)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ReceiptEntity> & ProvidesDialog {
        var intent = GetReceiptIntent()
        intent.receipt = receipt
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct GetReceiptItemTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Get Item"
    static var description = IntentDescription(
        "Gets an item on a receipt, with its price, who it's for and whether it's paid.",
        categoryName: "Siri"
    )

    @Parameter(title: "Item", description: "The item to get details for.")
    var item: ReceiptItemEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Get \(\.$item)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ReceiptItemEntity> & ProvidesDialog {
        var intent = GetReceiptItemIntent()
        intent.item = item
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct GetReceiptTextTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Get Receipt Text"
    static var description = IntentDescription(
        "Gets a receipt as plain text, with its items, discounts, taxes and totals, ready to paste into a message.",
        categoryName: "Siri"
    )

    @Parameter(title: "Receipt", description: "The receipt to turn into text.", query: ToolReceiptQuery())
    var receipt: ReceiptEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Get \(\.$receipt) as text")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        var intent = GetReceiptTextIntent()
        intent.receipt = receipt
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct GetReminderMessageTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Get Reminder Message"
    static var description = IntentDescription(
        "Gets a friendly reminder of what someone owes you, the one the IOU tab shares, to send by Messages or Mail.",
        categoryName: "Siri"
    )

    @Parameter(title: "Person", description: "Someone who owes you money.")
    var person: PersonEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Get a reminder message for \(\.$person)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        var intent = GetReminderMessageIntent()
        intent.person = person
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct ExportReceiptTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static var title: LocalizedStringResource = "Export Receipt"
    static var description = IntentDescription(
        "Exports a receipt as an image or a PDF, to send or save. Long receipts are always exported as a PDF.",
        categoryName: "Siri"
    )

    @Parameter(title: "Receipt", description: "The receipt to export.", query: ToolReceiptQuery())
    var receipt: ReceiptEntity

    @Parameter(title: "Format",
               description: "Image for a picture to send in a chat, or PDF for a document to print or save.",
               default: .image)
    var format: ReceiptExportFormat

    static var parameterSummary: some ParameterSummary {
        Summary("Export \(\.$receipt) as \(\.$format)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        var intent = ExportReceiptIntent()
        intent.receipt = receipt
        intent.format = format
        return try await intent.perform()
    }
}

@available(iOS 27.3, *)
struct OpenReceiptTool: AppIntent, ToolIntent {

    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static var supportedModes: IntentModes = .foreground

    static var title: LocalizedStringResource = "Open Receipt"
    static var description = IntentDescription(
        "Opens a receipt in the app.",
        categoryName: "Siri"
    )

    @Parameter(title: "Receipt", description: "The receipt to show in Dues.", query: ToolReceiptQuery())
    var target: ReceiptEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$target)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        var intent = OpenReceiptIntent()
        intent.target = target
        return try await intent.perform()
    }
}

/// Looks receipts up by identifier only, so Siri never falls back to a default receipt.
struct ToolReceiptQuery: EntityQuery {
    func entities(for identifiers: [ReceiptEntity.ID]) async throws -> [ReceiptEntity] {
        try await ReceiptQuery().entities(for: identifiers)
    }
}
