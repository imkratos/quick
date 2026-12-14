# quick

[简体中文](README.md) | English

quick is a native macOS app switcher built with Swift, SwiftUI, and AppKit, featuring the system's Liquid Glass material. Hold the activation key, then press the character assigned to an app to launch or switch to it—spend less time looking through windows and the Dock.

![Apps and shortcuts in the quick configuration window](shots/configuration.png)

## Features

- **Three app list modes**: Dock mode follows the apps in your Dock and can place Finder first. Switcher mode shows running apps and lets you exclude selected apps. Custom mode lets you add, remove, reorder, and assign shortcuts to apps.
- **Fast keyboard switching**: Use `⌥ Option` by default, or choose Command, Control, or Shift. Supports numbers, letters, and left- or right-hand keyboard areas. Keep holding the activation key to switch between multiple apps.
- **Custom profiles**: Save, load, and delete app lists, import and export JSON profiles, or load apps from the Dock or currently running apps.
- **Appearance controls**: Preview Liquid Glass, adjust background transparency, size, and screen position, and show the switcher on the screen with the pointer.
- **Switching behavior**: Adjust the display delay and auto-hide timeout, double-press the activation key to pause or enable quick, and hide the frontmost app when selecting it again.
- **Silent apps**: Hide the switcher in selected apps and optionally disable switching shortcuts there as well.
- **Interface languages**: Choose Simplified Chinese or English in **General → Language**. The interface and menus update immediately, and your choice is saved.
- **Automatic updates**: Turn automatic checks on or off in **General → Software Update**. Manual checks remain available there and in both app menus.
- **Menu bar and launch at login**: Access quick from the menu bar. Launch at login uses macOS login item management and requires system acceptance of the registration.
- **Local usage statistics**: Track total switches and switches per app. Choose **Usage → Clear Usage…** and confirm to reset all counts.

## Requirements and installation

- Apple Silicon Mac (arm64).
- quick 0.1.0 and later require macOS 15 or later. macOS 26 and later use native Liquid Glass. macOS 15 uses native translucency. v0.0.x builds require macOS 27.

Download `quick-X.Y.Z-macos-arm64.dmg` from this repository's **Releases** page. Open it, drag `quick.app` into `Applications`, and launch it from there.

Current builds use ad-hoc signing and do not have an Apple Developer ID signature or Apple notarization. Gatekeeper may restrict the first launch. Once you have confirmed that you trust the source, follow the system prompts in **System Settings → Privacy & Security** to allow the app to open.

Each release also includes a `.sha256` file. Place it in the same directory as the DMG and verify the download:

```bash
shasum -a 256 -c quick-0.0.2-macos-arm64.dmg.sha256
```

## Getting started

1. Launch quick. To use English, select **通用 → 语言 → English**, then choose Dock, Switcher, or Custom mode in **Configuration**.
2. Hold `⌥ Option`, wait for the overlay, and press the character shown below the target app to switch to it.
3. Allow quick in **System Settings → Privacy & Security → Accessibility** to enable full global key interception, direct shortcuts without waiting for the overlay, and window focus restoration. Permission status updates automatically.
4. Adjust the appearance, activation key, silent app list, and custom profiles to suit your workflow.

The overlay displays apps and shortcuts. Escape dismisses it. Arrow keys, Tab and Return pass through. Clicking an icon does not switch apps. Extra modifiers pass through. Option supports direct selection. With Command, Control or Shift, wait for the overlay before the first selection. When the delay is 2.5 or silent shortcuts are enabled in a silent app, assigned characters work directly and may conflict with other shortcuts.

Profile imports are limited to 1 MiB and 512 installed apps with unique paths and nonempty shortcut assignments that do not overlap. Empty shortcuts are allowed. Import asks for confirmation and backs up unsaved lists. Usage counts successful activations and hides.

Without Accessibility permission, you can still hold the activation key to show the overlay and then use registered system hotkeys to select an app. A display delay of `2.5` disables automatic overlay display; an auto-hide timeout of `0` disables automatic hiding.

Use `⌘F` to find apps in Configuration, Silent Mode, or Usage. Press `⌘,` to open Settings.

## Building locally

Xcode 27.2 is recommended, including its macOS SDK and Swift toolchain. The Swift package manifest requires Swift tools 6.2 or later. The pinned Sparkle update framework is fetched through Swift Package Manager.

Run from the project root:

