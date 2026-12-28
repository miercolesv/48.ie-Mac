<p align="center">
  <img src="48.ie/Assets.xcassets/AppIcon.appiconset/icon-128@2x.png" width="128" height="128" alt="My48 app icon">
</p>

# My48 for macOS

See how much mobile data you have left, plan your daily usage and check your EU roaming allowance from your Mac’s menu bar or desktop widgets. My48 is an independent app for 48.ie customers, unaffiliated with 48.ie.

## Install My48

My48 runs on **macOS 14 Sonoma or later**, on both **Intel and Apple Silicon**. To check your Mac, open the Apple menu in the top-left corner and choose **About This Mac**.

1. Open the [latest release](https://github.com/miercolesv/48.ie-Mac/releases/latest) and download the **My48 DMG** under **Assets**.
2. Open the disk image and drag **My48** onto **Applications**.
3. The first time, open **Applications**, **right-click My48** and choose **Open**, then **Open** again. The app isn’t notarized, so a plain double-click is blocked the first time. After that it opens normally.

These builds are for personal use. Please don’t share them outside the people they’re meant for. To build My48 yourself, see the [build guide](docs/BUILDING.md).

## First time using My48?

1. Open My48 and look for **48** in the menu bar at the top of the screen. The app doesn’t appear in the Dock.
2. Click **48**, sign in with your 48.ie email and password, and enter the verification code sent to your email if asked.
3. Your remaining data replaces **48** in the menu bar. Click it whenever you want to see your full balance.
4. Click the **gear** to open Settings. Turn on **Launch at login** if you want My48 to start when you sign in to your Mac.

Choose **Settings → Balance refresh** to control how often My48 checks your plan. **Adaptive** checks every minute while the dashboard is open. In the background it checks every 5 minutes if your data balance changed at the last check or 10% or less remains, and every 30 minutes otherwise.

You can also choose a fixed interval from one minute to one hour, or **Manual only**. Click the **refresh arrow** for a new reading at any time. Alerts depend on balance checks, and failed requests slow down automatic retries. If you’re offline, check the timestamp for the last successful reading.

## Take a look

These screenshots use made-up sample data. Click any image to enlarge it.

| Overview | Usage |
|:---:|:---:|
| [<img src="docs/screenshots/overview.png" width="360" alt="Remaining data, Data Vault, minutes, texts, renewal date, auto-renew switch and an add-on in dark mode">](docs/screenshots/overview.png) | [<img src="docs/screenshots/usage.png" width="360" alt="Past month of daily data usage and recent mobile data sessions in light mode">](docs/screenshots/usage.png) |

| Roaming | Payments |
|:---:|:---:|
| [<img src="docs/screenshots/roaming.png" width="360" alt="EU roaming gauge, daily roaming budget and roaming activity chart in light mode">](docs/screenshots/roaming.png) | [<img src="docs/screenshots/payments.png" width="360" alt="Monthly spending chart and payment list with invoice buttons in dark mode">](docs/screenshots/payments.png) |

| Widgets | Medium widgets |
|:---:|:---:|
| [<img src="docs/screenshots/widgets-small.png" width="360" alt="Small Balance and EU Roaming widgets in dark mode, showing data left and roaming left with an Abroad tag">](docs/screenshots/widgets-small.png) | [<img src="docs/screenshots/widgets-medium.png" width="360" alt="Medium Balance and EU Roaming widgets in light mode, with plan details, roaming allowance and daily budget">](docs/screenshots/widgets-medium.png) |

## Everyday tasks

### Make your data last until renewal

Open **Overview** to see your plan, credit, minutes, texts and renewal date. When 48.ie reports them, you’ll also see your **Data Vault**, any active **add-ons** with their own expiry, and how many of your plan’s minutes and texts are left. The **daily budget** divides your remaining data by the days left. With 30 GB and 10 days left, for example, you can use about 3 GB a day. The forecast estimates how much you’ll have left if you keep using data at your recent pace.

Turn on **Settings → Balance alerts** to get notified:

- When your data drops to a level you choose: 25%, 20%, 10% or 5%
- When today’s usage goes over your daily budget, at most once a day (you can turn this off)
- Within two days of renewal or expiry

### Turn auto-renew on or off

On **Overview**, use the **Auto-renew** switch. My48 asks you to confirm, because it decides whether your plan renews and is charged again. The switch then shows the setting 48.ie saved.

### Keep your balance on the desktop

Right-click the desktop, choose **Edit Widgets** and search for **My48**. Drag a widget onto the desktop or into Notification Center:

- **Balance** — data left and days left. The medium size adds EU roaming, credit, your plan and your Data Vault.
- **EU Roaming** — roaming data left, with an **Abroad** tag when 48.ie's latest usage report says you're travelling. The medium size adds your allowance, what you've used, a daily roaming budget and days left.

Widgets update when My48 refreshes your balance, so keep My48 running.

### Find out when you used the most data

Open **Usage** to see the past month of data, calls and texts. Move the pointer across the chart or click a bar to see that day’s total. When 48.ie doesn’t specify the units, the chart may count activity records instead of showing gigabytes.

### Check your allowance while travelling

Open **Roaming** for your remaining EU data and daily roaming budget. By default, **Smart** mode shows your EU balance if the latest roaming report is less than 24 hours old and says you’re abroad. Reports can arrive late, so check the Roaming tab directly when you arrive.

Prefer a different display? In **Settings → Menu bar**, choose remaining data, percentage, days left or just the icon.

### Review spending and save invoices

Open **Payments** and choose **Monthly** or **Yearly**. The chart estimates spending from listed prices for successful purchases and excludes credit top-ups. Check your invoices for the exact amounts charged.

- **One invoice** — Click the document icon beside a payment, then press **⌘S** to save the PDF.
- **Several invoices** — Click **Select** next to **Payments**, tick the payments, choose **Preview** and press **⌘S** to save them together.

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

Not yet. To update, download the DMG from the [latest release](https://github.com/miercolesv/48.ie-Mac/releases/latest), quit My48 and drag the new copy into **Applications**, replacing the old one. Your accounts and settings are kept.

**What happens to my data?**

My48 stores your sign-in session and last balance in your Mac’s Keychain. Daily usage summaries stay on your Mac. The widget reads a short summary of your balance that My48 saves on your Mac; nothing goes anywhere else. Signing out clears that account’s saved session, balance, local history and widget summary. PDFs you saved remain on disk. Smart mode uses reports from 48.ie and doesn’t request your location.

**Still stuck?** [Report a problem on GitHub](https://github.com/miercolesv/48.ie-Mac/issues). Include your macOS version and what you clicked. Reports are public, so remove personal details, passwords, codes and invoices before posting.
