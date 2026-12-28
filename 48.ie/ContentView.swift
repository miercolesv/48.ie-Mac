import SwiftUI
import Charts
import Sparkle
import ServiceManagement
import UserNotifications

struct ContentView: View {
    let account: Account
    @State private var dashboardID = UUID()
    private enum Section { case overview, usage, roaming, payments }
    @State private var section = Section.overview
    var inSignInWindow = false
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("My48", systemImage: "antenna.radiowaves.left.and.right")
                    .font(.headline)
                Spacer()
                if !account.profiles.isEmpty {
                    Menu {
                        ForEach(account.profiles) { profile in
                            Button {
                                account.switchAccount(to: profile.id)
                            } label: {
                                Label(profile.name, systemImage: profile.id == account.profileID ? "checkmark" : "person")
                            }
                        }
                        Divider()
                        Button("Add account…", systemImage: "person.badge.plus") { account.addAccount() }
                    } label: {
                        Label("Accounts", systemImage: "person.crop.circle")
                    }
                    .labelStyle(.iconOnly)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .disabled(account.busy)
                    .help(account.profiles.first(where: { $0.id == account.profileID })?.name ?? String(localized: "Accounts"))
                }
                if account.phase == .dashboard {
                    Button("Settings", systemImage: "gearshape") {
                        openWindow(id: "settings")
                        NSApplication.shared.activate()
                    }
                    .labelStyle(.iconOnly)
                    .keyboardShortcut(",")
                    .help("Settings (⌘,)")
                }
                if account.busy {
                    ProgressView().controlSize(.small)
                } else if account.phase == .dashboard {
                    Button("Refresh", systemImage: "arrow.clockwise") { account.submit() }
                        .labelStyle(.iconOnly)
                        .keyboardShortcut("r")
                        .help("Refresh balance (⌘R)")
                }
            }
            .buttonStyle(.borderless)
            if let version = My48Shortcuts.reminder.version {
                HStack {
                    Label("My48 \(version) available", systemImage: "arrow.down.circle")
                    Spacer()
                    Button("View update") { My48Shortcuts.updates.checkForUpdates(nil) }
                }
            }
            if account.phase != .dashboard {
                SignIn(account: account)
                    .disabled(account.busy)
                if !inSignInWindow && account.phase == .login {
                    Button("Open sign-in window for 1Password") {
                        NSApplication.shared.activate()
                        openWindow(id: "sign-in")
                    }
                    .buttonStyle(.link)
                    .disabled(account.busy)
                }
            } else if let balance = account.balance {
                Picker("View", selection: $section) {
                    Text("Overview").tag(Section.overview)
                    Text("Usage").tag(Section.usage)
                    Text("Roaming").tag(Section.roaming)
                    Text("Payments").tag(Section.payments)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                if section == .payments {
                    PaymentsView(account: account).frame(height: 324)
                } else if section == .roaming {
                    RoamingView(balance: balance, account: account)
                } else if section == .usage {
                    UsageView(account: account)
                        .frame(height: 324)
                } else {
                    Dashboard(balance: balance, history: account.history, report: account.report, account: account)
                }
            }
            if let message = account.message {
                Text(message)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                if account.phase != .login || !account.profiles.isEmpty {
                    Button(account.phase == .dashboard ? "Sign out" : "Cancel") {
                        account.signOut()
                    }
                    .disabled(account.busy)
                }
                Spacer()
                if let updated = account.updated {
                    Group {
                        if account.cached {
                            Text(updated.formatted(date: .abbreviated, time: .shortened))
                        } else {
                            Text("Updated \(updated, style: .time)")
                        }
                    }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .buttonStyle(.borderless)
        }
        .id(account.profileID)
        .padding(16)
        .frame(width: account.phase == .dashboard ? 392 : 344)
        .onChange(of: account.phase) { section = .overview }
        .onChange(of: account.profileID) { section = .overview }
        .onChange(of: account.updated) { _, updated in
            if inSignInWindow && updated != nil {
                dismissWindow(id: "sign-in")
            }
        }
        .onAppear {
            if !inSignInWindow { account.setDashboard(dashboardID, visible: true) }
        }
        .onDisappear {
            account.setDashboard(dashboardID, visible: false)
        }
    }
}

