import SwiftUI
import PDFKit
import Charts
import UniformTypeIdentifiers

struct Payment: Decodable {
    let id: String?
    let amount: Int64?
    let eventDescription, eventType, date, status: String?

    // Membership amounts can be allowances in KB. The description gives
    // the advertised plan price, not necessarily the final invoice total.
    var listedPrice: Decimal? {
        if eventType?.uppercased() == "CREDITADDED", let amount {
            return Decimal(amount) / 100
        }
        guard let description = eventDescription,
              let range = description.range(of: #"€\s*[0-9]+(?:[.,][0-9]{1,2})?(?![0-9.,])"#,
                                            options: .regularExpression) else { return nil }
        let number = description[range].dropFirst().trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
        return Decimal(string: number, locale: Locale(identifier: "en_US_POSIX"))
    }

    var paymentDate: Date? {
        guard let date else { return nil }
        return UsageReport.Event(eventTime: date, callTypeDescription: nil, volume: nil).date
    }

    var dateLabel: String {
        paymentDate?.formatted(date: .abbreviated, time: .omitted) ?? date ?? "—"
    }
}

struct PaymentHistory: Decodable {
    let transactions: [Payment]

    static func invoiceData(_ data: Data) -> Data? {
        guard let response = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = response["CAFResponse"] else { return nil }

        func extract(_ item: Any) -> Data? {
            if let fields = item as? [String: Any] {
                for value in fields.values {
                    if let pdf = extract(value) { return pdf }
                }
            } else if let text = item as? String {
                let encoded = text.components(separatedBy: "base64,").last ?? text
                if let pdf = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters),
                   pdf.starts(with: "%PDF-".utf8), let document = PDFDocument(data: pdf),
                   document.pageCount > 0 { return pdf }
            }
            return nil
        }
        return extract(payload)
    }
}

struct PaymentsView: View {
    let account: Account
    @Environment(\.openWindow) private var openWindow
    @State private var payments: [Payment]?
    @State private var selected = Set<String>()
    @State private var selecting = false
    @State private var loadingID: String?
    @State private var error: LocalizedStringResource?
    @State private var invoiceTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let error {
                Text(error).foregroundStyle(.secondary)
            }
            if let payments {
                if payments.isEmpty {
                    ContentUnavailableView("No payments", systemImage: "creditcard")
                } else {
                    HStack {
                        Button(selecting ? "Cancel" : "Select invoices") {
                            selected.removeAll()
                            selecting.toggle()
                        }
                        Spacer()
                        if selecting {
                            Button("Preview PDF (\(selected.count))") {
                                var seen = Set<String>()
                                showInvoices(payments.compactMap(\.id).filter { selected.contains($0) && seen.insert($0).inserted })
                            }
                            .disabled(selected.isEmpty)
                        }
                        if loadingID != nil { ProgressView().controlSize(.small) }
                    }
                    .disabled(loadingID != nil)
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            if !selecting {
                                SpendingChart(payments: payments)
                                Divider()
                            }
                            ForEach(Array(payments.enumerated()), id: \.offset) { _, payment in
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(payment.eventDescription ?? payment.eventType ?? "—")
                                            .font(.headline)
                                        Text([payment.dateLabel, payment.status].compactMap { $0 }.joined(separator: " · "))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if let price = payment.listedPrice {
                                        Text(price.formatted(.currency(code: "EUR")))
                                            .monospacedDigit()
                                    }
                                    if let id = payment.id, !id.isEmpty {
                                        if selecting {
                                            Toggle("Select invoice", isOn: Binding(get: { selected.contains(id) }, set: { enabled in
                                                if enabled { selected.insert(id) } else { selected.remove(id) }
                                            }))
                                            .toggleStyle(.checkbox)
                                            .labelsHidden()
                                        } else if loadingID == id {
                                            ProgressView().controlSize(.small)
                                        } else {
                                            Button("View invoice", systemImage: "doc.text") { showInvoices([id]) }
                                                .labelStyle(.iconOnly)
                                                .buttonStyle(.borderless)
                                                .help("View invoice")
                                                .disabled(loadingID != nil)
                                        }
                                    }
                                }
                                Divider()
                            }
                        }
                    }
                }
            } else if error == nil {
                ProgressView("Loading payments…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: account.updated) {
            error = nil
            do {
                let latest = try await account.payments()
                selected.formIntersection(latest.compactMap(\.id))
                payments = latest
            } catch {
                if !Task.isCancelled { self.error = "Couldn’t load payments. Refresh to retry." }
            }
        }
        .onDisappear { invoiceTask?.cancel() }
    }

    private func showInvoices(_ ids: [String]) {
        guard let first = ids.first else { return }
        loadingID = first
        error = nil
        invoiceTask = Task {
            defer { loadingID = nil }
            do {
                try await account.loadInvoices(ids: ids)
                NSApplication.shared.activate()
                openWindow(id: "invoice")
            } catch {
                if !Task.isCancelled { self.error = "Couldn’t open an invoice for this transaction." }
            }
        }
    }
}

