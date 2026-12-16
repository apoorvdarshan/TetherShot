<div align="center">

<img src="https://raw.githubusercontent.com/apoorvdarshan/TetherShot/main/web/assets/logo.png" width="112" alt="TetherShot logo" />

<h1>TetherShot</h1>

<strong>Take iPhone and Android screenshots from your Mac.</strong>

<p>Press <kbd>⌘⇧7</kbd> while writing a bug report. TetherShot saves a PNG and copies it so you can paste without switching apps.</p>

<p>
  <img src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/npm/v/tethershot?logo=npm&label=npm&color=CB3837" alt="npm version" />
  <img src="https://img.shields.io/badge/license-MIT-3DA639" alt="MIT License" />
  <a href="https://www.producthunt.com/products/tethershot-2/"><img src="https://img.shields.io/badge/Product_Hunt-Upvote-DA552F?logo=producthunt&logoColor=white" alt="Upvote on Product Hunt" /></a>
</p>

<p>
  <a href="https://tethershot.apoorvdarshan.com"><b>Website</b></a> ·
  <a href="https://github.com/apoorvdarshan/homebrew-tap">Homebrew</a> ·
  <a href="https://www.npmjs.com/package/tethershot">npm</a> ·
  <a href="#installation">Install</a> ·
  <a href="#first-screenshot">First screenshot</a> ·
  <a href="https://tethershot.apoorvdarshan.com/docs.html">Docs</a> ·
  <a href="#support">Support</a>
</p>

</div>

## Installation

On **macOS 14 Sonoma or later**, install with Homebrew:

```bash
brew install --cask apoorvdarshan/tap/tethershot
```

