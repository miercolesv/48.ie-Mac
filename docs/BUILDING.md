# Building My48 for macOS

[Back to the user guide](../README.md)

## Build and sign in

### Before you start

- **Mac** — The app targets macOS 14.0 or later and builds for both Intel and Apple Silicon. You may need a newer Mac or macOS version to run Xcode.
- **Xcode** — Use a version that can open the project’s `project.xcproj` format.
- **Client key** — If you don’t have an authorized key, you can build the project, but you won’t be able to sign in.

### First launch

1. Open the [latest GitHub release](https://github.com/miercolesv/48.ie-Mac/releases/latest). Under **Assets**, download **Source code (zip)** and unzip it.
2. Open **`48.ie.xcodeproj`** in Xcode. Select the **48.ie** scheme and **My Mac** as the destination.
3. Select the **48.ie** target, open **Signing & Capabilities** and choose your own team. If Xcode reports that the bundle identifier is unavailable, choose a unique one.
4. Choose **Product → Scheme → Edit Scheme → Run → Arguments**. Under **Environment Variables**, add `MY48_APP_KEY`, paste your authorized client key as the value and make sure the checkbox is selected. Keep the scheme private.
5. Press **⌘R** to build and run. Look for **48** in the menu bar at the top of your screen. My48 has no Dock icon.
6. Click **48**, enter your 48.ie email and password, and enter the verification code sent to your email if prompted.

## Launching outside Xcode

For private builds, supply `static var clientID: String` in an extension of `LocalConfiguration` in the Git-ignored file `48.ie/LocalConfiguration.swift`. The environment variable takes precedence. Anyone with a compiled app can recover embedded identifiers. Never commit your key or distribute a personal build.
