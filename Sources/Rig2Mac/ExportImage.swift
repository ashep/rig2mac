import ScopeCore
import SwiftUI

extension TriggerSettings {
    /// "T CH1 ↑ 200.0 mV Auto"
    var summary: String {
        let slopeMark = ["POS": "↑", "NEG": "↓", "RFAL": "↕"][slope] ?? slope
        let src = source > 0 ? "CH\(source)" : "—"
        let sweepName = ["AUTO": "Auto", "NORM": "Normal", "SING": "Single"][sweep] ?? sweep
        return "T \(src) \(slopeMark) \(SI.format(level, "V", digits: 3)) \(sweepName)"
    }
}

/// Names the user gave the channels ("Clock", "VCC"). App-side only, saved in UserDefaults;
/// shown next to "CH1" on the screen, in the status line, tables, cursor readout, image and CSV.
struct ChannelNames: Equatable, Codable {
    static let maxLength = 16
    private var names = [String](repeating: "", count: ScopeSettings.channelCount)

    subscript(channel: Int) -> String {
        get { names.indices.contains(channel - 1) ? names[channel - 1] : "" }
        set {
            guard names.indices.contains(channel - 1) else { return }
            names[channel - 1] = String(newValue.prefix(Self.maxLength))
        }
    }

    /// The name without surrounding spaces; empty when the channel has no name.
    func name(_ channel: Int) -> String { self[channel].trimmingCharacters(in: .whitespaces) }

    /// "CH1 (Clock)", or "CH1" when the channel has no name.
    func label(_ channel: Int) -> String {
        let n = name(channel)
        return n.isEmpty ? "CH\(channel)" : "CH\(channel) (\(n))"
    }
}

/// "CH1 (Clock) 500.0 mV/div DC" in the channel color, framed like on the scope.
struct ChannelChip: View {
    var channel: Int
    var settings: ChannelSettings
    var name = ""

    var body: some View {
        HStack(spacing: 6) {
            Text("CH\(channel)").bold()
            if !name.isEmpty { Text("(\(name))").lineLimit(1) }
            Text("\(SI.format(settings.scale, "V", digits: 3))/div")
            Text(settings.coupling).opacity(0.7)
        }
        .foregroundStyle(settings.display ? Color.channel(channel) : .secondary)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .overlay(RoundedRectangle(cornerRadius: 5)
            .stroke(settings.display ? Color.channel(channel) : .secondary.opacity(0.4)))
        .opacity(settings.display ? 1 : 0.5)
    }
}

/// The image used for "Save Image" and "Copy Image": the scope screen plus the scales
/// (volts/div of each shown channel, time/div, position, trigger), the instrument and the time,
/// so the picture can be read on its own.
struct ExportImage: View {
    var settings: ScopeSettings
    var waveforms: [Int: Waveform]
    var cursors: Cursors
    var names: ChannelNames
    var instrument: String
    var date: Date

    var body: some View {
        VStack(spacing: 10) {
            ScopeScreen(settings: settings, waveforms: waveforms, placeholder: nil, cursors: cursors, names: names)
            HStack(spacing: 8) {
                ForEach(1...ScopeSettings.channelCount, id: \.self) { ch in
                    if settings.channel(ch).display {
                        ChannelChip(channel: ch, settings: settings.channel(ch), name: names.name(ch))
                    }
                }
                Spacer(minLength: 12)
                Text("H \(SI.format(settings.timeScale, "s", digits: 3))/div")
                    .foregroundStyle(.white)
                Text("▸ \(SI.format(settings.timeOffset, "s", digits: 3))")
                    .foregroundStyle(.white.opacity(0.6))
                Text(settings.trigger.summary)
                    .foregroundStyle(Color.trigger)
            }
            .font(.system(size: 14, design: .monospaced))
            HStack {
                Text(instrument)
                Spacer()
                Text(date.formatted(date: .numeric, time: .standard))
            }
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(.white.opacity(0.5))
        }
        .padding(14)
        .background(Color(white: 0.08))
        .environment(\.colorScheme, .dark)
    }
}
