import Foundation
import PDFKit
import SwiftUI

// Adapted from:
// https://developer.apple.com/forums/thread/708538
// Thanks to tomas.bek
extension PDFDocument: @retroactive Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { pdf in
            if let data = pdf.dataRepresentation() {
                return data
            } else {
                return Data()
            }
        }
        .suggestedFileName { pdf in
            return pdf.documentAttributes?["Title"] as? String
        }
     }
}
