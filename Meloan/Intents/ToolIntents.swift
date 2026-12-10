import AppIntents

// Equivalent to @AppIntent(.tool), which can't be gated by OS version on the type itself.
@available(iOS 27.3, *) extension CreateReceiptIntent: ToolIntent {}
@available(iOS 27.3, *) extension AddReceiptItemIntent: ToolIntent {}
@available(iOS 27.3, *) extension EditReceiptItemIntent: ToolIntent {}
@available(iOS 27.3, *) extension DeleteReceiptItemIntent: ToolIntent {}
@available(iOS 27.3, *) extension DeleteReceiptIntent: ToolIntent {}
@available(iOS 27.3, *) extension AddTipIntent: ToolIntent {}
@available(iOS 27.3, *) extension AddTaxIntent: ToolIntent {}
@available(iOS 27.3, *) extension AddDiscountIntent: ToolIntent {}
@available(iOS 27.3, *) extension MarkReceiptItemPaidIntent: ToolIntent {}
@available(iOS 27.3, *) extension MarkReceiptPaidIntent: ToolIntent {}
@available(iOS 27.3, *) extension AddPersonIntent: ToolIntent {}
@available(iOS 27.3, *) extension GetPersonIntent: ToolIntent {}
@available(iOS 27.3, *) extension GetIOUSummaryIntent: ToolIntent {}
@available(iOS 27.3, *) extension GetReceiptIntent: ToolIntent {}
@available(iOS 27.3, *) extension GetReceiptItemIntent: ToolIntent {}
@available(iOS 27.3, *) extension GetReceiptTextIntent: ToolIntent {}
@available(iOS 27.3, *) extension GetReminderMessageIntent: ToolIntent {}
@available(iOS 27.3, *) extension ExportReceiptIntent: ToolIntent {}
@available(iOS 27.3, *) extension OpenReceiptIntent: ToolIntent {}
