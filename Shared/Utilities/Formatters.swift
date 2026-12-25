import Foundation

func resolvedCurrencyCode(for receiptCurrencyCode: String? = nil) -> String {
    if let receiptCurrencyCode, !receiptCurrencyCode.isEmpty {
        return receiptCurrencyCode
    }
    return defaults.string(forKey: "CurrencySymbol") ?? ""
}

func format(_ price: Double, currencyCode: String? = nil) -> String {
    let places = currencyDecimalPlaces(for: currencyCode)
    let amount = decimal(from: price)
    let effectiveCode = resolvedCurrencyCode(for: currencyCode)
    if effectiveCode == "" {
        return amount.formatted(.number
            .precision(.fractionLength(places))
            .rounded(rule: .toNearestOrAwayFromZero))
    }
    let presentation: CurrencyFormatStyleConfiguration.Presentation =
        defaults.bool(forKey: "UseCurrencyGlyph") ? .narrow : .isoCode
    return amount.formatted(.currency(code: effectiveCode)
        .presentation(presentation)
        .precision(.fractionLength(places))
        .rounded(rule: .toNearestOrAwayFromZero))
}

func decimal(from value: Double) -> Decimal {
    return Decimal(string: "\(value)", locale: Locale(identifier: "en_US_POSIX")) ?? Decimal(value)
}

func priceFormatStyle(currencyCode: String? = nil) -> FloatingPointFormatStyle<Double> {
    return .number.precision(.fractionLength(0...currencyDecimalPlaces(for: currencyCode)))
}

func currencyHasSymbol(_ currencyCode: String) -> Bool {
    let narrow = Decimal.zero.formatted(.currency(code: currencyCode).presentation(.narrow))
    return !narrow.contains(currencyCode)
}

let automaticDecimalPlaces = -1

func decimalPlacesSetting() -> Int {
    if defaults.object(forKey: "DecimalPlaces") != nil {
        let places = defaults.integer(forKey: "DecimalPlaces")
        return places < 0 ? automaticDecimalPlaces : min(places, 3)
    }
    if defaults.object(forKey: "ShowDecimals") != nil && !defaults.bool(forKey: "ShowDecimals") {
        return 0
    }
    return automaticDecimalPlaces
}

func currencyDecimalPlaces(for receiptCurrencyCode: String? = nil) -> Int {
    let globalCode = defaults.string(forKey: "CurrencySymbol") ?? ""
    if let receiptCurrencyCode, !receiptCurrencyCode.isEmpty, receiptCurrencyCode != globalCode {
        return minorUnits(of: receiptCurrencyCode)
    }
    let setting = decimalPlacesSetting()
    if setting != automaticDecimalPlaces {
        return setting
    }
    let currencyCode = resolvedCurrencyCode(for: receiptCurrencyCode)
    if currencyCode != "" {
        return minorUnits(of: currencyCode)
    }
    if let localCurrencyCode = Locale.current.currency?.identifier {
        return minorUnits(of: localCurrencyCode)
    }
    return 2
}

private let minorUnitsCache = NSCache<NSString, NSNumber>()

func minorUnits(of currencyCode: String) -> Int {
    if let cached = minorUnitsCache.object(forKey: currencyCode as NSString) {
        return cached.intValue
    }
    let formatter = NumberFormatter()
    formatter.numberStyle = .currency
    formatter.currencyCode = currencyCode
    let places = min(max(formatter.maximumFractionDigits, 0), 3)
    minorUnitsCache.setObject(NSNumber(value: places), forKey: currencyCode as NSString)
    return places
}

func hey(_ person: Person, youOweMe price: Double, currencyCode: String? = nil) -> String {
    let localizedText = NSLocalizedString("IOU.ShareText", comment: "")
    return localizedText
        .replacingOccurrences(of: "%1", with: person.name)
        .replacingOccurrences(of: "%2", with: format(price, currencyCode: currencyCode))
}

func hey(_ person: Person, balances: [CurrencyAmount]) -> String {
    let formatted = ListFormatter.localizedString(byJoining: balances.map {
        format($0.amount, currencyCode: $0.currencyCode)
    })
    let localizedText = NSLocalizedString("IOU.ShareText", comment: "")
    return localizedText
        .replacingOccurrences(of: "%1", with: person.name)
        .replacingOccurrences(of: "%2", with: formatted)
}

func countryName(for countryCode: String) -> String {
    let langCode = Locale.preferredLanguages[0]
    let current = Locale(identifier: langCode)
    if countryCode.contains("-") {
        return NSLocalizedString("State.\(countryCode)", comment: "")
    } else {
        return current.localizedString(forRegionCode: countryCode) ?? countryCode
    }
}

struct CurrencyAmount: Equatable, Hashable, Identifiable {
    let currencyCode: String
    let amount: Double

    var id: String { currencyCode }
}
