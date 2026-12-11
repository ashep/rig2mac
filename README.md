# Rig2Mac

<p align="center"><img src="docs/icon.png" alt="Rig2Mac icon" width="128"></p>

A macOS app that shows signals from a Rigol DS1104Z oscilloscope (and other DS1000Z series models) on your Mac's screen: waveforms of all channels, signal measurements, scope control, and data export.

**[Get it on the Mac App Store](https://apps.apple.com/app/id6846202516)** or **[download the latest release](https://github.com/ashep/rig2mac/releases/latest)**: Apple Silicon and Intel, macOS 14 or later. See [Installing](#installing) for the first launch of the downloaded app.

![Rig2Mac in demo mode: three named channels, time and voltage cursors with readout, measurements and controls](docs/screenshot.png)

*Demo mode: three channels with user-given names, time and voltage cursors with their readout (top right), trigger and channel markers, measurements for every channel, and the control panel.*

## Features

- LAN connection (SCPI over TCP port 5555), no drivers or NI-VISA needed.
- 12×8 division display in Rigol colors, refreshing at about 15–20 frames per second. Markers for each channel's 0 V level, the trigger level, and the trigger point.
- Drag the markers with the mouse: a channel's numbered flag on the left sets its vertical offset, the **T** flag on the right sets the trigger level, the triangle at the top moves the trigger point horizontally.
- Cursors: two time cursors (ΔT, 1/ΔT and every channel's voltage at each cursor) and two voltage cursors on a chosen channel (ΔV). Drag them with the mouse; values are shown in the top-right corner of the screen. The cursor mode, channel and positions are kept between launches.
- Channel names: give a channel a name (**Name** field in its panel, e.g. "Clock"). It is shown next to the channel's 0 V marker and, in brackets after the channel number ("CH1 (Clock)"), in the status line, the measurements table, the cursor readouts, the exported image and the CSV column headers. Names are kept by the app between launches; nothing is sent to the scope.
- A mouse-hover cursor shows the time and the voltage of every channel at that point.
- Measurements for each enabled channel: frequency, period, Vpp, amplitude, Vmax, Vmin, mean, RMS, duty cycle, 10–90 % rise and fall time.
- Control: channel on/off, volts/div, offset, DC/AC/GND coupling, time/div (a slider over the 1-2-5 steps from 5 ns to 50 s), horizontal position, trigger (source, slope, level, sweep, 50 %), Run/Stop, Single, AUTO.
- Single capture: **Single** (⌘T) captures one frame and stops; press it again for the next frame. **Run** (⌘R) returns to continuous capture in the sweep mode used before Single (Auto or Normal). The current sweep mode is shown in the status line under the screen.
- Export: data as CSV (⌘E), screen image as PNG (⇧⌘E), or copy the screen image to the clipboard (⇧⌘C) to paste it straight into a chat, document or editor. The image includes the scales below the screen (volts/div of each shown channel, time/div, position, trigger), the instrument and the capture time, so it can be read on its own.
- Demo mode: a simulated scope, so you can try the app without hardware.

## Installing

The simplest way is the [Mac App Store](https://apps.apple.com/app/id6846202516): it installs and updates the app like any other. To install the build from GitHub Releases instead:

1. Download `Rig2Mac-<version>.zip` from [Releases](https://github.com/ashep/rig2mac/releases/latest) and unzip it. The app runs on Apple Silicon and Intel Macs, macOS 14 or later.
2. Move `Rig2Mac.app` to the Applications folder.
3. Open it. The app is not signed with an Apple Developer ID, so the first time macOS says it cannot verify the app. Click **Done**, then open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the Rig2Mac message. Confirm with your password. After that the app opens normally.

   Or, in the Terminal:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Rig2Mac.app
   ```

4. When you first connect, macOS asks for permission to access the local network. Allow it.

## Building

Only the Command Line Tools are needed (no Xcode), macOS 14 or later.

```bash
./scripts/build-app.sh
```

```bash
open build/Rig2Mac.app
```

`./scripts/make-release.sh` builds a universal app (Apple Silicon and Intel) and zips it as `build/Rig2Mac-<version>.zip` for a GitHub release; the version is taken from `Resources/Info.plist`.

The first time you connect, macOS asks for permission to access the local network. Allow it.

### Mac App Store build

The App Store version runs in the App Sandbox (entitlements in `Resources/Rig2Mac.entitlements`: outgoing network connections and files the user picks in the save panel).

```bash
./scripts/make-appstore.sh
```

builds a sandboxed, ad-hoc signed `build/appstore/Rig2Mac.app` to test locally. To make a package for App Store Connect, the keychain needs the **Apple Distribution** and **Mac Installer Distribution** certificates, and you need a **Mac App Store Connect** provisioning profile for `com.shepetko.Rig2Mac`:

```bash
./scripts/make-appstore.sh path/to/Rig2Mac.provisionprofile
```

This signs the app and writes `build/appstore/Rig2Mac-<version>.pkg`; upload it with the Transporter app. Each upload needs a higher `CFBundleVersion` in `Resources/Info.plist` than any build uploaded before, and each App Store release a new version in App Store Connect with the same number as `CFBundleShortVersionString`.

The store listing texts, review notes and screenshots are in [`docs/appstore`](docs/appstore/listing.md); the privacy policy is [`docs/privacy.md`](docs/privacy.md).

Up to version 1.1.0 the app's bundle id was `local.rig2mac`. The GitHub build copies the saved host, channel names and cursors from it on first launch; the sandboxed App Store build cannot read them and starts with defaults.

## Connecting the scope

### Through a router

1. Connect the scope to the same network as the Mac.
2. On the scope, open **Utility → IO Setting → LAN Conf.** Turn on DHCP or set the IP address manually. The address is shown on the same screen.
3. In the app, enter the IP address and click **Connect**.

### Directly with an Ethernet cable

No router is needed. Connect the cable from the scope straight to the Mac. A USB/USB-C to Ethernet adapter works too. Without a router nothing hands out addresses, so set them manually:

- **On the Mac:** System Settings → Network → Ethernet → Details → TCP/IP. Set Configure IPv4 to **Manually**, IP address `192.168.10.1`, subnet mask `255.255.255.0`, and leave Router empty.
- **On the scope:** Utility → IO Setting → LAN Conf. Turn DHCP and AutoIP off and Static IP on. Set IP `192.168.10.2` and subnet mask `255.255.255.0`, then press **Apply**. To edit a field, press the soft key next to its label (for example **Subnet Mask**). The knob only moves between the parts of the field being edited.
- **In Rig2Mac:** enter `192.168.10.2` and click **Connect**.

### Checking the connection from the terminal

```bash
swift run rigolprobe 192.168.10.2
```

## Project layout

- `Sources/ScopeCore` — SCPI over TCP, waveform parsing (`:WAV:PRE?`, `:WAV:DATA?`), measurements, and the demo scope.
- `Sources/Rig2Mac` — the SwiftUI interface.
- `Sources/rigolprobe` — a command-line connection check.
- `Tests/selftest` — self-checks for the core logic: `swift run selftest`.
- `scripts/build-app.sh` — builds `build/Rig2Mac.app` (`UNIVERSAL=1` for arm64 + x86_64).
- `scripts/make-release.sh` — universal build zipped for a release.
- `scripts/make-appstore.sh` — sandboxed universal build; with a provisioning profile, a signed `.pkg` for the Mac App Store.
- `scripts/make-icon.swift` — draws the app icon and writes `Resources/AppIcon.icns` and `docs/icon.png`: `swift scripts/make-icon.swift`.

Waveforms are read in `:WAV:MODE NORM`: 1200 on-screen points, one byte per point. Measurements are calculated by the app from these points. Accuracy is limited for edges shorter than a couple of sample intervals, so reduce time/div to measure them.

## License

MIT — see [LICENSE](LICENSE).
