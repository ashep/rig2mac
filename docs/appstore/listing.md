# Rig2Mac — App Store listing

Texts for App Store Connect (macOS, English (U.S.)). Numbers in brackets are App Store Connect's length limits.

## App Information

- **Name** (30): Rig2Mac
- **Subtitle** (30): Oscilloscope viewer over LAN
- **Category**: Developer Tools (primary), Utilities (secondary)
- **Content rights**: does not contain, show or access third-party content
- **Age rating**: answer "None" / "No" to every question → 4+

## Version 1.1.0

### Promotional text (170)

See your Rigol DS1000Z oscilloscope on the Mac: live waveforms of all four channels, measurements, cursors and full scope control over a network cable.

### Description (4000)

Rig2Mac shows the screen of a Rigol DS1000Z series oscilloscope (DS1104Z, DS1054Z and other models) on your Mac and lets you control the scope from there. It connects over the local network — no drivers, no NI-VISA, just an Ethernet cable.

LIVE DISPLAY
• All displayed channels on a 12×8 division screen in the scope's colors, about 15–20 frames per second.
• Markers for each channel's 0 V level, the trigger level and the trigger point. Drag them with the mouse to change the offset, the trigger level and the horizontal position.
• Hover over the screen to read the time and the voltage of every channel at that point.

MEASUREMENTS
• Frequency, period, Vpp, amplitude, Vmax, Vmin, mean, RMS, duty cycle, rise and fall time for each enabled channel, in one table.

CURSORS
• Two time cursors with ΔT, 1/ΔT and every channel's voltage at each cursor.
• Two voltage cursors with ΔV on a chosen channel.

SCOPE CONTROL
• Channels on/off, volts/div, offset, DC/AC/GND coupling.
• Time/div slider over the 1-2-5 steps, horizontal position.
• Trigger source, slope, level, sweep mode and 50 %.
• Run/Stop, Single and Auto Scale, with keyboard shortcuts.

NAMES AND EXPORT
• Give channels names such as "Clock" or "VCC"; they appear on the screen, in the measurements and in exported files.
• Save the waveform data as CSV, save the screen as PNG, or copy the screen image to paste it straight into a chat or a document. The image includes the scales, the instrument and the capture time.

DEMO MODE
• No scope at hand? The Demo button starts a simulated scope with four signals, so you can try every feature.

REQUIREMENTS
• A Rigol DS1000Z series oscilloscope with a LAN port, connected to the same network as the Mac or straight to it with an Ethernet cable.
• macOS 14 or later, Apple Silicon or Intel.

Rig2Mac is an independent app and is not affiliated with or endorsed by RIGOL Technologies. Rigol is a trademark of its owner.

### Keywords (100)

oscilloscope,scope,waveform,scpi,measurement,cursor,electronics,signal,lab,voltage,frequency,lan

### URLs

- **Support URL**: https://github.com/ashep/rig2mac/issues
- **Marketing URL**: https://github.com/ashep/rig2mac
- **Privacy Policy URL**: https://github.com/ashep/rig2mac/blob/main/docs/privacy.md

### Copyright

2026 Oleksandr Shepetko

### What's New

First release on the Mac App Store.

## App Privacy

- **Data collection**: "No, we do not collect data from this app."

The app talks only to the oscilloscope whose address the user enters. It has no analytics, no accounts and no servers of its own.

## App Review Information

- **Sign-in required**: no.
- **Notes**:

  Rig2Mac is a remote display and control app for Rigol DS1000Z series oscilloscopes (hardware connected over the local network, SCPI on TCP port 5555).

  To review the app without the hardware, click the "Demo" button in the toolbar. It starts a built-in simulated oscilloscope with four signals (1 kHz sine, 1 kHz PWM, 2.5 kHz triangle, 50 Hz), and every feature works with it: the live display, dragging the channel and trigger markers, measurements, cursors (Cursors panel at the bottom right), the controls on the right, Run/Stop and Single, and export (Scope menu → Save Data, Save Image, Copy Image).

  With a real scope, enter its IP address in the toolbar and click Connect; macOS asks for local network access the first time.

## Screenshots

`docs/appstore/screenshots/*.png`, 1440×900 (an accepted Mac size), taken from the demo mode with the sandboxed test build:

1. `1-overview.png` — three named channels, measurements, controls.
2. `2-cursors.png` — time and voltage cursors with their readout.
3. `3-edge.png` — a single capture zoomed in on a PWM edge (5 µs/div, trigger on CH2 at 50 %), time cursors and the rise time.

The app icon comes from the uploaded build (`Resources/AppIcon.icns`); App Store Connect has no separate icon upload for Mac apps.
