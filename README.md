<p align="center">
  <img src="Resources/AppIcon-1024.png" width="160" alt="DisplayManage icon">
</p>

<h1 align="center">DisplayManage</h1>

<p align="center">
  <b>Control the real hardware brightness of your external monitors from the macOS menu bar.</b><br>
  With a daily schedule that dims them smoothly in the evening, and the brightness keys working on all screens.
</p>

<p align="center">
  <a href="https://github.com/BartosK97/display-manage-mac/releases/latest">Download</a> ·
  <a href="#homebrew">Homebrew</a> ·
  <a href="#compatibility">Compatibility</a> ·
  <a href="#build--install">Build from source</a> ·
  made by <a href="https://bytebased.at">bytebased Studio</a>
</p>

DisplayManage talks to your monitors over **DDC/CI**, the standard control channel built into most
monitors. It changes the backlight itself instead of putting a dark overlay on the image. That keeps colors and contrast
intact and actually reduces glare and power draw.

---

## Features

- **Per-display sliders** for brightness, plus optional contrast
- **"All" slider** to move every external display together
- **Presets**: Bright (100), Day (80), Evening (40), Night (15)
- **Daily schedule** with smooth fades between points
  - Default: 07:00 → 80 %, 17:00 → 55 %, 20:00 → 30 %, 22:00 → 15 %, 30 min transition
  - Any manual change pauses the schedule until the next point; “Resume” applies it right away
- **Brightness keys** (F1/F2 or the sun keys) control all external displays, with an on-screen indicator.
  Hold <kbd>⌥ Option</kbd> + <kbd>⇧ Shift</kbd> for fine steps
- **Display settings window** with everything the monitor reports over DDC: color temperature / color mode,
  red/green/blue gain, picture mode, sharpness and input switching (e.g. between two Macs)
- **Power and reset** (standby, off, brightness/contrast, color, factory settings), each behind two confirmations
- **Color temperature in the schedule**, e.g. switch to 5000 K in the evening and back to 6500 K in the morning
- **Displays off, Mac keeps running**: one click sends all monitors to standby (e.g. at night while builds or downloads
  keep running). Any mouse or keyboard input wakes them. Optionally keeps the Mac from idle-sleeping in the meantime
- **Identical monitors are told apart** by serial number and labeled left/right
- **Re-applies after sleep/wake** and when displays or the dock reconnect
- **Launch at login** toggle
- Lightweight native SwiftUI app with no Dock icon, no background services and no network access

> The UI is available in English and German and follows your system language.

## Compatibility

| | Supported |
|---|---|
| **Mac** | Apple Silicon (M1, M2, M3, M4 families) |
| **macOS** | 14 Sonoma or later |
| **Connections** | USB-C / Thunderbolt (DisplayPort Alt Mode), Thunderbolt docks, HDMI and DisplayPort from docks and adapters, the Mac's built-in HDMI port on most models |
| **Monitors** | Any monitor with DDC/CI support (most office and gaming monitors from Dell, LG, Samsung, BenQ, ASUS, AOC, Philips, Lenovo, …) |

### Tested setup

- MacBook Pro M4 Pro, macOS 27
- Anker Prime Docking Station (14-in-1, 8K, Thunderbolt 5)
- 2 × Dell U2424HE over HDMI from the dock

### Not supported

- **Intel Macs**. They use a different DDC API that this app does not implement (yet).
- **DisplayLink docks and adapters**. Their virtual displays don't pass DDC through.
- **Apple displays** (Studio Display, Pro Display XDR, built-in panels). macOS already controls these natively.
- **Most TVs** and some cheap monitors that don't implement DDC/CI.
- **Some built-in HDMI ports on early M1 Macs** (e.g. M1 Mac mini HDMI) are known to block DDC. Use USB-C instead.

### Troubleshooting

- **Monitor not detected or slider does nothing.** Check the monitor's on-screen menu and make sure **DDC/CI** is enabled
  (on Dell: *Others → DDC/CI → On*). Then click the refresh button in the menu.
- **Brightness keys don't work.** Grant access in *System Settings → Privacy & Security → Accessibility*
  (the menu has an “Allow” button that opens the prompt).
