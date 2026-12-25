import Komponents
import SwiftData
import SwiftUI
import TipKit

enum IOUViewMode: String, CaseIterable {
    case net = "IOU.ViewMode.Net"
    case byPerson = "IOU.ViewMode.ByPerson"
    case byReceipt = "IOU.ViewMode.ByReceipt"
    case byLender = "IOU.ViewMode.ByLender"
}

struct IOUView: View {

    @Environment(\.modelContext) var modelContext
    @EnvironmentObject var navigationManager: NavigationManager
    @EnvironmentObject var toastManager: ToastManager
    @Query(sort: \Person.name) var people: [Person]
    @Query var receipts: [Receipt]
    @AppStorage(wrappedValue: 0, "ShareRounding", store: defaults) var shareRounding: Int
    @AppStorage(wrappedValue: "", "CurrencySymbol", store: defaults) var currencySymbol: String
    @State var personWhoPaid: Person?
    @State var isInitialLoadCompleted: Bool = false
    @State var viewMode: IOUViewMode = .net
    @State var personToSettle: Person?
    @ScaledMetric var copyIconSize: CGFloat = 20.0
    @ScaledMetric var shareIconSize: CGFloat = 24.0

    var body: some View {
        NavigationStack(path: $navigationManager.iouTabPath) {
            let balances = personWhoPaid.map { owedBalances(for: $0) } ?? [:]
            let totals = aggregatedTotals(from: balances)
            let unroundedTotals = personWhoPaid.map {
                aggregatedTotals(from: owedBalances(for: $0, rounded: false))
            } ?? []
            VStack(alignment: .leading, spacing: 0.0) {
                TipView(IOUTip())
                    .padding(20.0)
                if personWhoPaid != nil {
                    Picker("IOU.ViewMode", selection: $viewMode) {
                        ForEach(IOUViewMode.allCases, id: \.self) { mode in
                            Text(LocalizedStringKey(mode.rawValue))
                                .tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20.0)
                    .padding(.bottom, 8.0)
                    if viewMode == .net, let selected = personWhoPaid {
                        netSummaryBanner(for: selected)
                    } else {
                        summaryBanner(totals: totals, unroundedTotals: unroundedTotals)
                    }
                }
                Group {
                    switch viewMode {
                    case .net:
                        iouNetView()
                    case .byPerson:
                        iouByPersonView(balances: balances)
                    case .byReceipt:
                        iouByReceiptView()
                    case .byLender:
                        iouByLenderView(balances: balances)
                    }
                }
                .listStyle(.sidebar)
                .overlay {
                    if personWhoPaid == nil {
                        HintOverlay(image: "filemenu.and.selection", text: "IOU.Hint")
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0.0) {
                    Picker(selection: $personWhoPaid) {
                        Text("Shared.NoSelection")
                            .tag(nil as Person?)
                        if let mePerson = people.first(where: { $0.id == "ME" }) {
                            PersonRow(person: mePerson)
                                .tag(mePerson as Person?)
                        }
                        ForEach(people.filter({ $0.id != "ME" })) { person in
                            PersonRow(person: person)
                                .tag(person as Person?)
                        }
                    } label: {
                        Text(selectorTitleKey)
                            .tint(.primary)
                            .bold()
                    }
                    .pickerStyle(.navigationLink)
                    .padding()
                    .background(.regularMaterial)
                }
            }
            .navigationTitle("ViewTitle.IOU")
            .navigationDestination(for: ViewPath.self) { viewPath in
                switch viewPath {
                case .settlementHistory:
                    SettlementHistoryView()
                default:
                    Color.clear
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        navigationManager.push(.settlementHistory, for: .iou)
                    } label: {
                        Label("IOU.History.Title", systemImage: "clock.arrow.circlepath")
                    }
                }
            }
            .alert("IOU.SettleUp.Confirm.Title",
                   isPresented: Binding(get: { personToSettle != nil },
                                        set: { if !$0 { personToSettle = nil } }),
                   presenting: personToSettle) { target in
                Button("IOU.SettleUp", role: .destructive) {
                    performSettleUp(with: target)
                    personToSettle = nil
                }
                Button(role: .cancel) {
                    personToSettle = nil
                }
            } message: { target in
                Text(NSLocalizedString("IOU.SettleUp.Confirm.Message", comment: "")
                    .replacingOccurrences(of: "%1", with: target.name))
            }
            .onAppear {
                if !isInitialLoadCompleted {
                    personWhoPaid = people.first(where: { $0.id == "ME" })
                    isInitialLoadCompleted = true
                }
            }
        }
    }

    private var selectorTitleKey: LocalizedStringKey {
        switch viewMode {
        case .net: "IOU.SelectPerson"
        case .byLender: "IOU.SelectBorrower"
        case .byPerson, .byReceipt: "IOU.SelectLender"
        }
    }

    private func performSettleUp(with other: Person) {
        guard let selected = personWhoPaid else { return }
        let records = SettlementEngine.settleUp(between: selected, and: other, in: modelContext)
        guard !records.isEmpty else { return }
        DuesApp.reloadWidget()
        let msg = NSLocalizedString("IOU.SettleUp.Toast", comment: "")
            .replacingOccurrences(of: "%1", with: other.name)
        toastManager.show(message: msg)
    }

    @ViewBuilder
    func netSummaryBanner(for selected: Person) -> some View {
        let netByCurrency = overallNetTotals(for: selected)
        if !netByCurrency.isEmpty {
            HStack(alignment: .top, spacing: 8.0) {
                Text("IOU.Summary.NetBalance")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                VStack(alignment: .trailing, spacing: 2.0) {
                    ForEach(netByCurrency) { entry in
                        let prefix = entry.amount > 0 ? "+" : ""
                        Text(verbatim: "\(prefix)\(format(entry.amount, currencyCode: entry.currencyCode))")
                            .font(.subheadline)
                            .monospaced()
                            .bold()
                            .foregroundStyle(entry.amount > 0 ? Color.green : (entry.amount < 0 ? Color.red : Color.secondary))
                    }
                }
            }
            .padding(.horizontal, 20.0)
            .padding(.bottom, 8.0)
        }
    }

    private func overallNetTotals(for selected: Person) -> [CurrencyAmount] {
        var minorByCurrency: [String: Int64] = [:]
        var placesByCurrency: [String: Int] = [:]
        for other in people where other.id != selected.id {
            for balance in selected.netBalances(with: other, rounded: true) {
                let places = currencyDecimalPlaces(for: balance.currencyCode)
                placesByCurrency[balance.currencyCode] = places
                minorByCurrency[balance.currencyCode, default: 0] += Money.minorUnits(balance.net, places: places)
            }
        }
        let globalCode = resolvedCurrencyCode()
        return minorByCurrency
            .sorted { lhs, rhs in
                if lhs.key == globalCode { return true }
                if rhs.key == globalCode { return false }
                return lhs.key < rhs.key
            }
            .map { code, minor in
                CurrencyAmount(currencyCode: code, amount: Money.amount(minor, places: placesByCurrency[code] ?? 2))
            }
    }

    @ViewBuilder
    func summaryBanner(totals: [CurrencyAmount], unroundedTotals: [CurrencyAmount]) -> some View {
        if personWhoPaid != nil && !totals.isEmpty {
            let unroundedMap = Dictionary(uniqueKeysWithValues: unroundedTotals.map { ($0.currencyCode, $0.amount) })
            VStack(alignment: .trailing, spacing: 4.0) {
                HStack(alignment: .top, spacing: 8.0) {
                    Text(viewMode == .byLender ? "IOU.Summary.TotalYouOwe" : "IOU.Summary.TotalOwedToYou")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2.0) {
                        ForEach(totals) { total in
                            Text(format(total.amount, currencyCode: total.currencyCode))
                                .font(.subheadline)
                                .monospaced()
                                .bold()
                        }
                    }
                }
                let roundingParts = totals.compactMap { total -> String? in
                    let diff = total.amount - (unroundedMap[total.currencyCode] ?? total.amount)
                    return isVisibleRounding(diff) ? format(diff, currencyCode: total.currencyCode) : nil
                }
                if !roundingParts.isEmpty {
                    Text(NSLocalizedString("IOU.Summary.Rounding", comment: "")
                        .replacingOccurrences(of: "%1", with: roundingParts.joined(separator: ", ")))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 20.0)
            .padding(.bottom, 8.0)
        }
    }

    func owedBalances(for selected: Person, rounded: Bool = true) -> [PersistentIdentifier: [CurrencyAmount]] {
        var result: [PersistentIdentifier: [CurrencyAmount]] = [:]
        for person in people where person.id != selected.id {
            let (borrower, lender) = viewMode == .byLender ? (selected, person) : (person, selected)
            let balances = borrower.sumsOwedByCurrency(to: lender, rounded: rounded)
            if !balances.isEmpty {
                result[person.persistentModelID] = balances
            }
        }
        return result
    }

    func aggregatedTotals(from balances: [PersistentIdentifier: [CurrencyAmount]]) -> [CurrencyAmount] {
        var totalsByCurrency: [String: Int64] = [:]
        var placesByCurrency: [String: Int] = [:]
        for list in balances.values {
            for item in list {
                let places = currencyDecimalPlaces(for: item.currencyCode)
                placesByCurrency[item.currencyCode] = places
                totalsByCurrency[item.currencyCode, default: 0] += Money.minorUnits(item.amount, places: places)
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

    @ViewBuilder
    func iouNetView() -> some View {
        List(people) { person in
            if let selected = self.personWhoPaid, person.id != selected.id {
                let netBalances = selected.netBalances(with: person, rounded: true)
                if !netBalances.isEmpty {
                    Section {
                        ForEach(netBalances) { balance in
                            if balance.owedToSelected > 0 {
                                HStack {
                                    Text(NSLocalizedString("IOU.Net.OwesSelected", comment: "")
                                        .replacingOccurrences(of: "%1", with: person.name))
                                    Spacer()
                                    Text(format(balance.owedToSelected, currencyCode: balance.currencyCode))
                                        .font(.subheadline)
                                        .monospaced()
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if balance.selectedOwes > 0 {
                                HStack {
                                    Text(NSLocalizedString("IOU.Net.SelectedOwes", comment: "")
                                        .replacingOccurrences(of: "%1", with: person.name))
                                    Spacer()
                                    Text(format(balance.selectedOwes, currencyCode: balance.currencyCode))
                                        .font(.subheadline)
                                        .monospaced()
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        Button {
                            personToSettle = person
                        } label: {
                            Label("IOU.SettleUp", systemImage: "checkmark.circle")
                                .frame(maxWidth: .infinity)
                        }
                    } header: {
                        HStack(alignment: .center, spacing: 16.0) {
                            PersonAvatar(person: person, size: 30.0)
                            Text(verbatim: person.name)
                                .bold()
                                .foregroundColor(.primary)
                                .textCase(nil)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .allowsTightening(true)
                                .font(.body)
                            Spacer()
                            let positiveBalances = netBalances
                                .filter { $0.net > 0 }
                                .map { CurrencyAmount(currencyCode: $0.currencyCode, amount: $0.net) }
                            if !positiveBalances.isEmpty {
                                ShareLink(item: hey(person, balances: positiveBalances)) {
                                    Image(systemName: "square.and.arrow.up")
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: shareIconSize, height: shareIconSize)
                                }
                                .accessibilityLabel(Text("Shared.SendReminder"))
                            }
                        }
                        .listRowInsets(EdgeInsets(top: 16.0, leading: 0.0, bottom: 8.0, trailing: 0.0))
                    } footer: {
                        VStack(alignment: .leading, spacing: 4.0) {
                            ForEach(netBalances) { balance in
                                HStack(alignment: .center, spacing: 8.0) {
                                    Text(netFooterLabel(for: balance, other: person))
                                        .font(.body)
                                    Spacer()
                                    if balance.net != 0 {
                                        Text(format(abs(balance.net), currencyCode: balance.currencyCode))
                                            .font(.subheadline)
                                            .monospaced()
                                    }
                                }
                            }
                        }
                        .bold()
                        .foregroundStyle(.primary)
                    }
                }
            }
        }
    }

    private func netFooterLabel(for balance: PairNetBalance, other: Person) -> String {
        if balance.net > 0 {
            return NSLocalizedString("IOU.Net.Summary.OwesYou", comment: "")
                .replacingOccurrences(of: "%1", with: other.name)
        } else if balance.net < 0 {
            return NSLocalizedString("IOU.Net.Summary.YouOwe", comment: "")
                .replacingOccurrences(of: "%1", with: other.name)
        } else {
            return NSLocalizedString("IOU.Net.Summary.Even", comment: "")
        }
    }

    @ViewBuilder
    func iouByPersonView(balances: [PersistentIdentifier: [CurrencyAmount]]) -> some View {
        List(people) { person in
            let personBalances = balances[person.persistentModelID] ?? []
            if let personWhoPaid = self.personWhoPaid, !(personWhoPaid.receiptsPaid?.isEmpty ?? true) {
                if person.id != personWhoPaid.id && !personBalances.isEmpty {
                    Section {
                        // IMPORTANT: Do NOT refactor anything here! SwiftUI will reuse views in an unexpected
                        // manner, and cause totals to appear incorrectly (calculation is CORRECT).
                        ForEach(person.receiptsParticipated ?? []) { receipt in
                            if receipt.personWhoPaid == personWhoPaid {
                                HStack(alignment: .center, spacing: 4.0) {
                                    Text(receipt.name)
                                    Spacer()
                                    Text(format(receipt.roundedSumOwed(to: personWhoPaid, for: person),
                                                currencyCode: receipt.currencyCode))
                                        .font(.subheadline)
                                        .monospaced()
                                }
                            }
                        }
                        ForEach(person.roundingDifferencesByCurrency(to: personWhoPaid)) { diff in
                            RoundingRow(difference: diff.amount, currencyCode: diff.currencyCode)
                        }
                        Button {
                            personToSettle = person
                        } label: {
                            Label("IOU.SettleUp", systemImage: "checkmark.circle")
                                .frame(maxWidth: .infinity)
                        }
                    } header: {
                        HStack(alignment: .center, spacing: 16.0) {
                            PersonAvatar(person: person, size: 30.0)
                            Text(verbatim: person.name)
                                .bold()
                                .foregroundColor(.primary)
                                .textCase(nil)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .allowsTightening(true)
                                .font(.body)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = personBalances
                                    .map { format($0.amount, currencyCode: $0.currencyCode) }
                                    .joined(separator: ", ")
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: copyIconSize, height: copyIconSize)
                            }
                            .accessibilityLabel(Text("Shared.CopyAmount"))
                            ShareLink(item: hey(person, balances: personBalances)) {
                                Image(systemName: "square.and.arrow.up")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: shareIconSize, height: shareIconSize)
                            }
                            .accessibilityLabel(Text("Shared.SendReminder"))
                        }
                        .listRowInsets(EdgeInsets(top: 16.0, leading: 0.0, bottom: 8.0, trailing: 0.0))
                    } footer: {
                        HStack(alignment: .top, spacing: 8.0) {
                            Text("IOU.TotalBorrowed")
                                .font(.body)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2.0) {
                                ForEach(personBalances) { item in
                                    Text(format(item.amount, currencyCode: item.currencyCode))
                                        .font(.subheadline)
                                        .monospaced()
                                }
                            }
                        }
                        .bold()
                        .foregroundStyle(.primary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    func iouByReceiptView() -> some View {
        List(receipts) { receipt in
            if let personWhoPaid = self.personWhoPaid, receipt.personWhoPaid == personWhoPaid {
                let amountsOwed = receipt.borrowers()
                    .map { (borrower: $0, amount: receipt.roundedSumOwed(to: personWhoPaid, for: $0)) }
                    .filter { $0.amount > 0 }
                if !amountsOwed.isEmpty {
                    Section {
                        ForEach(amountsOwed, id: \.borrower.id) { borrower, amount in
                            HStack(alignment: .center, spacing: 8.0) {
                                PersonAvatar(person: borrower, size: 24.0)
                                Text(borrower.name)
                                Spacer()
                                Text(format(amount, currencyCode: receipt.currencyCode))
                                    .font(.subheadline)
                                    .monospaced()
                            }
                        }
                        RoundingRow(difference: receipt.roundingDifference(), currencyCode: receipt.currencyCode)
                    } header: {
                        HStack(alignment: .center, spacing: 8.0) {
                            Text(receipt.name)
                                .bold()
                                .foregroundColor(.primary)
                                .textCase(nil)
                                .font(.body)
                            Spacer()
                        }
                        .listRowInsets(EdgeInsets(top: 16.0, leading: 0.0, bottom: 8.0, trailing: 0.0))
                    } footer: {
                        let totalOwed = amountsOwed.reduce(0.0) { $0 + $1.amount }
                        HStack(alignment: .center, spacing: 8.0) {
                            Text("IOU.TotalBorrowed")
                                .font(.body)
                            Spacer()
                            Text(format(totalOwed, currencyCode: receipt.currencyCode))
                                .font(.subheadline)
                                .monospaced()
                        }
                        .bold()
                        .foregroundStyle(.primary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    func iouByLenderView(balances: [PersistentIdentifier: [CurrencyAmount]]) -> some View {
        List(people) { lender in
            let lenderBalances = balances[lender.persistentModelID] ?? []
            if let selectedBorrower = self.personWhoPaid, !(lender.receiptsPaid?.isEmpty ?? true) {
                if lender.id != selectedBorrower.id && !lenderBalances.isEmpty {
                    Section {
                        ForEach(selectedBorrower.receiptsParticipated ?? []) { receipt in
                            if receipt.personWhoPaid == lender {
                                HStack(alignment: .center, spacing: 4.0) {
                                    Text(receipt.name)
                                    Spacer()
                                    Text(format(receipt.roundedSumOwed(to: lender, for: selectedBorrower),
                                                currencyCode: receipt.currencyCode))
                                        .font(.subheadline)
                                        .monospaced()
                                }
                            }
                        }
                        ForEach(selectedBorrower.roundingDifferencesByCurrency(to: lender)) { diff in
                            RoundingRow(difference: diff.amount, currencyCode: diff.currencyCode)
                        }
                        Button {
                            personToSettle = lender
                        } label: {
                            Label("IOU.SettleUp", systemImage: "checkmark.circle")
                                .frame(maxWidth: .infinity)
                        }
                    } header: {
                        HStack(alignment: .center, spacing: 16.0) {
                            PersonAvatar(person: lender, size: 30.0)
                            Text(verbatim: lender.name)
                                .bold()
                                .foregroundColor(.primary)
                                .textCase(nil)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .allowsTightening(true)
                                .font(.body)
                            Spacer()
                        }
                        .listRowInsets(EdgeInsets(top: 16.0, leading: 0.0, bottom: 8.0, trailing: 0.0))
                    } footer: {
                        HStack(alignment: .top, spacing: 8.0) {
                            Text("IOU.TotalOwed")
                                .font(.body)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2.0) {
                                ForEach(lenderBalances) { item in
                                    Text(format(item.amount, currencyCode: item.currencyCode))
                                        .font(.subheadline)
                                        .monospaced()
                                }
                            }
                        }
                        .bold()
                        .foregroundStyle(.primary)
                    }
                }
            }
        }
    }
}
