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
        VStack(alignment: .leading, spacing: 10) {
            if let error {
                Text(error).foregroundStyle(.secondary)
            }
            if let payments {
                if payments.isEmpty {
                    ContentUnavailableView("No payments", systemImage: "creditcard")
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            if !selecting {
                                Card {
                                    SpendingChart(payments: payments)
                                }
                                Text("Estimated from successful purchases at listed prices. Excludes credit top-ups.")
                                    .font(.caption).foregroundStyle(.secondary)
                                    .padding(.horizontal, 4)
                            }
                            SectionHeader(title: "Payments") {
                                HStack(spacing: 10) {
                                    if loadingID != nil { ProgressView().controlSize(.mini) }
                                    if selecting {
                                        Button("Preview (\(selected.count))") {
                                            var seen = Set<String>()
                                            showInvoices(payments.compactMap(\.id).filter { selected.contains($0) && seen.insert($0).inserted })
                                        }
                                        .disabled(selected.isEmpty)
                                    }
                                    Button(selecting ? "Done" : "Select") {
                                        selected.removeAll()
                                        selecting.toggle()
                                    }
                                }
                                .buttonStyle(.borderless)
                                .font(.subheadline)
                                .disabled(loadingID != nil)
                            }
                            LazyVStack(spacing: 0) {
                                ForEach(Array(payments.enumerated()), id: \.offset) { index, payment in
                                    if index > 0 { Divider() }
                                    row(payment)
                                }
                            }
                            .cardStyle()
                        }
                    }
                    .scrollIndicators(.never)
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

    private func row(_ payment: Payment) -> some View {
        HStack(spacing: 10) {
            if selecting, let id = payment.id, !id.isEmpty {
                Toggle("Select invoice", isOn: Binding(get: { selected.contains(id) }, set: { enabled in
                    if enabled { selected.insert(id) } else { selected.remove(id) }
                }))
                .toggleStyle(.checkbox)
                .labelsHidden()
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(payment.eventDescription ?? payment.eventType ?? "—")
                    .lineLimit(1)
                Text([payment.dateLabel, payment.status?.localizedCapitalized].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let price = payment.listedPrice {
                Text(price.formatted(.currency(code: "EUR")))
                    .monospacedDigit()
            }
            if !selecting, let id = payment.id, !id.isEmpty {
                if loadingID == id {
                    ProgressView().controlSize(.small)
                } else {
                    Button("View invoice", systemImage: "doc.text") { showInvoices([id]) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .help("View invoice")
                        .disabled(loadingID != nil)
                }
            }
        }
        .padding(.vertical, 6)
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
        let calendar = Calendar.current
        let unit: Calendar.Component = yearly ? .year : .month
        let span = yearly ? 5 : 12
        let all = SpendingPeriod.totals(payments, yearly: yearly)
        // Always show a continuous window ending at the latest purchase so bars are evenly spaced.
        let last = all.last?.id ?? calendar.dateInterval(of: unit, for: .now)?.start ?? .now
        let first = calendar.date(byAdding: unit, value: -(span - 1), to: last) ?? last
        let end = calendar.date(byAdding: unit, value: 1, to: last) ?? last
        let periods = all.filter { $0.id >= first && $0.id < end }
        let current = periods.first { period in
            (hover ?? selected).map { calendar.isDate(period.id, equalTo: $0, toGranularity: unit) } ?? false
        } ?? periods.last
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Spending").font(.subheadline.weight(.semibold))
                Spacer()
                Picker("Spending", selection: $yearly) {
                    Text("Monthly").tag(false)
                    Text("Yearly").tag(true)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                .fixedSize()
                .onChange(of: yearly) { selected = nil }
            }
            if let current {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(current.id, format: yearly ? .dateTime.year() : .dateTime.month(.wide).year())
                            .foregroundStyle(.secondary)
                        if let prior = calendar.date(byAdding: unit, value: -1, to: current.id),
                           let previous = periods.first(where: { $0.id == prior }) {
                            let change = current.amount - previous.amount
                            Text(change == 0 ? String(localized: "Same as previous period")
                                 : String(localized: "\(change > 0 ? "+" : "−")\(abs(change).formatted(.currency(code: "EUR"))) vs previous period"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Text(current.amount, format: .currency(code: "EUR"))
                        .font(.title3.weight(.semibold))
                }
                .monospacedDigit()
                Chart(periods) { period in
                    BarMark(x: .value("Period", period.id, unit: unit),
                            y: .value("EUR", NSDecimalNumber(decimal: period.amount).doubleValue))
                        .foregroundStyle(Color.accentColor)
                        .cornerRadius(3)
                        .opacity(period.id == current.id ? 1 : 0.45)
                }
                .chartXScale(domain: first...end)
                .inspectDates($hover, selection: $selected)
                .chartXAxis {
                    AxisMarks(values: .stride(by: unit, count: yearly ? 1 : 3)) {
                        AxisGridLine()
                        AxisValueLabel(format: yearly ? .dateTime.year() : .dateTime.month(.abbreviated).year(.twoDigits),
                                       collisionResolution: .greedy)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                        AxisGridLine()
                        AxisValueLabel()
                    }
                }
                .frame(height: 110)
                .padding(.top, 4)
            } else {
                Text("No priced purchases available.").foregroundStyle(.secondary)
            }
        }
    }
}