- **Check what the app sees** from the terminal:

  ```bash
  /Applications/DisplayManage.app/Contents/MacOS/DisplayManage --list
  ```

## Install

### Homebrew

```bash
brew install --cask --no-quarantine bartosk97/tap/displaymanage
```

On Homebrew 6+ you'll be asked to trust the tap once: run the `brew trust bartosk97/tap` command it prints,
then re-run the install. `--no-quarantine` skips the Gatekeeper prompt for this non-notarized build.

### Manual

1. Download the latest `DisplayManage-x.y.z.dmg` from [Releases](https://github.com/BartosK97/display-manage-mac/releases/latest)
2. Open it and drag **DisplayManage** into **Applications**
3. Start it. A sun icon appears in the menu bar
4. Optional: click **Allow** (*Erlauben*) in the menu to let the brightness keys control your monitors,
   and turn on **Launch at login** (*Beim Anmelden starten*)

### First launch after manual install: “Apple could not verify …”

Releases are code-signed but **not notarized by Apple yet**, so macOS blocks the first launch. Allow it once:

1. Open DisplayManage. macOS shows a warning, click **Done**
2. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to DisplayManage
3. Confirm with **Open** (and your password or Touch ID)

Or remove the download quarantine flag in the terminal:

```bash
xattr -dr com.apple.quarantine /Applications/DisplayManage.app
```

After that it starts normally. Prefer not to trust a downloaded binary? [Build it yourself](#build--install).

## Build & install

Requires Xcode (or the Command Line Tools) with Swift 5.10+.

```bash
git clone https://github.com/BartosK97/display-manage-mac.git
cd display-manage-mac
scripts/build-app.sh --install
open /Applications/DisplayManage.app
```

`build-app.sh` signs the app with the first *Developer ID* or *Apple Development* identity in your keychain,
or falls back to an ad-hoc signature. Override with `SIGN_IDENTITY="..." scripts/build-app.sh`.
Signing with a stable identity keeps the Accessibility permission across rebuilds.

### Release (maintainers)

`scripts/release.sh` packs a drag-to-install DMG (`build/DisplayManage-<version>.dmg`, version from `VERSION`).
With a *Developer ID Application* certificate it also notarizes the DMG with `notarytool` and staples the ticket;
without one it signs with the local *Apple Development* identity and skips notarization.
The setup for notarized releases is described at the top of the script.

## How it works

On Apple Silicon, external displays are driven by the Display Coprocessor (DCP). Each external output exposes a
`DCPAVServiceProxy` in the IORegistry. DisplayManage opens it through the `IOAVService` I²C functions and sends
standard MCCS VCP commands (`0x10` brightness, `0x12` contrast) to the monitor at address `0x37`.

These are **private Apple APIs**, the same ones used by tools like MonitorControl and m1ddc. They work reliably today,
but Apple could change them in a future macOS release. For that reason the app can't be distributed on the Mac App Store.

```
Sources/DisplayManage/
├── DDC.swift                 # IOAVService bindings, VCP read/write with write coalescing
├── DisplayDiscovery.swift    # IORegistry walk, pairs DDC services with displays by serial number
├── DisplayStore.swift        # Observable display state and actions
├── Schedule.swift            # Daily schedule with smoothstep fades and manual override
├── BrightnessKeys.swift      # CGEventTap for the hardware brightness keys
├── BrightnessHUD.swift       # On-screen brightness indicator
├── MenuContentView.swift     # Menu bar popover
├── ScheduleEditorView.swift  # Schedule editor window
└── App.swift                 # App entry, wiring, launch at login
```

## Roadmap ideas

- Input source switching (HDMI / DisplayPort / USB-C) as a software KVM between Macs
- Color temperature / color preset per time of day
- Sunrise/sunset-based schedule
- English UI

## License

**Source-available, non-commercial.** You may use, modify and share DisplayManage for free for non-commercial purposes.
Commercial use is not allowed without written permission. The author may revoke or change these terms at any time.
See [LICENSE](LICENSE) for the full terms.

© 2026 Bartlomiej Kleczek · [bytebased Studio](https://bytebased.at)
