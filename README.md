<p align="center">
  <img src="Clipboard/Assets.xcassets/AppIcon.appiconset/icon_256.png" width="96" alt="">
</p>

<h1 align="center">Clipboard</h1>

<p align="center">
  Clipboard history for macOS.<br>
  Fast, private, and built for the keyboard.
</p>

<p align="center">
  <a href="#install"><b>Install on macOS</b></a><br>
  <sub>Requires a Mac with Apple silicon and macOS 26 or later</sub>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/hero-dark.png">
    <img src=".github/assets/hero-light.png" width="796" alt="The Clipboard panel. A list of copied entries is on the left. A preview of the selected entry is on the right.">
  </picture>
</p>

Clipboard keeps what you copy: text, links, images, colors, and files. Press ⌃⇧V, type a few letters, and press ↩. The entry goes straight into the app you were using.

- **Fast.** The panel opens in about 20 ms and searches 10,000 entries in about 15 ms on an M1 Pro.
- **Keyboard first.** Every action has a shortcut. The mouse is optional.
- **Private.** Your history stays on your Mac, encrypted. The app never uses the network.
- **Native.** AppKit and SwiftUI, no third-party dependencies, a download under 2 MB.

## Actions

Press ⌘K to see what you can do with the selected entry.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/actions-dark.png">
    <img src=".github/assets/actions-light.png" width="49%" alt="The actions menu. Each action shows its shortcut.">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/colors-dark.png">
    <img src=".github/assets/colors-light.png" width="49%" alt="The Copy Color as menu. It shows one color in many formats.">
  </picture>
</p>

- Paste rich text as plain text, or pick the format.
- Edit an entry before you paste it. Rename and pin the ones you use every day.
- Copy a color as hex, RGB, HSL, OKLCH, `NSColor`, and ten more formats.
- Copy the text from an image or a QR code. Search finds text inside images too.
- Open links, show files in Finder, save an entry as a file, or share it.
- Paste Sequentially pastes your entries one after another, newest first, with one shortcut.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/azrila-com/app-base/master/install.sh | bash -s Clipboard
```

1. Paste the command into Terminal. It puts the latest release in your Applications folder and opens Clipboard.
2. Click **Enable Clipboard History**.
3. To paste straight into other apps, click **Open System Settings** next to Accessibility access and turn on Clipboard. Without it, ↩ copies the entry and you paste it with ⌘V.

Run the command again to update.

Releases are not notarized by Apple. If you download [Clipboard.zip](https://github.com/azrila-com/clipboard/releases/latest/download/Clipboard.zip) yourself, macOS blocks the first open. Go to **System Settings → Privacy & Security** and select **Open Anyway**.

## Shortcuts

| Shortcut | Action |
| --- | --- |
| ⌃⇧V | Open Clipboard. You can change this in Settings. |
| ↑ ↓ | Select an entry |
| ↩ | Paste into the active app |
| ⌘↩ | Copy to the clipboard |
| ⌥↩ | Paste and keep the window open |
| ⌘1 to ⌘0 | Paste one of the first ten entries |
| ⌘K | Show all actions |
| ⌘P | Filter by type |
| ⌘E | Edit |
| ⌘. | Pin or unpin |
| ⌃X | Delete |
| esc | Clear the search, then close |

## Privacy

- Your history is saved only on your Mac. It is encrypted with AES-256-GCM, and the key is in your Keychain.
- The app makes no network requests.
- Clipboard skips entries that password managers mark as secret. You can also exclude any app.
- Entries are deleted after one week unless you change that. Pinned entries stay.
- Text in images is recognized on your Mac.
- Copies from your other devices are saved only if you turn that on.

## Build

You need Xcode 27.

```sh
git clone https://github.com/azrila-com/clipboard.git
cd clipboard
xcodebuild -scheme Clipboard -configuration Release -destination 'generic/platform=macOS' -derivedDataPath build ARCHS=arm64 build
open build/Build/Products/Release/Clipboard.app
```

The project signs builds to run locally. With that signature, macOS does not keep the Accessibility permission between builds. To keep it, sign with your team. Create `Local.xcconfig` next to `Config.xcconfig`:

```
CODE_SIGN_IDENTITY = Apple Development
DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

Every push to `master` builds a new release with GitHub Actions.

## License

[MIT](LICENSE)
