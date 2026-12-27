<p align="center">
  <img src="48.ie/Assets.xcassets/AppIcon.appiconset/icon-128@2x.png" width="128" height="128" alt="My48 app icon">
</p>

# My48 for macOS

Check your 48.ie balance from the Mac menu bar. Choose remaining data, percentage, days left or a compact icon. My48 refreshes every 15 minutes while running and shows the last saved balance when offline.

My48 is an independent SwiftUI app with no affiliation to 48.ie.

## Screenshots

The four tabs below show sample account data in light and dark mode. Select an image to view it at full size.

| Overview | Usage |
|:---:|:---:|
| [<img src="docs/screenshots/overview.png" width="360" alt="Remaining data, daily budget and plan expiry in dark mode">](docs/screenshots/overview.png) | [<img src="docs/screenshots/usage.png" width="360" alt="Daily data usage chart and recent mobile data sessions in light mode">](docs/screenshots/usage.png) |

| Roaming | Payments |
|:---:|:---:|
| [<img src="docs/screenshots/roaming.png" width="360" alt="EU roaming allowance, daily budget and activity chart in light mode">](docs/screenshots/roaming.png) | [<img src="docs/screenshots/payments.png" width="360" alt="Monthly spending chart and invoice selection in dark mode">](docs/screenshots/payments.png) |

## What you can do

- **Overview** — Check your plan, credit, minutes, texts, daily data budget and estimated balance at renewal.
- **Usage** — Select a day on the monthly graph to inspect usage. When volumes lack recognizable units, the graph can show event counts.
- **Roaming** — Check your EU allowance, daily budget and reported roaming activity.
- **Payments** — Compare monthly and yearly spending estimates. Open an invoice or select several, preview the combined PDF and press **⌘S** to save it.
- **Preferences** — Customize the menu bar, launch at login and enable alerts for low data or upcoming renewal.

## Build and run

**macOS 14.0 Sonoma or later · Intel and Apple Silicon.** The current project builds a universal app for both architectures. The original `v1.0-1` source release targets macOS 15.6. For Sonoma or earlier Sequoia versions, [download the current source](https://github.com/miercolesv/48.ie-Mac/archive/refs/heads/main.zip).

Building requires an Xcode version that supports the `project.xcproj` format. The build Mac may need a newer macOS version than the Mac that runs the app. You also need a 48.ie account and an authorized client key.

1. Open `48.ie.xcodeproj` and select the **48.ie** scheme with **My Mac** as the destination.
2. In **Product → Scheme → Edit Scheme → Run → Arguments**, add an enabled environment variable named `MY48_APP_KEY` with your authorized client key.
3. Configure signing for your Mac if Xcode requests it, then press **⌘R**.
4. Click **48** in the menu bar, sign in and complete verification if prompted. The app runs without a Dock icon.

For local launches outside Xcode, you can supply `static var clientID: String` in an extension of `LocalConfiguration` in the Git-ignored file `48.ie/LocalConfiguration.swift`. The environment variable takes precedence. Compiled identifiers can be recovered from the app. Use a clean checkout for distribution.

## Keyboard shortcuts

Use the Accounts menu to add or switch accounts. Only the active account refreshes, sends alerts and answers Siri. Signing out removes that account and returns to the next saved account. Existing sessions without an email appear as **Original account**.

**Smart** is the default menu bar mode. It shows the EU allowance when the latest usage record with a roaming flag is less than 24 hours old and says you are roaming. Otherwise the menu shows domestic data. You can change the display in Preferences. Reporting can lag behind travel. My48 does not request location access.

Ask Siri “Check my data with My48” or use **Check Data Balance** in Shortcuts. The answer includes the time of the reading. Hover, click or drag on a graph to inspect a day or billing period and compare it with the preceding period when available.

### Key combinations

| Action | Shortcut | Availability |
|---|---|---|
| Open My48 | ⌥⌘4 | System-wide while running |
| Refresh balance | ⌃⌥⌘4 | System-wide while signed in |
| Refresh | ⌘R | Dashboard |
| Preferences | ⌘, | Dashboard |
| Save PDF | ⌘S | Invoice preview |
| Quit | ⌘Q | My48 |

Preferences shows whether macOS registered the global shortcuts.

## Updates

Sparkle checks the latest GitHub release for a signed update daily. Preferences includes a manual check and an automatic update switch. The feed requires a published release with an `appcast.xml` asset.

For maintainers, increment the build number, export a Developer ID signed and notarized app without the local key, and run `sh Scripts/prepare-update.sh /path/to/48.ie.app /path/to/Sparkle/bin` on the signing Mac. The script uses the **My48** signing key in Keychain. Upload the generated ZIP and appcast together under the printed GitHub release tag. Keep the signing key private and backed up. Forks should replace the feed URL, download prefix and public key before distributing their own builds.

The vendored framework comes from [Sparkle 2.11.1](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.1). See its [license](Vendor/Sparkle-LICENSE).

## Privacy and limitations

The session and last balance are stored in macOS Keychain. Daily usage summaries are stored in local preferences. Signing out clears both. PDFs you save remain where you saved them.

The usage endpoint may send more than one month of records. My48 filters the response locally for the monthly view. Spending estimates use listed prices for successful purchases and exclude credit top-ups. Check your invoices for actual charges.

The app depends on 48.ie endpoints that may change. If sign-in returns fault `1003`, check the configured client key and whether the service accepts the app and device.
