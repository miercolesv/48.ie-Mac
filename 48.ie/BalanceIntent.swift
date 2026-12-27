import AppIntents
import Foundation

struct CheckDataBalance: AppIntent {
    static let title: LocalizedStringResource = "Check Data Balance"
    static let description = IntentDescription("Read the latest home and EU data allowances for the active account.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let account = Account.shared
        guard account.phase == .dashboard else {
            return .result(dialog: "Sign in to My48 first.")
        }
        let profile = account.profileID
        if !account.busy && (account.updated ?? .distantPast).timeIntervalSinceNow < -60 {
            account.submit()
        }
        for _ in 0..<40 where account.busy {
            try await Task.sleep(for: .milliseconds(150))
        }
        guard profile == account.profileID, let balance = account.balance, let updated = account.updated else {
            return .result(dialog: "I couldn’t get the balance. Open My48 to check your account.")
        }
        let stamp = updated.formatted(date: .abbreviated, time: .shortened)
        if let roaming = balance.leftFupData {
            return .result(dialog: "As of \(stamp), you have \(balance.remainingLabel) at home and \(dataSize(roaming)) for EU roaming.")
        }
        return .result(dialog: "As of \(stamp), you have \(balance.remainingLabel) left.")
    }
}

struct My48AppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheckDataBalance(),
            phrases: [
                "Check my data with \(.applicationName)",
                "How much data do I have left on \(.applicationName)"
            ],
            shortTitle: "Check Data Balance",
            systemImageName: "antenna.radiowaves.left.and.right"
        )
    }
}