private struct SignIn: View {
    @Bindable var account: Account
    @FocusState private var emailFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if account.phase == .login {
                TextField("Email address", text: $account.email)
                    .textContentType(.emailAddress)
                    .accessibilityIdentifier("username")
                    .accessibilityLabel("Email address")
                    .focused($emailFocused)
                    .onAppear { emailFocused = true }
                SecureField("Password", text: $account.password)
                    .textContentType(.password)
                    .accessibilityLabel("Password")
                Button("Sign in") { account.submit() }
                    .disabled(account.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              account.password.isEmpty)
                    .keyboardShortcut(.defaultAction)
            } else {
                Text(account.email)
                TextField("Verification code", text: $account.code)
                    .textContentType(.oneTimeCode)
                HStack {
                    Button("Verify") { account.submit() }
                        .disabled(account.code.isEmpty)
                        .keyboardShortcut(.defaultAction)
                    Button("Resend code") { account.submit(resend: true) }
                }
            }
        }
        .controlSize(.large)
    }
}

private struct Dashboard: View {
    let balance: Balance
    let history: UsageHistory
    let report: UsageReport.Summary?
    let account: Account
    // The auto-renew value awaiting confirmation.
    @State private var pendingRenewal: Bool?

    private var extras: PlanExtras? { account.extras }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                if let fraction = balance.fraction {
                    Gauge(value: fraction) {
                        Text("Data remaining")
                    } currentValueLabel: {
                        Text(fraction, format: .percent.precision(.fractionLength(0)))
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .tint(Color.accentColor)
                }
                VStack(alignment: .leading, spacing: 2) {
                    if let plan = balance.currentMembership {
                        Text(plan).font(.callout).foregroundStyle(.secondary)
                    }
                    Text("\(balance.remainingLabel) left")
                        .font(.title2.weight(.semibold))
                    if let used = balance.usedData {
                        Text("\(dataSize(used)) used").font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.bottom, 2)

            Card {
                if balance.isUnlimited != true, let budget = balance.dailyBudget(balance.leftData) {
                    LabeledContent("Daily budget", value: dataSize(budget))
                }
                if let roaming = balance.leftFupData {
                    LabeledContent("EU roaming", value: dataSize(roaming))
                }
                if let carry = balance.carryoverData, carry > 0 {
                    LabeledContent("Carryover", value: dataSize(carry))
                }
                if let vault = extras?.vaultData {
                    LabeledContent("Data Vault", value: dataSize(vault))
                }
            }

            Card {
                LabeledContent("Minutes", value: allowance(balance.leftMinutes.map(Double.init), max: extras?.maxMinutes))
                if let mobile = balance.leftMobileMinutes {
                    LabeledContent("Mobile minutes", value: mobile.formatted())
                }
                LabeledContent("Texts", value: balance.leftText.flatMap(Double.init).map {
                    allowance($0, max: extras?.maxTexts)
                } ?? balance.leftText ?? "—")
            }

            Card {
                LabeledContent("Credit", value: balance.main.map {
                    ($0 / 100).formatted(.currency(code: "EUR"))
                } ?? "—")
                if let date = balance.expiry?.formatted(date: .abbreviated, time: .omitted) ?? balance.expiryDate {
                    // With auto-renew on, the end date is when the plan renews.
                    LabeledContent(balance.recurrenceEnabled == true ? "Renews" : "Expires") {
                        if let days = balance.daysLeft {
                            Text("\(date) · \(days) days")
                        } else {
                            Text(date)
                        }
                    }
                }
                // A queued plan is just the renewal when auto-renew is on, so only show it otherwise.
                if balance.recurrenceEnabled != true, let start = extras?.nextPlanStart {
                    LabeledContent("Next plan starts", value: start)
                }
                if let renew = balance.recurrenceEnabled {
                    LabeledContent("Auto-renew") {
                        if account.changingRenewal {
                            ProgressView().controlSize(.small)
                        } else {
                            // Ask before changing: it decides whether the plan is charged again.
                            Toggle("Auto-renew", isOn: Binding(get: { renew }, set: { pendingRenewal = $0 }))
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.mini)
                                .disabled(account.busy)
                        }
                    }
                }
            }

            let addOns = extras?.addOns(excluding: balance.currentMembership) ?? []
            if !addOns.isEmpty {
                Card {
                    ForEach(Array(addOns.enumerated()), id: \.offset) { _, addOn in
                        LabeledContent {
                            Text(addOn.dataSummary ?? "")
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(addOn.productName ?? "").foregroundStyle(.primary)
                                if let expiry = addOn.expirySummary {
                                    Text(expiry).font(.caption)
                                }
                            }
                        }
                    }
                }
            }

