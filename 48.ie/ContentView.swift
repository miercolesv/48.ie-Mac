import SwiftUI
import Charts
import ServiceManagement
import UserNotifications

struct ContentView: View {
    let account: Account
    @State private var preferences = false
    @State private var showUsage = false
    var inSignInWindow = false
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("My48", systemImage: "antenna.radiowaves.left.and.right")
                    .font(.headline)
                Spacer()
                if account.phase == .dashboard {
                    Button("Preferences", systemImage: "gearshape") { preferences.toggle() }
                        .labelStyle(.iconOnly)
                        .popover(isPresented: $preferences) { Preferences(account: account) }
                }
                if account.busy {
                    ProgressView().controlSize(.small)
                } else if account.phase == .dashboard {
                    Button("Refresh", systemImage: "arrow.clockwise") { account.submit() }
                        .labelStyle(.iconOnly)
                        .help("Refresh balance")
                }
            }
            .buttonStyle(.borderless)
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
                Picker("View", selection: $showUsage) {
                    Text("Overview").tag(false)
                    Text("Usage history").tag(true)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                if showUsage {
                    UsageView(account: account)
                        .frame(height: 324)
                } else {
                    Dashboard(balance: balance, history: account.history)
                }
            }
            if let message = account.message {
                Text(message)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                if account.phase != .login {
                    Button(account.phase == .verification ? "Cancel" : "Sign out") {
                        account.signOut()
                    }
                    .disabled(account.busy)
                }
                Spacer()
                if let updated = account.updated {
                    Text("Updated \(updated, style: .time)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .buttonStyle(.borderless)
        }
        .padding(16)
        .frame(width: 344)
        .onChange(of: account.phase) { showUsage = false }
        .onChange(of: account.updated) { _, updated in
            if inSignInWindow && updated != nil {
                dismissWindow(id: "sign-in")
            }
        }
        .onAppear {
            if account.phase == .dashboard, (account.updated ?? .distantPast).timeIntervalSinceNow < -60 {
                account.submit()
            }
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

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                        Text(plan).foregroundStyle(.secondary)
                    }
                    Text("\(balance.remainingLabel) left")
                        .font(.title2.weight(.semibold))
                    if let used = balance.usedData {
                        Text("\(dataSize(used)) used").font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            Divider()
            VStack(spacing: 8) {
                if let roaming = balance.leftFupData {
                    LabeledContent("EU roaming left", value: dataSize(roaming))
                }
                if let carry = balance.carryoverData, carry > 0 {
                    LabeledContent("Carryover", value: dataSize(carry))
                }
                LabeledContent("Minutes left", value: balance.leftMinutes?.formatted() ?? "—")
                if let mobile = balance.leftMobileMinutes {
                    LabeledContent("Mobile minutes left", value: mobile.formatted())
                }
                LabeledContent("Texts left", value: balance.leftText ?? "—")
                LabeledContent("Credit", value: balance.main.map {
                    ($0 / 100).formatted(.currency(code: "EUR"))
                } ?? "—").bold()
            }


            Divider()
            VStack(spacing: 8) {
                if let days = balance.daysLeft {
                    LabeledContent("Days left", value: days.formatted())
                }
                if let expiry = balance.expiry {
                    LabeledContent("Expires", value: expiry.formatted(date: .abbreviated, time: .omitted))
                } else if let raw = balance.expiryDate {
                    LabeledContent("Expires", value: raw)
                }
                if let renew = balance.recurrenceEnabled {
                    LabeledContent("Auto-renew") { Text(renew ? "On" : "Off") }
                }
            }


            if balance.isUnlimited != true, let left = balance.leftData, let days = balance.daysLeft,
               let estimate = history.projectedRemaining(left: left, daysLeft: days) {
                Group {
                    if estimate < 0 {
                        Text("At this pace, you’ll run out before the plan ends.")
                    } else {
                        Text("Estimated at plan end: \(dataSize(estimate)) left.")
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
    }
}

private struct UsageView: View {
    let account: Account

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if account.historyFailed {
                Text("Couldn’t refresh 48.ie history. Refresh to retry.")
                    .foregroundStyle(.secondary)
            }
            if let report = account.report, !report.entries.isEmpty {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 9) {
                        if !report.days.isEmpty {
                            usageChart(report.days)
                        }
                        if report.incomplete {
                            Text("Only returned records with a known date and data unit count toward daily totals.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(report.entries) { entry in
                            HStack {
                                let type = entry.event.callTypeDescription?.uppercased()
                                Image(systemName: type == "CALL" ? "phone" : type == "TEXT" ? "message" : "arrow.up.arrow.down")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22)
                                VStack(alignment: .leading, spacing: 2) {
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
                                Text(entry.event.volume ?? "—").monospacedDigit()
                            }
                            Divider()
                        }
                    }
                }
            } else if account.report == nil && !account.historyFailed {
                ProgressView("Loading usage…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if account.history.days.count > 1 {
                Text("Recorded on this Mac").foregroundStyle(.secondary)
                usageChart(account.history.days)
                Spacer()
            } else if !account.historyFailed {
                ContentUnavailableView("No usage records", systemImage: "chart.bar")
            } else {
                Spacer()
            }
        }
    }

    private func usageChart(_ days: [UsageHistory.Day]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Daily data (GB)").font(.headline)
            Chart(days) { day in
                BarMark(x: .value("Day", day.id.formatted(.dateTime.day().month(.abbreviated))),
                        y: .value("GB", day.amount / 1_048_576))
                    .cornerRadius(3)
            }
            .frame(height: 105)
        }
    }
}

private struct Preferences: View {
    let account: Account
    @AppStorage("balanceAlerts") private var alerts = false
    @State private var launch = SMAppService.mainApp.status == .enabled
    @State private var notice: LocalizedStringResource?
    @State private var pending = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Preferences").font(.headline)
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
            Text("Get alerts at 10% data remaining and within two days of renewal or expiry. Balances refresh every 15 minutes while My48 runs.")
                .font(.caption).foregroundStyle(.secondary)
            if let notice { Text(notice).font(.caption) }
        }
        .toggleStyle(.switch)
        .padding()
        .frame(width: 270)
    }
}
