import Foundation
import SwiftData
import UIKit

extension Person {

    func setPhoto(photo: Data?) {
        self.photo = Person.cropPhoto(photo: photo)
    }

    func sumOwed(to personWhoPaid: Person?) -> Double {
        guard let personWhoPaid = personWhoPaid else { return .zero }
        let sums = sumsOwedByCurrency(to: personWhoPaid, rounded: false)
        return sums.reduce(0.0) { $0 + $1.amount }
    }

    func sumsOwedByCurrency(to personWhoPaid: Person?, rounded: Bool = false) -> [CurrencyAmount] {
        guard let personWhoPaid = personWhoPaid else { return [] }
        var totalsByCurrency: [String: Int64] = [:]
        var placesByCurrency: [String: Int] = [:]
        for receipt in receiptsParticipated ?? [] where receipt.personWhoPaid == personWhoPaid {
            let code = receipt.effectiveCurrencyCode
            let places = receipt.decimalPlaces
            placesByCurrency[code] = places
            if rounded {
                let roundedValue = receipt.roundedSumOwed(to: personWhoPaid, for: self)
                totalsByCurrency[code, default: 0] += Money.minorUnits(roundedValue, places: places)
            } else {
                totalsByCurrency[code, default: 0] += receipt.minorUnitsOwed(to: personWhoPaid, for: self, places: places)
            }
        }
        let globalCode = resolvedCurrencyCode()
        return totalsByCurrency
            .filter { $0.value > 0 }
            .sorted { lhs, rhs in
                if lhs.key == globalCode { return true }
                if rhs.key == globalCode { return false }
                return lhs.key < rhs.key
            }
            .map { code, minor in
                CurrencyAmount(currencyCode: code, amount: Money.amount(minor, places: placesByCurrency[code] ?? 2))
            }
    }

    func roundingDifferencesByCurrency(to personWhoPaid: Person?) -> [CurrencyAmount] {
        guard let personWhoPaid = personWhoPaid else { return [] }
        var diffs: [String: Double] = [:]
        for receipt in receiptsParticipated ?? [] where receipt.personWhoPaid == personWhoPaid {
            let unrounded = receipt.sumOwed(to: personWhoPaid, for: self)
            let rounded = receipt.roundedSumOwed(to: personWhoPaid, for: self)
            let diff = rounded - unrounded
            if isVisibleRounding(diff) {
                diffs[receipt.effectiveCurrencyCode, default: 0.0] += diff
            }
        }
        let globalCode = resolvedCurrencyCode()
        return diffs
            .filter { isVisibleRounding($0.value) }
            .sorted { lhs, rhs in
                if lhs.key == globalCode { return true }
                if rhs.key == globalCode { return false }
                return lhs.key < rhs.key
            }
            .map { CurrencyAmount(currencyCode: $0.key, amount: $0.value) }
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

extension [Person] {

    /// "Me" first, then everyone else by name.
    func sortedMeFirst() -> [Person] {
        let others = filter { $0.id != "ME" }
            .sorted { $0.name != $1.name ? $0.name < $1.name : $0.id < $1.id }
        return (first { $0.id == "ME" }.map { [$0] } ?? []) + others
    }
}
