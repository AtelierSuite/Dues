import Foundation
import SwiftData
import UIKit

extension Person {

    func setPhoto(photo: Data?) {
        self.photo = Person.cropPhoto(photo: photo)
    }

    func sumOwed(to personWhoPaid: Person?) -> Double {
        if let personWhoPaid = personWhoPaid {
            let places = currencyDecimalPlaces()
            var sum: Int64 = .zero
            for receipt in receiptsParticipated ?? [] where receipt.personWhoPaid == personWhoPaid {
                sum += receipt.minorUnitsOwed(to: personWhoPaid, for: self, places: places)
            }
            return Money.amount(sum, places: places)
        }
        return .zero
    }

    static func cropPhoto(photo data: Data?) -> Data? {
        if let data = data, let sourceImage = UIImage(data: data) {
            let shortSideLength = min(sourceImage.size.width, sourceImage.size.height)
            let xOffset = (sourceImage.size.width - shortSideLength) / 2.0
            let yOffset = (sourceImage.size.height - shortSideLength) / 2.0
            let cropRect = CGRect(x: xOffset, y: yOffset, width: shortSideLength, height: shortSideLength)
            let imageRendererFormat = sourceImage.imageRendererFormat
            imageRendererFormat.opaque = false
            guard let circleCroppedImage = UIGraphicsImageRenderer(size: cropRect.size,
                                                                   format: imageRendererFormat).image(actions: { _ in
                UIBezierPath(ovalIn: CGRect(origin: .zero, size: cropRect.size)).addClip()
                sourceImage.draw(in: CGRect(origin: CGPoint(x: -xOffset, y: -yOffset), size: sourceImage.size))
            }).cgImage else { return nil }
            let length = 144 * 3
            // CGContext can reject unusual bitmap formats from arbitrary photo-library
            // images — return nil (no photo) instead of crashing.
            guard let colorSpace = circleCroppedImage.colorSpace,
                  let context = CGContext(data: nil, width: length, height: length, bitsPerComponent: 8,
                                          bytesPerRow: length * circleCroppedImage.bitsPerPixel / 8,
                                          space: colorSpace,
                                          bitmapInfo: circleCroppedImage.bitmapInfo.rawValue) else { return nil }
            context.interpolationQuality = .high
            context.draw(circleCroppedImage, in: CGRect(origin: CGPoint.zero,
                                                        size: CGSize(width: length, height: length)))
            guard let photo = context.makeImage().flatMap({ UIImage(cgImage: $0) }) else { return nil }
            // HEIC keeps the transparent corners at a fraction of PNG's size.
            return photo.heicData() ?? photo.pngData()
        }
        return nil
    }

    @discardableResult
    static func deduplicateMe(in modelContext: ModelContext) -> Person? {
        let descriptor = FetchDescriptor<Person>(
            predicate: #Predicate { $0.id == "ME" },
            sortBy: [SortDescriptor(\.dateAdded, order: .forward)]
        )
        guard let mePeople = try? modelContext.fetch(descriptor), !mePeople.isEmpty else {
            return nil
        }
        let canonical = mePeople[0]
        guard mePeople.count > 1 else { return canonical }

        for duplicate in mePeople.dropFirst() {
            if canonical.photo == nil, let duplicatePhoto = duplicate.photo {
                canonical.photo = duplicatePhoto
            }
            for receipt in Array(duplicate.receiptsPaid ?? []) {
                receipt.personWhoPaid = canonical
            }
            for receipt in Array(duplicate.receiptsParticipated ?? []) {
                receipt.peopleWhoParticipated?.removeAll { $0 === duplicate }
                if !(receipt.peopleWhoParticipated?.contains { $0 === canonical } ?? false) {
                    receipt.peopleWhoParticipated?.append(canonical)
                }
            }
            for item in Array(duplicate.receiptItemsOwned ?? []) {
                item.person = canonical
            }
            for item in Array(duplicate.receiptItemsPaid ?? []) {
                item.peopleWhoPaid?.removeAll { $0 === duplicate }
                if !(item.peopleWhoPaid?.contains { $0 === canonical } ?? false) {
                    item.peopleWhoPaid?.append(canonical)
                }
            }
            for item in Array(duplicate.receiptItemsShared ?? []) {
                item.sharedWith?.removeAll { $0 === duplicate }
                if !(item.sharedWith?.contains { $0 === canonical } ?? false) {
                    item.sharedWith?.append(canonical)
                }
            }
            for record in Array(duplicate.settlementsSent ?? []) {
                record.fromPerson = canonical
            }
            for record in Array(duplicate.settlementsReceived ?? []) {
                record.toPerson = canonical
            }
            modelContext.delete(duplicate)
        }
        try? modelContext.save()
        return canonical
    }
}
