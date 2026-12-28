<p align="center">
  <img src="48.ie/Assets.xcassets/AppIcon.appiconset/icon-128@2x.png" width="128" height="128" alt="My48 app icon">
</p>

# My48 for macOS

See how much mobile data you have left, plan your daily usage and check your EU roaming allowance from your Mac’s menu bar. My48 is an independent app for 48.ie customers, unaffiliated with 48.ie.

## Can I install it?

**There’s no ready-to-install app yet.** The [latest release](https://github.com/miercolesv/48.ie-Mac/releases/latest) contains source code and an update information file. Neither is an installer.

My48 runs on **macOS 14 Sonoma or later**, on both **Intel and Apple Silicon**. To check your Mac, open the Apple menu in the top-left corner and choose **About This Mac**.

[Follow new releases](https://github.com/miercolesv/48.ie-Mac/releases) to see when a downloadable app becomes available. If you have Xcode and an authorized client key, see the [build guide](docs/BUILDING.md).

## Local signing for the withdrawn 1.0.2 DMG

If you already downloaded 1.0.2 and the crash report says Sparkle and My48 have different Team IDs, quit My48 and back up `/Applications/My48.app`. Only sign a copy you trust. This requires an **Apple Development** certificate and its private key in your Keychain.

Run `security find-identity -v -p codesigning` in Terminal. Replace the placeholder below with the 40-character hash beside your Apple Development identity. Sign Sparkle first, then My48 with the same identity.

```sh
app="/Applications/My48.app"
identity="PASTE_YOUR_SIGNING_IDENTITY_HASH_HERE"
codesign --force --sign "$identity" --preserve-metadata=identifier,entitlements,flags "$app/Contents/Frameworks/Sparkle.framework" &&
codesign --force --sign "$identity" --preserve-metadata=identifier,entitlements,flags "$app" &&
codesign --verify --deep --strict --verbose "$app" &&
open "$app"
```

This fixes the Sparkle signing mismatch locally. Gatekeeper may still block an unnotarized download. Local signing does not notarize the app or change Gatekeeper settings.

## First time using My48?

1. Open My48 and look for **48** in the menu bar at the top of the screen. The app doesn’t appear in the Dock.
2. Click **48**, sign in with your 48.ie email and password, and enter the verification code sent to your email if asked.
3. Your remaining data replaces **48** in the menu bar. Click it whenever you want to see your full balance.
4. Click the **gear** to open Settings. Turn on **Launch at login** if you want My48 to start when you sign in to your Mac.

Choose **Settings → Balance refresh** to control how often My48 checks your plan. **Adaptive** checks every minute while the dashboard is open. In the background it checks every 5 minutes if your data balance changed at the last check or 10% or less remains, and every 30 minutes otherwise.

You can also choose a fixed interval from one minute to one hour, or **Manual only**. Click the **refresh arrow** for a new reading at any time. Alerts depend on balance checks, and failed requests slow down automatic retries. If you’re offline, check the timestamp for the last successful reading.

## Take a look

These screenshots use sample data. Click any image to enlarge it.

| Overview | Usage |
|:---:|:---:|
| [<img src="docs/screenshots/overview.png" width="360" alt="Remaining data, daily budget and plan expiry in dark mode">](docs/screenshots/overview.png) | [<img src="docs/screenshots/usage.png" width="360" alt="Daily data usage chart and recent mobile data sessions in light mode">](docs/screenshots/usage.png) |

| Roaming | Payments |
|:---:|:---:|
| [<img src="docs/screenshots/roaming.png" width="360" alt="EU roaming allowance, daily budget and activity chart in light mode">](docs/screenshots/roaming.png) | [<img src="docs/screenshots/payments.png" width="360" alt="Monthly spending chart and invoice selection in dark mode">](docs/screenshots/payments.png) |

## Everyday tasks

### Make your data last until renewal

Open **Overview** to see your plan, credit, minutes, texts and expiry date. The **daily budget** divides your remaining data by the days left. With 30 GB and 10 days left, for example, you can use about 3 GB a day. The forecast estimates how much you’ll have left if you keep using data at your recent pace.

Turn on **Settings → Balance alerts** for a reminder at 10% data remaining and another within two days of renewal or expiry.

### Find out when you used the most data

Open **Usage** to see the past month of data, calls and texts. Move the pointer across the chart or click a bar to see that day’s total. When 48.ie doesn’t specify the units, the chart may count activity records instead of showing gigabytes.

### Check your allowance while travelling

Open **Roaming** for your remaining EU data and daily roaming budget. By default, **Smart** mode shows your EU balance if the latest roaming report is less than 24 hours old and says you’re abroad. Reports can arrive late, so check the Roaming tab directly when you arrive.

Prefer a different display? In **Settings → Menu bar**, choose remaining data, percentage, days left or just the icon.

### Review spending and save invoices

Open **Payments** and choose **Monthly** or **Yearly**. The chart estimates spending from listed prices for successful purchases and excludes credit top-ups. Check your invoices for the exact amounts charged.

- **One invoice** — Click the document icon beside a payment, then press **⌘S** to save the PDF.
- **Several invoices** — Click **Select invoices**, tick the payments, choose **Preview PDF** and press **⌘S** to save them together.

### Switch between accounts

Click the **person icon** and choose **Add account** or select a saved account. Only the selected account refreshes, sends alerts and answers Siri. Signing out removes that account from My48 and switches to the next saved one.

## Keyboard shortcuts

⌘ means Command, ⌥ means Option and ⌃ means Control.

| Action | Keys | Where it works |
|---|---|---|
| Open My48 | ⌥⌘4 | Anywhere while My48 is running |
| Refresh balance | ⌃⌥⌘4 | Anywhere while running and signed in |
| Refresh | ⌘R | Dashboard |
| Open Settings | ⌘, | Dashboard |
| Save PDF | ⌘S | Invoice preview |
| Quit | ⌘Q | My48 |

You can also ask Siri **“Check my data with My48”** or run **Check Data Balance** in Apple Shortcuts. The answer includes the time of the balance reading.

## Help and privacy

**What does “Unknown Device or Application” mean?**

48.ie didn’t recognize the app or device. If you see error `1003`, check with whoever built your copy. Changing your account password won’t fix a missing app key.

**Why hasn’t my balance changed?**

Check your internet connection, click the refresh arrow and look at the update time. Usage records can take time to appear. If the problem continues, compare the balance with your 48.ie account.

**Will My48 update itself?**

You can check for updates in Settings. The current release provides source code only, so My48 can tell you about it but can’t install it for you.

**What happens to my data?**

My48 stores your sign-in session and last balance in your Mac’s Keychain. Daily usage summaries stay on your Mac. Signing out clears that account’s saved session, balance and local history. PDFs you saved remain on disk. Smart mode uses reports from 48.ie and doesn’t request your location.

**Still stuck?** [Report a problem on GitHub](https://github.com/miercolesv/48.ie-Mac/issues). Include your macOS version and what you clicked. Reports are public, so remove personal details, passwords, codes and invoices before posting.