```bash
bash build.sh
open quick.app
```

To create a versioned DMG:

```bash
bash scripts/package-dmg.sh 0.0.2
```

The `dist/` directory contains the arm64 DMG and its SHA-256 checksum file. The DMG includes the app and a shortcut to Applications. The app bundle version comes from the version argument.

## Automated releases with GitHub Actions

The workflow is in [`.github/workflows/release.yml`](.github/workflows/release.yml). After publishing this directory as the root of a GitHub repository, push a tag in `vX.Y.Z` format to trigger a release, for example:

```bash
git tag v0.0.2
git push origin v0.0.2
```

Commit and push the code and workflow before creating the tag. Creating a tag locally does not trigger Actions. Prerelease tags such as `v0.0.2-beta` are currently unsupported.

The workflow uses GitHub's [`xcode-27` Apple Silicon runner](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md) with Xcode 27.2 to:

1. Validate the tag format and run the mechanics, interaction, profile and localization checks.
2. Build the Release app, write the tag version into its bundle, and apply a fresh ad-hoc signature.
3. Create and verify the DMG, then generate its SHA-256 checksum file.
4. Sign the DMG using the Sparkle Ed25519 key and generate `appcast.xml`.
5. Save the Actions build artifacts, create a GitHub Release, and upload the installation package, checksum file, and appcast.

Publishing uses GitHub's automatically provided `GITHUB_TOKEN` and requires the `SPARKLE_PRIVATE_KEY` Actions secret described below. Enable Actions for the repository and allow the workflow to use `contents: write`. The runner is currently in preview; consult GitHub's documentation for its availability. Rerunning the workflow for the same tag replaces the corresponding release assets.

## Automatic update setup

The feed is `https://github.com/imkratos/quick/releases/latest/download/appcast.xml`. The feed URL and public key are stored in `Resources/Updater.plist`. On the second launch, Sparkle asks permission to check automatically; when enabled, the default interval is 24 hours. Users confirm installation and may skip or postpone updates. Downloaded updates are verified using Ed25519 signatures.

Before the first update-enabled release:

1. Run `swift package resolve`. Sparkle's tools are in `.build/artifacts/sparkle/Sparkle/bin/`. The local key is already stored in the login Keychain under account `quick`. Use `generate_keys --account quick` to create a key only when setting up a new key pair. **If this project already has a public key, use its matching original private key. Do not regenerate it.**
2. Export the key with `generate_keys --account quick -x /secure/location/quick-sparkle-private-key`. Never commit this file.
3. Add its entire contents as the repository Actions secret `SPARKLE_PRIVATE_KEY` under **Settings → Secrets and variables → Actions**. Keep a secure backup and delete the temporary export.
4. Commit and push a higher `vX.Y.Z` tag. The workflow publishes both the DMG and `appcast.xml`; missing keys or signing failures stop the release.

To generate an appcast locally after packaging, run `SPARKLE_PRIVATE_KEY_FILE=/secure/location/quick-sparkle-private-key bash scripts/generate-appcast.sh X.Y.Z`.

Keep the public key stable once distributed. Ad-hoc builds cannot use Developer ID to recover from a lost update key. If moving repositories, update both `Resources/Updater.plist` and `scripts/generate-appcast.sh`.

Existing versions need one manual installation of an update-enabled build. The feed becomes available with the first published `appcast.xml`; checks will report a retrieval failure until then. Run quick from Applications, since an app on a read-only DMG cannot update in place.

## Development and validation

Run the mechanics checks without UI interaction:

```bash
swiftc Sources/Mechanics.swift checks/mechanics-check.swift -o /tmp/quick-mechanics-check
/tmp/quick-mechanics-check
```

Check language switching and compatibility with existing settings:

```bash
python3 checks/run-localization-check.py
```

Run keyboard regression checks in a local desktop session:

```bash
python3 checks/run-keyboard-e2e.py fallback tap packaged
```

The keyboard checks open two temporary input windows and verify consecutive switching, repeated keys, key-release order, and restoration of normal typing. Testing full global key interception requires Accessibility permission. The packaged app test temporarily uses separate settings and restores the original settings afterward, so it is not run in the release CI workflow.

`python3 main.py` is the Craft Anything launch adapter; it only builds and launches the Swift app. `python3 main.py --screenshot shots/now.png` saves a screenshot after approximately 120 frames and exits without explicitly activating the window.