            if balance.isUnlimited != true, let left = balance.leftData, let days = balance.daysLeft,
               let estimate = report?.projectedRemaining(left: left, daysLeft: days)
                    ?? history.projectedRemaining(left: left, daysLeft: days) {
                Group {
                    if estimate < 0 {
                        Text("At this pace, you’ll run out before the plan ends.")
                    } else {
                        Text("Estimated at plan end: \(dataSize(estimate)) left.")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            }
        }
        .labeledContentStyle(PanelRow())
        .monospacedDigit()
        .confirmationDialog(
            pendingRenewal == true ? "Turn on auto-renew?" : "Turn off auto-renew?",
            isPresented: Binding(get: { pendingRenewal != nil }, set: { if !$0 { pendingRenewal = nil } })
        ) {
            Button(pendingRenewal == true ? "Turn On" : "Turn Off") {
                if let enabled = pendingRenewal { account.setAutoRenew(enabled) }
                pendingRenewal = nil
            }
            Button("Cancel", role: .cancel) { pendingRenewal = nil }
        } message: {
            if pendingRenewal == true {
                Text("Your plan will renew automatically when it ends, using your saved payment method.")
            } else {
                Text("Your plan will end on its expiry date and won’t renew automatically.")
            }
        }
    }

    /// "4,998 of 5,000" when the plan's maximum is known, otherwise just the amount left.
    private func allowance(_ left: Double?, max: Double?) -> String {
        guard let left else { return "—" }
        if let max, max > 0, max >= left {
            return String(localized: "\(left.formatted()) of \(max.formatted())")
        }
        return left.formatted()
    }
}

/// A group of rows on a soft rounded background, like the panels in Control Center.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 7) {
            content
        }
        .cardStyle()
    }
}

extension View {
    /// The rounded panel background used by `Card`, for containers such as lazy lists.
    func cardStyle() -> some View {
        padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(.fill.quaternary, in: .rect(cornerRadius: 10, style: .continuous))
    }
}

/// Label on the leading edge in secondary text, value on the trailing edge.
struct PanelRow: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline) {
            configuration.label
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            configuration.content
        }
    }
}

/// A small grey heading above a card.
struct SectionHeader<Accessory: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Spacer()
            accessory
        }
        .padding(.horizontal, 4)
    }
}

extension SectionHeader where Accessory == EmptyView {
    init(_ title: LocalizedStringKey) {
        self.init(title: title) { EmptyView() }
    }
}

private struct UsageView: View {
    let account: Account

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if account.historyFailed {
                Text("Couldn’t load usage history. Refresh to try again.")
                    .foregroundStyle(.secondary)
            }
            if let report = account.report, !report.entries.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Card {
                            MonthlyGraph(days: report.days, entries: report.entries)
                        }
                        if report.incomplete {
                            Text("Only records with a known date and data amount count toward daily totals.")
                                .font(.caption).foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        }
                        SectionHeader("Recent activity")
                        LazyVStack(spacing: 0) {
                            ForEach(Array(report.entries.enumerated()), id: \.element.id) { index, entry in
                                if index > 0 { Divider().padding(.leading, 30) }
                                UsageRow(entry: entry)
                            }
                        }
                        .cardStyle()
                    }
                }
                .scrollIndicators(.never)
            } else if account.loadingHistory {
                ProgressView("Loading usage…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if account.report == nil && !account.history.days.isEmpty {
                SectionHeader("Recorded on this Mac")
                Card {
                    MonthlyGraph(days: account.history.days, entries: [])
                }
                Spacer()
            } else if !account.historyFailed {
                ContentUnavailableView("No usage records", systemImage: "chart.bar")
            } else {
                Spacer()
            }
        }
    }
}

