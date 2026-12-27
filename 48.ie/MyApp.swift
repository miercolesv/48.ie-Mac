import SwiftUI

enum MenuDisplay: String {
    case smart, remaining, percentage, days, icon
}

@main
struct MyApp: App {
    @NSApplicationDelegateAdaptor(My48Shortcuts.self) private var shortcuts
    @Environment(\.openWindow) private var openWindow
    @State private var account = Account.shared

    @AppStorage("menuDisplay") private var display = MenuDisplay.remaining

    var body: some Scene {
        MenuBarExtra {
            ContentView(account: account)
        } label: {
            if let balance = account.balance {
                let symbol = account.cached ? "clock" : "antenna.radiowaves.left.and.right"
                switch display {
                case .smart:
                    if account.isRoaming, let roaming = balance.leftFupData {
                        Label(dataSize(roaming), systemImage: account.cached ? "clock" : "globe.europe.africa")
                            .labelStyle(.titleAndIcon)
                    } else {
                        Label(balance.remainingLabel, systemImage: symbol).labelStyle(.titleAndIcon)
                    }
                case .icon:
                    Image(systemName: symbol).accessibilityLabel("My48")
                case .percentage:
                    Label(balance.fraction?.formatted(.percent) ?? balance.remainingLabel, systemImage: symbol)
                        .labelStyle(.titleAndIcon)
                case .days:
                    if let days = balance.daysLeft {
                        Label("\(days)d", systemImage: symbol).labelStyle(.titleAndIcon)
                    } else {
                        Text(verbatim: "48")
                    }
                case .remaining:
                    Label(balance.remainingLabel, systemImage: symbol).labelStyle(.titleAndIcon)
                }
            } else {
                Text(verbatim: "48")
            }
        }
        .menuBarExtraStyle(.window)

        Settings {
            Preferences(account: account)
        }

        Window("My48", id: "dashboard") {
            ContentView(account: account)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .onChange(of: My48Shortcuts.events.open) {
            NSApplication.shared.activate()
            openWindow(id: "dashboard")
        }
        .onChange(of: My48Shortcuts.events.refresh) {
            if account.phase == .dashboard { account.submit() }
        }

        Window("Invoice", id: "invoice") {
            InvoiceView(account: account)
        }
        .defaultSize(width: 640, height: 800)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Window("48.ie — Sign in", id: "sign-in") {
            ContentView(account: account, inSignInWindow: true)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