Homebrew verifies the checksum and installs the signed, notarized app in `/Applications`. You can also [download the latest DMG](https://github.com/apoorvdarshan/TetherShot/releases/latest) and drag TetherShot into Applications. Both work on Apple silicon and Intel Macs.

## First screenshot

Open TetherShot from Applications or Spotlight. Choose the connection that fits your phone:

| Phone | Connect it to your Mac |
| --- | --- |
| **iPhone · USB** | Plug in the iPhone, unlock it and tap **Trust** if prompted. Allow **Camera** access on the Mac when asked. AVFoundation uses that permission to read the iPhone screen. TetherShot doesn't use your Mac's camera. |
| **iPhone · Wi-Fi** | Put both devices on the same network. Start with **Connections → iPhone Wi-Fi → Set Up…** and follow the [one-time pairing steps](#iphone-wi-fi). |
| **Android · USB or Wi-Fi** | Install [Android Platform Tools](https://developer.android.com/tools/releases/platform-tools). Enable USB debugging and authorize the Mac, or pair and connect with wireless debugging. Check that `adb devices` lists the phone as `device`, then refresh TetherShot. |

Click **Capture** next to the phone. Paste with <kbd>⌘V</kbd> in an app that accepts images, or find the PNG in `~/Pictures/TetherShot` by default. A phone named **Pixel 8** produces a filename like `Pixel-8_2026-06-11_14-23-05.png`.

<p align="center">
  <img src="https://raw.githubusercontent.com/apoorvdarshan/TetherShot/main/web/assets/app-window.png" width="610" alt="TetherShot’s native Mac window with capture and settings controls" />
</p>

### Capturing several phones

Use **Screenshot All** to save a PNG for each visible phone. The shortcut <kbd>⌘⇧7</kbd> does the same by default. Each image replaces the previous one on the clipboard, so use the saved files when you need the whole set.

To keep the shortcut on one phone, set **Quick Capture Device**. TetherShot groups USB and Wi-Fi connections for the same phone and remembers the choice across launches, renames and connection changes. If that phone disconnects, the shortcut reports it as unavailable and leaves the other phones alone.

Captures are processed locally. TetherShot has no account requirement or analytics and doesn't upload your screenshots. The app has been tested on macOS 26 (Tahoe) with iOS 26.

<details>
<summary>View the TetherShot capture illustration</summary>

<img src="https://raw.githubusercontent.com/apoorvdarshan/TetherShot/main/web/assets/og-v106.jpg" width="760" alt="TetherShot capture beam preview" />

</details>

## Usage

Closing the window keeps the shortcut active. Use the menu-bar icon for quick access or reopen TetherShot to return to the dashboard.

| Option | What it does |
|---|---|
| <kbd>⌘⇧7</kbd> | Quick-capture the saved preferred phone, or every visible connected device by default |
| **Quick Capture Device** | Choose one phone for the hotkey; the stable selection persists across names and transports |
| **Hidden Devices** | Exclude unwanted phones from captures, then restore them at any time |
| **Copy to Clipboard** | Also place each capture on the clipboard (default on) |
| **Paste After Capture** | Opt in to pasting hotkey captures into the original focused field; requires Accessibility access and clipboard copying (default off). Skips if the active app or clipboard contents change; also checks the focused field when the app exposes it through Accessibility. |
| **Organize by Device** | Save into a per-device subfolder |
| **Choose Folder…** | Pick any destination; remembered across launches |
| **Show in Menu Bar** | Keep quick controls in the menu bar (default on) |
| **Show in Dock** | Independently show or hide TetherShot in the Dock |
| **Launch at Login** | Keep TetherShot available across reboots |
| **Check for Updates** | Verify the latest signed GitHub DMG, replace the current app, and relaunch |

<a id="iphone-wi-fi"></a>

## Wireless (Wi-Fi) setup — one time

For iPhone Wi-Fi capture, choose **Connections → iPhone Wi-Fi → Set Up…** and approve the administrator prompt. Setup installs [`pymobiledevice3`](https://github.com/doronz88/pymobiledevice3) and a root LaunchDaemon (`tunneld`) that keeps a RemoteXPC tunnel available. Subsequent captures need no sudo. Android uses ADB and skips this setup.

If you installed the npm CLI, you can run the same setup from Terminal:

```bash
tethershot setup-wifi
```

Then, with the iPhone connected by USB once:

- Enable **Developer Mode** — Settings ▸ Privacy & Security ▸ Developer Mode
- Enable Wi-Fi reachability with the managed engine:

```bash
"$HOME/.local/share/tethershot/wireless/bin/pymobiledevice3" lockdown wifi-connections --state on
```

Setup uses Homebrew's Python and uv to install a tested `pymobiledevice3` version
in TetherShot's own environment. It upgrades the engine, repairs root-owned
pairing files, and refreshes legacy Wi-Fi discovery keys over an existing trusted
USB or Wi-Fi connection. Existing working pairings stay unchanged; migrated keys
are backed up privately under `~/.pymobiledevice3/backups/`.

If the phone appears but capture fails, use **Connections → iPhone Wi-Fi → Repair…**
(also available in the menu bar), or run `tethershot setup-wifi` again. Unlock and
connect the affected phone by USB if setup asks. Older engines can discover an
iOS 27.2 phone while its screenshot service refuses connections; Repair updates
both the engine and pairing instead of repeatedly restarting the app.

After that you can unplug. Wi-Fi capture can also work with the iPhone locked. While the iPhone and Mac share a Wi-Fi network, the menu shows it as **(Wi-Fi)** and `tunneld` discovers it automatically. To remove the daemon, run `bash scripts/uninstall-tunneld.sh` from the repository root.

> **Why not AirPlay mirroring?** On macOS Tahoe, a mirrored iPhone window blacks out whenever a capture context is active — so TetherShot uses the developer-services path instead, capturing the device's own framebuffer regardless of transport.

## Build from source or install the CLI

Both methods need a Swift 6 toolchain. Install the Xcode Command Line Tools with `xcode-select --install` if needed.

### Via npm

Requires Node.js 18 or later.

```bash
npm install -g tethershot     # installs the CLI (and builds the app)
tethershot install            # ensure the app is built into ~/Applications
tethershot                    # launch it
```

This path **builds from source on your machine** and lands in `~/Applications` (no sudo). If a signed `/Applications/TetherShot.app` already exists, the CLI preserves it instead of replacing its Developer ID signature with a local build.

All installation methods use the same bundle identity and settings. Homebrew and
the DMG install the canonical `/Applications` copy. If you install either after
using npm, the stale `~/Applications` copy is moved to Trash on launch. Future
in-app updates replace that canonical copy in place.

> If npm skips the `postinstall` script, run `tethershot install` explicitly.

### From source

```bash
git clone https://github.com/apoorvdarshan/TetherShot.git
cd TetherShot
./build.sh             # compiles + packages TetherShot.app
open .build/TetherShot.app  # launches the app and menu-bar control
```

## CLI

The npm package provides these commands. For a signed installation in `/Applications`, use **Check for Updates** in the app. The npm updater preserves that copy.

```bash
tethershot            # launch the app
tethershot install    # build & install to ~/Applications
tethershot update     # update the npm package and relaunch
tethershot setup-wifi # install the Wi-Fi tunnel service
tethershot uninstall  # remove the app
tethershot version    # print the npm package version
```

## How it works

| Component | Role |
|---|---|
| `USBCapture` | Flips the CoreMediaIO screen-capture flag, finds the iPhone as a `.muxed` device, grabs one frame → PNG |
| `WirelessCapture` | Talks to the `tunneld` HTTP API, runs `pymobiledevice3 developer dvt screenshot` over the Wi-Fi tunnel |
| `AndroidCapture` | Uses ADB device discovery, stable Android IDs, and native `screencap` PNG transfer |
| `Updater` | Checks GitHub Releases, verifies the asset digest and Developer ID signature, then atomically replaces and relaunches the current app |
| `AppModel` | Main-actor state: device list, destination folder, options, status |
| `MainWindow` / `MenuContent` | Compact SwiftUI app window plus optional `MenuBarExtra` controls |
| `TetherShotApp` | Window lifecycle and independent Dock/menu-bar visibility while background capture stays alive |

Capture backends sit behind a `CaptureBackend` protocol, so USB and Wi-Fi share one code path. The marketing/docs site lives in [`/web`](web) and deploys to [tethershot.apoorvdarshan.com](https://tethershot.apoorvdarshan.com).

## Contributing

Contributions are welcome — see **[CONTRIBUTING.md](CONTRIBUTING.md)** for how to build, the project layout, and the PR flow.

## Security

Found a vulnerability? Please report it privately — see **[SECURITY.md](SECURITY.md)**.

## Support

If TetherShot is useful to you:

- 🚀 **[Upvote on Product Hunt](https://www.producthunt.com/products/tethershot-2/)**
- ⭐ **Star** the repo
- ☕ **[Support on Ko-fi](https://ko-fi.com/apoorvdarshan)**
- 🐦 **Follow [@apoorvdarshan](https://x.com/apoorvdarshan)** on X

## Star History

<a href="https://github.com/apoorvdarshan/TetherShot/stargazers">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://tethershot.apoorvdarshan.com/api/star-history.svg?theme=dark&amp;v=1" />
    <source media="(prefers-color-scheme: light)" srcset="https://tethershot.apoorvdarshan.com/api/star-history.svg?theme=light&amp;v=1" />
    <img alt="TetherShot GitHub star history" src="https://tethershot.apoorvdarshan.com/api/star-history.svg?theme=light&amp;v=1" />
  </picture>
</a>

## License

[MIT](LICENSE) © 2026 [Apoorv Darshan](https://github.com/apoorvdarshan)

<sub>Not affiliated with Apple Inc. iPhone, macOS, and Apple are trademarks of Apple Inc.</sub>
