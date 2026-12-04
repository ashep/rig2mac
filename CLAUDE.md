# CLAUDE.md

Rig2Mac is a native macOS app (Swift/SwiftUI) that connects to a Rigol DS1104Z oscilloscope (DS1000Z series) over LAN and shows waveforms, measurements and scope controls. It works with real hardware: signals match the scope's own screen.

## Conventions

- All project text is in English: UI strings, code comments, README, CLI/script output, Info.plist.
- Swift language mode 5 (`swift-tools-version:5.10`), macOS 14+. Keep it that way: strict Swift 6 concurrency would mean reworking the Network.framework callbacks.

## Environment

- No Xcode, only the Command Line Tools (Swift 6.2, Intel Mac). `xcodebuild` is not available.
- XCTest and swift-testing are not available, so tests are a plain executable (`Tests/selftest`).
- Build with SwiftPM; the `.app` bundle is assembled by a script and ad-hoc signed.

## Commands

```bash
swift build                       # debug build of everything
swift run selftest                # core logic self-checks; must print "All checks passed"
./scripts/build-app.sh            # release build → build/Rig2Mac.app (ad-hoc signed)
open build/Rig2Mac.app
swift run rigolprobe <ip|demo>    # CLI connection check: IDN, settings, waveforms, measurements
```

Quit a running app before rebuilding: `osascript -e 'quit app "Rig2Mac"'`.

## Layout

- `Sources/ScopeCore` — library, no UI.
  - `SCPIConnection.swift` — actor; SCPI over TCP with `NWConnection`, line and IEEE 488.2 block reading (`TMCBlock.parse`), timeouts.
  - `RigolScope.swift` — `ScopeDevice` for the real scope.
  - `DemoScope.swift` — simulated scope (CH1 1 kHz sine, CH2 1 kHz 30 % PWM, CH3 2.5 kHz triangle, CH4 50 Hz); parses the same commands the app sends.
  - `Models.swift` — `ScopeSettings`, `ChannelSettings`, `TriggerSettings`, `WaveformPreamble`, `Waveform`, `ScopeDevice` protocol.
  - `Measurements.swift` — measurements computed locally from waveform samples.
  - `Format.swift` — SI formatting (`SI.format`), 1-2-5 steps (`Steps125`).
- `Sources/Rig2Mac` — SwiftUI app.
  - `ScopeModel.swift` — `@MainActor @Observable` model: connection, polling loop, command queue, CSV/PNG export.
  - `ScopeScreen.swift` — `Canvas` display (12×8 grid, traces, markers, cursors, hover readout) and drag handles.
  - `Cursors.swift` — cursor state (`Cursors`, in seconds/volts, app-side only — the scope's own cursors are not used), the Cursors panel and the on-screen readout.
  - `ContentView.swift`, `ControlsPanel.swift`, `MeasurementsTable.swift`, `Rig2MacApp.swift`.
- `Sources/rigolprobe` — CLI tool.
- `Tests/selftest` — self-checks; add a check here when changing ScopeCore logic.
- `Resources/Info.plist` — bundle plist, includes `NSLocalNetworkUsageDescription` (required for LAN access on macOS 15).

## How it works

- Polling loop in `ScopeModel.run`: send queued commands → read settings (on change or every 2 s) → `:TRIG:STAT?` → waveform of each displayed channel → recompute measurements. About 15–20 fps on LAN.
- UI actions update `settings` optimistically and enqueue a SCPI command; a fresh settings read is skipped while commands are pending, so it does not overwrite the user's change.
- Dragging the screen markers (`ScopeScreen.markerHandles`: channel 0 V flags, trigger level, trigger position) calls `setOffset` / `setTriggerLevel` / `setTimeOffset` on every mouse move; these enqueue with `coalesce: true`, which replaces a queued command with the same header, so only the latest value is sent.
- `:AUT` is followed by a 4 s settle delay: the scope does not answer while autoscaling.
- Connection generations (`generation`) make stale tasks harmless after disconnect/reconnect.

## Rigol DS1000Z specifics

- SCPI on TCP port 5555; replies end with `\n`.
- Waveforms: `:WAV:MODE NORM`, `:WAV:FORM BYTE`, `:WAV:SOUR CHANn`, `:WAV:PRE?`, `:WAV:DATA?` → 1200 on-screen points, one byte each.
- Volts = `(byte − yorigin − yreference) × yincrement`; time = `(i − xreference) × xincrement + xorigin`.
- `:WAV:DATA?` returns `#9<9-digit length><data>\n`; the trailing `\n` must be skipped before the next reply (`expectTerminator`).
- Screen: 12 horizontal and 8 vertical divisions; 25 codes per division vertically.
- Only fetch waveforms for displayed channels.

## Verifying changes

- Run `swift run selftest`.
- Build the app and check the UI in demo mode (toolbar **Demo** button) — no hardware needed. The app's bundle id is `local.rig2mac`.
- Measurement or protocol changes should also be confirmed against the real scope by the user.

## Hardware setup (direct Ethernet)

The scope is connected straight to the Mac with an Ethernet cable, static addresses:

- Mac: `192.168.10.1/24`, no router.
- Scope: `192.168.10.2/24` (Utility → IO Setting → LAN Conf, Static IP; each field is selected with the soft key next to its label, the knob only edits the selected field; press Apply).
