import SwiftUI

enum MenuDisplay: String {
    case smart, remaining, percentage, days, icon
}

// SceneBuilder cannot branch on availability, so select the window policy at launch.
@main
enum My48Launcher {
    @MainActor static func main() {
        if #available(macOS 15, *) {
            MyApp<OnDemandWindows>.main()
        } else {
            MyApp<My48Windows>.main()
        }
    }
}

private protocol WindowScenes: Scene {
    init()
}

private struct MyApp<Windows: WindowScenes>: App {
    @NSApplicationDelegateAdaptor(My48Shortcuts.self) private var shortcuts
    @State private var account = Account.shared

    @AppStorage("menuDisplay") private var display = MenuDisplay.smart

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

        Windows()
    }
}

@available(macOS 15, *)
private struct OnDemandWindows: WindowScenes {
    var body: some Scene {
        My48Windows()
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
    }
}

private struct My48Windows: WindowScenes {
    @Environment(\.openWindow) private var openWindow
    private let account = Account.shared

    var body: some Scene {
        Window("My48", id: "dashboard") {
            ContentView(account: account)
        }
        .windowResizability(.contentSize)
        .onChange(of: My48Shortcuts.events.open) {
            NSApplication.shared.activate()
            openWindow(id: "dashboard")
        }
        .onChange(of: My48Shortcuts.events.refresh) {
            if account.phase == .dashboard { account.submit() }
        }

        Window("My48 Settings", id: "settings") {
            Preferences(account: account)
        }
        .windowResizability(.contentSize)

        Window("Invoice", id: "invoice") {
            InvoiceView(account: account)
        }
        .defaultSize(width: 640, height: 800)

        Window("48.ie — Sign in", id: "sign-in") {
            ContentView(account: account, inSignInWindow: true)
        }
        .windowResizability(.contentSize)
    }
}