private struct UsageRow: View {
    let entry: UsageReport.Entry

    var body: some View {
        let type = entry.event.callTypeDescription?.uppercased()
        HStack(spacing: 10) {
            Image(systemName: type == "CALL" ? "phone.fill" : type == "TEXT" ? "message.fill" : "arrow.up.arrow.down")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                switch type {
                case "CALL": Text("Call")
                case "TEXT": Text("Text message")
                case "DATA": Text("Mobile data")
                default: Text(entry.event.callTypeDescription ?? "—")
                }
                Group {
                    if let date = entry.date {
                        Text(date.formatted(date: .abbreviated, time: .shortened))
                    } else {
                        Text(entry.event.eventTime ?? "—")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            // Format data the same way as the rest of the app; keep other volumes as sent.
            Text(entry.event.kilobytes.map { dataSize($0) } ?? entry.event.volume ?? "—")
                .monospacedDigit()
        }
        .padding(.vertical, 6)
    }
}

private struct RoamingView: View {
    let balance: Balance
    let account: Account

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let left = balance.leftFupData {
                let limit = balance.maxFupData.flatMap { $0 > 0 ? $0 : nil }
                HStack(spacing: 14) {
                    if let limit {
                        Gauge(value: min(max(left / limit, 0), 1)) {
                            Text("EU roaming remaining")
                        } currentValueLabel: {
                            Text(min(max(left / limit, 0), 1), format: .percent.precision(.fractionLength(0)))
                        }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(Color.accentColor)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("EU roaming").font(.callout).foregroundStyle(.secondary)
                        Text("\(dataSize(left)) left").font(.title2.weight(.semibold))
                        if let limit {
                            Text("of \(dataSize(limit))").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.bottom, 2)
                Card {
                    if let used = balance.usedFupData {
                        LabeledContent("Used", value: dataSize(used))
                    }
                    if let budget = balance.dailyBudget(left) {
                        LabeledContent("Daily budget", value: dataSize(budget))
                    }
                    if let days = balance.daysLeft {
                        LabeledContent("Days left", value: days.formatted())
                    }
                }
            } else {
                Text("EU roaming allowance unavailable.").foregroundStyle(.secondary)
            }

            if let report = account.report {
                let roaming = report.entries.filter { $0.event.roaming == true }
                let records = roaming.filter { $0.event.kilobytes != nil }
                let grouped = Dictionary(grouping: records) {
                    Calendar.current.startOfDay(for: $0.date ?? .now)
                }
                let days = grouped.map { date, entries in
                    UsageHistory.Day(id: date, amount: entries.compactMap { $0.event.kilobytes }.reduce(0, +))
                }.sorted { $0.id < $1.id }
                SectionHeader("Roaming activity")
                Card {
                    if roaming.isEmpty {
                        Text("No roaming in the past month.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        MonthlyGraph(days: days, entries: roaming)
                    }
                }
            } else if account.loadingHistory {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity)
            } else {
                Text("Roaming history unavailable.").foregroundStyle(.secondary)
            }
        }
        .labeledContentStyle(PanelRow())
        .monospacedDigit()
    }
}

private struct MonthlyGraph: View {
    let days: [UsageHistory.Day]
    let entries: [UsageReport.Entry]
    @State private var selection: Date?
    @State private var hover: Date?

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let start = calendar.date(byAdding: .month, value: -1, to: end) ?? today
        let counts = days.isEmpty
        let points = counts ? eventCounts : days
        let visible = points.filter { $0.id >= start && $0.id < end }
        let selected = (hover ?? selection).map { calendar.startOfDay(for: $0) }
        let total = visible.filter { selected == nil || $0.id == selected }.map(\.amount).reduce(0, +)
        let divisor = (visible.map(\.amount).max() ?? 0) >= 1_048_576 ? 1_048_576.0 : 1024.0
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Group {
                        if let selected {
                            Text(selected, format: .dateTime.weekday(.wide).day().month(.wide))
                        } else {
                            Text("Past month")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    // Without a selection, show the range; with one, the change from the day before.
                    Group {
                        if let selected, let prior = calendar.date(byAdding: .day, value: -1, to: selected),
                           let previous = visible.first(where: { $0.id == prior }),
                           visible.contains(where: { $0.id == selected }) {
                            let difference = total - previous.amount
                            let amount = counts ? Int(abs(difference)).formatted() : dataSize(abs(difference))
                            Text("\(difference >= 0 ? "+" : "−")\(amount) vs previous day")
                        } else if selected != nil {
                            Text("No usage the day before")
                        } else {
                            Text("\(start.formatted(.dateTime.day().month())) – \(today.formatted(.dateTime.day().month()))")
                        }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Group {
                    if counts {
                        Text("\(Int(total)) events")
                    } else {
                        Text(dataSize(total))
                    }
                }
                .font(.title3.weight(.semibold))
            }
            .monospacedDigit()
            Chart(visible) { day in
                BarMark(
                    x: .value("Day", day.id, unit: .day),
                    y: .value("Usage", counts ? day.amount : day.amount / divisor)
                )
                .foregroundStyle(Color.accentColor)
                .opacity(selected == nil || selected == day.id ? 1 : 0.35)
                .cornerRadius(2)
                .accessibilityValue(counts ? Int(day.amount).formatted() : dataSize(day.amount))
            }
            .chartXScale(domain: start...end)
            .inspectDates($hover, selection: $selection)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 7)) {
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated), collisionResolution: .greedy)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .frame(height: 120)
            .padding(.top, 4)
            HStack {
                if counts {
                    Text("Events per day")
                } else {
                    Text(divisor == 1024 ? "MB per day" : "GB per day")
                }
                Spacer()
                if selection != nil {
                    Button("Show month") { selection = nil }.buttonStyle(.link)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var eventCounts: [UsageHistory.Day] {
        let dates = entries.compactMap(\.date)
        return Dictionary(grouping: dates, by: { Calendar.current.startOfDay(for: $0) })
            .map { UsageHistory.Day(id: $0.key, amount: Double($0.value.count)) }
            .sorted { $0.id < $1.id }
    }
}

struct Preferences: View {
    @Bindable var account: Account
    @AppStorage("menuDisplay") private var display = MenuDisplay.smart
    @AppStorage("balanceAlerts") private var alerts = false
    @AppStorage(BalanceAlerts.thresholdKey) private var threshold = 10
    @AppStorage(BalanceAlerts.budgetKey) private var budgetAlerts = true
    @State private var launch = SMAppService.mainApp.status == .enabled
    @State private var notice: LocalizedStringResource?
    @State private var pending = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Automatic updates", isOn: Binding(
                get: { My48Shortcuts.updates.updater.automaticallyChecksForUpdates },
                set: { enabled in
                    My48Shortcuts.updates.updater.automaticallyChecksForUpdates = enabled
                    My48Shortcuts.updates.updater.automaticallyDownloadsUpdates = enabled
                }
            ))
            Button("Check for Updates…") {
                My48Shortcuts.updates.checkForUpdates(nil)
            }
            Divider()
            LabeledContent("Open My48", value: My48Shortcuts.events.registered.contains(1) ? "⌥⌘4" : String(localized: "Unavailable"))
            LabeledContent("Refresh balance", value: My48Shortcuts.events.registered.contains(2) ? "⌃⌥⌘4" : String(localized: "Unavailable"))
            Divider()
            Picker("Menu bar", selection: $display) {
                Text("Smart (home or roaming)").tag(MenuDisplay.smart)
                Text("Data remaining").tag(MenuDisplay.remaining)
                Text("Percentage").tag(MenuDisplay.percentage)
                Text("Days left").tag(MenuDisplay.days)
                Text("Icon only").tag(MenuDisplay.icon)
            }
            Picker("Balance refresh", selection: $account.refreshMode) {
                Text("Adaptive").tag(BalanceRefresh.adaptive)
                Text("Every minute").tag(BalanceRefresh.minute)
                Text("Every 5 minutes").tag(BalanceRefresh.five)
                Text("Every 10 minutes").tag(BalanceRefresh.ten)
                Text("Every 15 minutes").tag(BalanceRefresh.fifteen)
                Text("Every 30 minutes").tag(BalanceRefresh.thirty)
                Text("Every hour").tag(BalanceRefresh.hourly)
                Text("Manual only").tag(BalanceRefresh.manual)
            }
            if account.refreshMode == .adaptive {
                Text("Every minute while open. In the background, every 5 minutes if data usage changes or 10% or less remains, otherwise every 30 minutes.")
                    .font(.caption).foregroundStyle(.secondary)
            } else if account.refreshMode == .manual {
                Text("Use the refresh arrow or ask Siri for a reading. Alerts are checked when the balance updates.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle("Launch at login", isOn: Binding(get: { launch }, set: { enabled in
                notice = nil
                do {
                    if enabled {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    notice = "Check Login Items in System Settings."
                }
                launch = SMAppService.mainApp.status == .enabled
                if SMAppService.mainApp.status == .requiresApproval {
                    notice = "Approve My48 in Login Items in System Settings."
                }
            }))
            Toggle("Balance alerts", isOn: Binding(get: { alerts }, set: { enabled in
                notice = nil
                guard enabled else {
                    alerts = false
                    return
                }
                pending = true
                Task {
                    defer { pending = false }
                    alerts = (try? await UNUserNotificationCenter.current()
                        .requestAuthorization(options: [.alert, .sound])) == true
                    if alerts {
                        await account.checkAlerts()
                    } else {
                        notice = "Allow My48 notifications in System Settings."
                    }
                }
            }))
            .disabled(pending)
            Picker("Low data alert", selection: $threshold) {
                ForEach(BalanceAlerts.thresholds, id: \.self) { level in
                    Text("\(level)% remaining").tag(level)
                }
            }
            .disabled(!alerts)
            Toggle("Daily budget alert", isOn: $budgetAlerts)
                .disabled(!alerts)
            Text("Get alerts when data drops to \(threshold)%, when today’s usage passes your daily budget, and within two days of renewal or expiry.")
                .font(.caption).foregroundStyle(.secondary)
            if let notice { Text(notice).font(.caption) }
        }
        .toggleStyle(.switch)
        .padding()
        .frame(width: 380)
        .onChange(of: threshold) {
            // A new level may already be crossed; check now instead of waiting for a refresh.
            if alerts { Task { await account.checkAlerts() } }
        }
        .onChange(of: budgetAlerts) {
            if alerts && budgetAlerts { Task { await account.checkAlerts() } }
        }
    }
}

extension View {
    func inspectDates(_ hover: Binding<Date?>, selection: Binding<Date?>) -> some View {
        chartOverlay { proxy in
            GeometryReader { geometry in
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { point in
                        guard let frame = proxy.plotFrame, geometry[frame].contains(point) else { return }
                        selection.wrappedValue = proxy.value(atX: point.x - geometry[frame].minX, as: Date.self)
                    }
                    .gesture(DragGesture(minimumDistance: 3).onChanged { drag in
                        guard let frame = proxy.plotFrame, geometry[frame].contains(drag.location) else { return }
                        selection.wrappedValue = proxy.value(atX: drag.location.x - geometry[frame].minX, as: Date.self)
                    })
                    .onContinuousHover { phase in
                        guard case .active(let point) = phase, let frame = proxy.plotFrame,
                              geometry[frame].contains(point) else {
                            hover.wrappedValue = nil
                            return
                        }
                        hover.wrappedValue = proxy.value(atX: point.x - geometry[frame].minX, as: Date.self)
                    }

            }
        }
    }
}