struct InvoiceView: View {
    let account: Account
    @State private var saveFailed = false
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        Group {
            if let data = account.invoice {
                InvoicePDF(data: data)
            }
        }
        .toolbar {
            Button("Save PDF…", systemImage: "square.and.arrow.down") {
                guard let data = account.invoice else { return }
                let panel = NSSavePanel()
                panel.allowedContentTypes = [.pdf]
                panel.nameFieldStringValue = "My48.pdf"
                guard panel.runModal() == .OK, let url = panel.url else { return }
                do { try data.write(to: url, options: .atomic) }
                catch { saveFailed = true }
            }
            .keyboardShortcut("s")
        }
        .alert("Couldn’t save the PDF.", isPresented: $saveFailed) {
            Button("OK") {}
        }
        .onChange(of: account.invoice) {
            if account.invoice == nil { dismissWindow(id: "invoice") }
        }
    }
}

private struct InvoicePDF: NSViewRepresentable {
    let data: Data

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        view.document = PDFDocument(data: data)
    }
}


struct SpendingPeriod: Identifiable {
    let id: Date
    let amount: Decimal

    static func totals(_ payments: [Payment], yearly: Bool) -> [Self] {
        var sums: [Date: Decimal] = [:]
        for payment in payments {
            guard payment.status?.uppercased() == "SUCCESS",
                  payment.eventType?.uppercased() != "CREDITADDED",
                  let price = payment.listedPrice, let date = payment.paymentDate,
                  let start = Calendar.current.dateInterval(of: yearly ? .year : .month, for: date)?.start
            else { continue }
            sums[start, default: 0] += price
        }
        return sums.map { Self(id: $0.key, amount: $0.value) }.sorted { $0.id < $1.id }
    }
}

private struct SpendingChart: View {
    let payments: [Payment]
    @State private var yearly = false
    @State private var selected: Date?
    @State private var hover: Date?

    var body: some View {
        let periods = Array(SpendingPeriod.totals(payments, yearly: yearly).suffix(yearly ? 5 : 12))
        let unit: Calendar.Component = yearly ? .year : .month
        let current = periods.first { period in
            (hover ?? selected).map { Calendar.current.isDate(period.id, equalTo: $0, toGranularity: unit) } ?? false
        } ?? periods.last
        VStack(alignment: .leading, spacing: 8) {
            Picker("Spending", selection: $yearly) {
                Text("Monthly").tag(false)
                Text("Yearly").tag(true)
            }
            .pickerStyle(.segmented)
            .onChange(of: yearly) { selected = nil }
            if let current {
                HStack {
                    Text(current.id, format: yearly ? .dateTime.year() : .dateTime.month(.wide).year())
                    Spacer()
                    Text(current.amount, format: .currency(code: "EUR")).bold()
                }
                if let prior = Calendar.current.date(byAdding: unit, value: -1, to: current.id),
                   let previous = periods.first(where: { $0.id == prior }) {
                    Text("Change from previous period \((current.amount - previous.amount).formatted(.currency(code: "EUR")))")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("No previous period to compare.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Chart(periods) { period in
                    BarMark(x: .value("Period", period.id, unit: unit),
                            y: .value("EUR", NSDecimalNumber(decimal: period.amount).doubleValue))
                        .cornerRadius(3)
                        .opacity(period.id == current.id ? 1 : 0.5)
                }
                .inspectDates($hover, selection: $selected)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) {
                        AxisValueLabel(format: yearly ? .dateTime.year() : .dateTime.month(.abbreviated))
                    }
                }
                .frame(height: 110)
                Text("Estimated from successful purchases at listed prices. Excludes credit top-ups.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("No priced purchases available.").foregroundStyle(.secondary)
            }
        }
    }
}
