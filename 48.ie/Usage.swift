import Foundation
import UserNotifications

struct UsageHistory: Codable {
    struct Day: Codable, Identifiable {
        let id: Date
        var amount: Double
    }

    private(set) var days: [Day] = []
    private var start: Date?
    private var last: Date?
    private var previous: Double?
    private var cycle: String?
    private var total = 0.0
    var lowSent = false
    var expirySent = false
    // Percentage of the last low-data alert. Older saves only have `lowSent`, which meant 10%.
    var lowSentThreshold: Int?
    // Start of the day the last daily-budget alert was sent, so it fires at most once a day.
    var budgetSentDay: Date?

    /// Data used on the given day, as observed between balance refreshes.
    func usage(on date: Date) -> Double {
        let day = Calendar.current.startOfDay(for: date)
        return days.last { $0.id == day }?.amount ?? 0
    }

    private static func key(_ profile: String) -> String {
        profile == "legacy" ? "usageHistory" : "usageHistory." + profile
    }

    static func clear(for profile: String) {
        UserDefaults.standard.removeObject(forKey: key(profile))
    }

    static func load(for profile: String) -> Self {
        guard let data = UserDefaults.standard.data(forKey: Self.key(profile)),
              let saved = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return saved
    }

    func save(for profile: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key(profile))
    }

    mutating func record(used: Double?, expiry: String?, at date: Date) {
        if let expiry, let cycle, expiry != cycle {
            self = Self()
        }
        cycle = expiry ?? cycle
        guard let used, used >= 0 else { return }
        if let previous, used < previous {
            self = Self()
            cycle = expiry
        }
        let day = Calendar.current.startOfDay(for: date)
        // Attribute changes to the day they were observed, including after sleep.
        let delta = used - (previous ?? used)
        if let index = days.indices.last, days[index].id == day {
            days[index].amount += delta
        } else {
            days.append(Day(id: day, amount: delta))
            days = Array(days.suffix(31))
        }
        total += delta
        start = start ?? date
        last = date
        previous = used
    }

    func projectedRemaining(left: Double, daysLeft: Int) -> Double? {
        guard let start, let last, daysLeft >= 0 else { return nil }
        let elapsed = last.timeIntervalSince(start) / 86400
        guard elapsed >= 1 else { return nil }
        return left - total / elapsed * Double(daysLeft)
    }
}

extension Balance {
    var expiry: Date? {
        guard let expiryDate else { return nil }
        return (try? Date(expiryDate, strategy: .iso8601.time(includingFractionalSeconds: true)))
            ?? (try? Date(expiryDate, strategy: .iso8601))
    }

    var fraction: Double? {
        guard isUnlimited != true, let leftData, let maxData, maxData > 0 else { return nil }
        return min(max(leftData / maxData, 0), 1)
    }

    var roamingFraction: Double? {
        guard let leftFupData, let maxFupData, maxFupData > 0 else { return nil }
        return min(max(leftFupData / maxFupData, 0), 1)
    }

    var remainingLabel: String {
        isUnlimited == true ? String(localized: "Unlimited") : dataSize(leftData)
    }
}

func dataSize(_ kilobytes: Double?) -> String {
    guard let kilobytes else { return "—" }
    let mb = kilobytes / 1024
    let amount = mb >= 1024 ? mb / 1024 : mb
    let formatted = amount.formatted(.number.precision(.fractionLength(0...2)))
    return mb >= 1024 ? String(localized: "\(formatted) GB") : String(localized: "\(formatted) MB")
}

enum BalanceAlerts {
    static let thresholdKey = "lowDataThreshold"
    static let budgetKey = "budgetAlerts"
    static let thresholds = [25, 20, 10, 5]

    /// Low-data alert level in percent. Defaults to 10%, the original fixed level.
    static var threshold: Int {
        let saved = UserDefaults.standard.integer(forKey: thresholdKey)
        return thresholds.contains(saved) ? saved : 10
    }

    /// Daily-budget alerts are on by default while balance alerts are enabled.
    static var budgetEnabled: Bool {
        UserDefaults.standard.object(forKey: budgetKey) as? Bool ?? true
    }

    static func send(_ body: String, id: String) async throws {
        let content = UNMutableNotificationContent()
        content.title = "My48"
        content.body = body
        content.sound = .default
        try await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: id, content: content, trigger: nil)
        )
    }
}


struct UsageReport: Decodable {
    struct Page: Decodable {
        let list: [Event]
    }

