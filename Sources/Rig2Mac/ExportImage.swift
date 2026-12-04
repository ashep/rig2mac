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

/// "CH1 500.0 mV/div DC" in the channel color, framed like on the scope.
struct ChannelChip: View {
    var channel: Int
    var settings: ChannelSettings

    var body: some View {
        HStack(spacing: 6) {
            Text("CH\(channel)").bold()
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
    var instrument: String
    var date: Date

    var body: some View {
        VStack(spacing: 10) {
            ScopeScreen(settings: settings, waveforms: waveforms, placeholder: nil, cursors: cursors)
            HStack(spacing: 8) {
                ForEach(1...ScopeSettings.channelCount, id: \.self) { ch in
                    if settings.channel(ch).display {
                        ChannelChip(channel: ch, settings: settings.channel(ch))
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
