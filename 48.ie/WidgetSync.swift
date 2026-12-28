import Foundation
import WidgetKit

/// The latest balance, preformatted for the widget, stored in the shared app group.
/// Keep the fields in step with `BalanceSnapshot` in My48Widget/My48Widget.swift.
struct BalanceSnapshot: Codable, Equatable {
    var remaining: String
    var fraction: Double?
    var daysLeft: Int?
    var roaming: String?
    var credit: String?
    var plan: String?
    var vault: String?
    // EU roaming details for the Roaming widget. Optional so older saved snapshots still decode.
    var roamingFraction: Double? = nil
    var roamingMax: String? = nil
    var roamingUsed: String? = nil
    var roamingBudget: String? = nil
    var abroad: Bool? = nil
    var updated: Date
}

enum WidgetSync {
    // Team-prefixed groups work on macOS without a provisioning profile.
    static let group = "X7U7K5NNN3.com.miercolesvpersonalteam.48ie"
    static let key = "balanceSnapshot"
    private static let reloadKey = "widgetReloaded"

    /// Writes the balance for the widget, or clears it when signed out, then reloads widgets.
    static func publish(_ balance: Balance?, vault: Double?, abroad: Bool, updated: Date?) {
        guard let defaults = UserDefaults(suiteName: group) else { return }
        if let balance, let updated {
            let snapshot = BalanceSnapshot(
                remaining: balance.remainingLabel,
                fraction: balance.fraction,
                daysLeft: balance.daysLeft,
                roaming: balance.leftFupData.map { dataSize($0) },
                credit: balance.main.map { ($0 / 100).formatted(.currency(code: "EUR")) },
                plan: balance.currentMembership,
                vault: vault.map { dataSize($0) },
                roamingFraction: balance.roamingFraction,
                roamingMax: balance.maxFupData.flatMap { $0 > 0 ? dataSize($0) : nil },
                roamingUsed: balance.usedFupData.map { dataSize($0) },
                roamingBudget: balance.dailyBudget(balance.leftFupData).map { dataSize($0) },
                abroad: abroad,
                updated: updated
            )
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            let previous = defaults.data(forKey: key)
                .flatMap { try? JSONDecoder().decode(BalanceSnapshot.self, from: $0) }
            defaults.set(data, forKey: key)
            // Widget reloads are budgeted. Reload when the numbers change, or every
            // 30 minutes so the "Updated" time doesn't drift too far.
            if var previous, let reloaded = defaults.object(forKey: reloadKey) as? Date {
                previous.updated = updated
                guard previous != snapshot || updated.timeIntervalSince(reloaded) >= 30 * 60 else { return }
            }
            defaults.set(updated, forKey: reloadKey)
        } else {
            guard defaults.data(forKey: key) != nil else { return }
            defaults.removeObject(forKey: key)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