    struct Event: Decodable {
        let eventTime: String?
        let callTypeDescription: String?
        let volume: String?
        var roaming: Bool? = nil

        var date: Date? {
            guard let eventTime else { return nil }
            if let date = try? Date(eventTime, strategy: .iso8601.time(includingFractionalSeconds: true)) {
                return date
            }
            if let date = try? Date(eventTime, strategy: .iso8601) { return date }
            // Payment history sends "17.12.26" (day.month.two-digit year), optionally with a time.
            // Match that shape explicitly: the formats below would otherwise read it as the year 17.
            var formats = ["yyyy-MM-dd HH:mm:ss", "dd/MM/yyyy HH:mm:ss", "dd/MM/yyyy HH:mm", "yyyy-MM-dd"]
            if eventTime.wholeMatch(of: #/\d{2}\.\d{2}\.\d{2}( \d{2}:\d{2}(:\d{2})?)?/#) != nil {
                formats = ["dd.MM.yy HH:mm:ss", "dd.MM.yy HH:mm", "dd.MM.yy"]
            }
            for format in formats {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_IE")
                formatter.timeZone = TimeZone(identifier: "Europe/Dublin")
                formatter.dateFormat = format
                // Two-digit years resolve to 2000–2099.
                formatter.twoDigitStartDate = Date(timeIntervalSince1970: 946_684_800)
                // Reject implausible results instead of showing dates from antiquity.
                if let date = formatter.date(from: eventTime),
                   Calendar(identifier: .gregorian).component(.year, from: date) >= 2000 {
                    return date
                }
            }
            return nil
        }

        var kilobytes: Double? {
            guard callTypeDescription?.uppercased() == "DATA", let volume else { return nil }
            let value = volume.uppercased().filter { !$0.isWhitespace }
            let number = value.prefix { $0.isNumber || $0 == "." }
            guard let amount = Double(number), amount.isFinite else { return nil }
            switch value.dropFirst(number.count) {
            case "GB", "GIB": return amount * 1_048_576
            case "MB", "MIB": return amount * 1024
            case "KB", "KIB": return amount
            case "B", "BYTES": return amount / 1024
            default: return nil
            }
        }
    }

    let navigationResult: Page
    let totalElements: Int?

    struct Entry: Identifiable {
        let id: Int
        let date: Date?
        let event: Event
    }

    struct Summary {
        let entries: [Entry]
        let days: [UsageHistory.Day]
        let incomplete: Bool

        func hasRecentRoaming(now: Date = .now) -> Bool {
            guard let latest = entries.first(where: { $0.event.roaming != nil }),
                  let date = latest.date, (0..<86400).contains(now.timeIntervalSince(date)) else { return false }
            return latest.event.roaming == true
        }

        func projectedRemaining(left: Double, daysLeft: Int, now: Date = .now) -> Double? {
            guard !incomplete, daysLeft >= 0 else { return nil }
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: now)
            // Exclude today and the oldest returned day, which may be partial.
            guard let first = entries.compactMap(\.date).min(),
                  let earliest = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: first)),
                  let week = calendar.date(byAdding: .day, value: -7, to: today) else { return nil }
            let from = max(earliest, week)
            guard let count = calendar.dateComponents([.day], from: from, to: today).day, count > 0 else { return nil }
            let used = days.filter { $0.id >= from && $0.id < today }.map(\.amount).reduce(0, +)
            guard used > 0 else { return nil }
            return left - used / Double(count) * Double(daysLeft)
        }

        init(_ report: UsageReport, now: Date = .now) {
            let calendar = Calendar.current
            let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
            let cutoff = calendar.date(byAdding: .month, value: -1, to: end) ?? now
            let events = report.navigationResult.list
            entries = events.enumerated().compactMap { index, event -> Entry? in
                guard let date = event.date, date >= cutoff, date <= now else { return nil }
                return Entry(id: index, date: date, event: event)
            }.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            var totals: [Date: Double] = [:]
            var partial = (report.totalElements ?? events.count) > events.count
            for entry in entries where entry.event.callTypeDescription?.uppercased() == "DATA" {
                guard let date = entry.date, let amount = entry.event.kilobytes else {
                    partial = true
                    continue
                }
                totals[Calendar.current.startOfDay(for: date), default: 0] += amount
            }
            days = totals.keys.sorted().map { UsageHistory.Day(id: $0, amount: totals[$0, default: 0]) }
            incomplete = partial
        }
    }
}
