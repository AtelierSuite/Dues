import Foundation

enum ReceiptSortOption: String, CaseIterable {
    case date
    case name
    case total
    case unpaid

    var localizationKey: String {
        switch self {
        case .date: "Receipts.Sort.Date"
        case .name: "Receipts.Sort.Name"
        case .total: "Receipts.Sort.Total"
        case .unpaid: "Receipts.Sort.Unpaid"
        }
    }

    func sort(_ receipts: [Receipt], ascending: Bool) -> [Receipt] {
        receipts.sorted { lhs, rhs in
            let ordered: Bool
            switch self {
            case .date:
                if lhs.effectiveDate != rhs.effectiveDate {
                    ordered = lhs.effectiveDate < rhs.effectiveDate
                } else {
                    ordered = lhs.dateAdded < rhs.dateAdded
                }
            case .name:
                let comparison = lhs.name.localizedStandardCompare(rhs.name)
                if comparison != .orderedSame {
                    ordered = comparison == .orderedAscending
                } else {
                    ordered = lhs.dateAdded < rhs.dateAdded
                }
            case .total:
                let lhsSum = lhs.sum()
                let rhsSum = rhs.sum()
                if lhsSum != rhsSum {
                    ordered = lhsSum < rhsSum
                } else {
                    ordered = lhs.dateAdded < rhs.dateAdded
                }
            case .unpaid:
                let lhsUnpaid = lhs.sumUnpaid()
                let rhsUnpaid = rhs.sumUnpaid()
                if lhsUnpaid != rhsUnpaid {
                    ordered = lhsUnpaid < rhsUnpaid
                } else {
                    ordered = lhs.dateAdded < rhs.dateAdded
                }
            }
            return ascending ? ordered : !ordered
        }
    }
}
