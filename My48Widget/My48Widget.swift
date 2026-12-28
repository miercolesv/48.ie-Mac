import WidgetKit
import SwiftUI

/// Mirror of `BalanceSnapshot` in 48.ie/WidgetSync.swift. The app writes it to the shared
/// app group after each balance update; keep both definitions in step.
struct BalanceSnapshot: Codable {
    var remaining: String
    var fraction: Double?
    var daysLeft: Int?
    var roaming: String?
    var credit: String?
    var plan: String?
    var vault: String?
    var updated: Date

    static let group = "X7U7K5NNN3.com.miercolesvpersonalteam.48ie"

    static func load() -> Self? {
        guard let data = UserDefaults(suiteName: group)?.data(forKey: "balanceSnapshot") else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    static let sample = BalanceSnapshot(
        remaining: "18.4 GB", fraction: 0.62, daysLeft: 12, roaming: "9.2 GB",
        credit: "€4.50", plan: "48 Unlimited Calls", vault: nil, updated: .now.addingTimeInterval(-600))
}

struct BalanceEntry: TimelineEntry {
    let date: Date
    let snapshot: BalanceSnapshot?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> BalanceEntry {
        BalanceEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (BalanceEntry) -> Void) {
        // The widget gallery shows sample data until the app has published a real balance.
        completion(BalanceEntry(date: .now, snapshot: BalanceSnapshot.load() ?? (context.isPreview ? .sample : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BalanceEntry>) -> Void) {
        // The app reloads the widget when the balance changes. The hourly fallback keeps
        // the entry fresh if the app isn't running.
        let entry = BalanceEntry(date: .now, snapshot: BalanceSnapshot.load())
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(3600))))
    }
}

private let lime = Color(red: 0.78, green: 0.96, blue: 0.29)

private struct BalanceGauge: View {
    let snapshot: BalanceSnapshot

    var body: some View {
        if let fraction = snapshot.fraction {
            Gauge(value: fraction) {
                Text("Data remaining")
            } currentValueLabel: {
                Text(fraction, format: .percent.precision(.fractionLength(0)))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(fraction <= 0.1 ? .orange : lime)
        } else {
            // Unlimited plans have no fraction to show.
            Image(systemName: "infinity.circle.fill")
                .font(.system(size: 40))
                .foregroundStyle(lime)
        }
    }
}

private struct SmallView: View {
    let snapshot: BalanceSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            BalanceGauge(snapshot: snapshot)
            Spacer(minLength: 0)
            Text(snapshot.remaining)
                .font(.title3.weight(.semibold))
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            if let days = snapshot.daysLeft {
                Text("\(days) days left").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MediumView: View {
    let snapshot: BalanceSnapshot

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                BalanceGauge(snapshot: snapshot)
                Spacer(minLength: 0)
                Text(snapshot.remaining)
                    .font(.title2.weight(.semibold))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text("Data left").font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 5) {
                if let plan = snapshot.plan {
                    Text(plan).font(.caption.weight(.medium)).lineLimit(1)
                }
                if let days = snapshot.daysLeft {
                    row("Days left", days.formatted())
                }
                if let roaming = snapshot.roaming {
                    row("EU roaming", roaming)
                }
                if let credit = snapshot.credit {
                    row("Credit", credit)
                }
                if let vault = snapshot.vault {
                    row("Vault", vault)
                }
                Spacer(minLength: 0)
                Text("Updated \(snapshot.updated, style: .relative) ago")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func row(_ title: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.medium)
        }
        .font(.caption)
    }
}

struct My48WidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: Provider.Entry

    var body: some View {
        if let snapshot = entry.snapshot {
            Group {
                if family == .systemSmall {
                    SmallView(snapshot: snapshot)
                } else {
                    MediumView(snapshot: snapshot)
                }
            }
            .monospacedDigit()
        } else {
            VStack(spacing: 6) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.title2).foregroundStyle(lime)
                Text("Open My48 to sign in").font(.caption).multilineTextAlignment(.center)
            }
        }
    }
}

struct My48Widget: Widget {
    let kind: String = "My48Widget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            My48WidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Balance")
        .description("Your 48 data balance at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemSmall) {
    My48Widget()
} timeline: {
    BalanceEntry(date: .now, snapshot: .sample)
    BalanceEntry(date: .now, snapshot: nil)
}

#Preview(as: .systemMedium) {
    My48Widget()
} timeline: {
    BalanceEntry(date: .now, snapshot: .sample)
}
