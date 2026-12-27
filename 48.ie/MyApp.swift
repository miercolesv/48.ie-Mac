import SwiftUI

@main
struct MyApp: App {
    @State private var account = Account()

    var body: some Scene {
        MenuBarExtra {
            ContentView(account: account)
        } label: {
            if let balance = account.balance {
                Label(balance.remainingLabel, systemImage: "antenna.radiowaves.left.and.right")
                    .labelStyle(.titleAndIcon)
            } else {
                Text(verbatim: "48")
            }
        }
        .menuBarExtraStyle(.window)

        Window("48.ie — Sign in", id: "sign-in") {
            ContentView(account: account, inSignInWindow: true)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
