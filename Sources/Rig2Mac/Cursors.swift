import ScopeCore
import SwiftUI

/// Manual measurement cursors, kept in physical units (seconds and volts) so they stay on the
/// signal when the scope is panned. Computed by the app; the scope's own cursors are not used.
/// Saved in UserDefaults, so the cursors come back after a restart.
struct Cursors: Equatable, Codable {
    enum Mode: String, CaseIterable, Identifiable, Codable {
        case off = "Off", time = "Time", voltage = "Volts", both = "Both"
        var id: String { rawValue }
        var showsTime: Bool { self == .time || self == .both }
        var showsVoltage: Bool { self == .voltage || self == .both }
    }

    enum Line: Hashable { case timeA, timeB, voltA, voltB }

    var mode: Mode = .off
    /// Channel the voltage cursors are measured on.
    var source = 1
    var timeA = 0.0
    var timeB = 0.0
    var voltA = 0.0
    var voltB = 0.0

    var deltaTime: Double { timeB - timeA }
    var deltaVolts: Double { voltB - voltA }

    /// Puts the time cursors 3 divisions left and right of the screen center.
    mutating func placeTime(_ s: ScopeSettings) {
        timeA = s.timeOffset - 3 * s.timeScale
        timeB = s.timeOffset + 3 * s.timeScale
    }

    /// Puts the voltage cursors 2 divisions above and below the screen center.
    mutating func placeVoltage(_ s: ScopeSettings) {
        let c = s.channel(source)
        voltA = 2 * c.scale - c.offset
        voltB = -2 * c.scale - c.offset
    }

    subscript(line: Line) -> Double {
        get {
            switch line {
            case .timeA: return timeA
            case .timeB: return timeB
            case .voltA: return voltA
            case .voltB: return voltB
            }
        }
        set {
            switch line {
            case .timeA: timeA = newValue
            case .timeB: timeB = newValue
            case .voltA: voltA = newValue
            case .voltB: voltB = newValue
            }
        }
    }
}

extension Color {
    static let timeCursor = Color(red: 0.78, green: 0.62, blue: 1.0)
}

struct CursorControls: View {
    @Environment(ScopeModel.self) private var model

    var body: some View {
        let c = model.cursors
        GroupBox {
            VStack(spacing: 8) {
                Picker("Cursors", selection: Binding(get: { c.mode }, set: { model.setCursorMode($0) })) {
                    ForEach(Cursors.Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                HStack {
                    Picker("Volts on", selection: Binding(get: { c.source }, set: { model.setCursorSource($0) })) {
                        ForEach(1...ScopeSettings.channelCount, id: \.self) { Text("CH\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .disabled(!c.mode.showsVoltage)
                    Button("Reset") { model.resetCursors() }
                        .help("Put the cursors back on screen")
                        .disabled(c.mode == .off)
                }
            }
            .controlSize(.small)
            .labelsHidden()
        } label: {
            Text("Cursors").bold().foregroundStyle(Color.timeCursor)
        }
    }
}

/// Cursor values shown in the top-right corner of the screen.
struct CursorReadout: View {
    var cursors: Cursors
    var waveforms: [Int: Waveform]
    var names = ChannelNames()

    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 2) {
            GridRow {
                Text("").gridColumnAlignment(.leading)
                Text("A")
                Text("B")
                Text("Δ")
            }
            .foregroundStyle(.secondary)
            if cursors.mode.showsTime {
                row("Time", cursors.timeA, cursors.timeB, unit: "s", color: .timeCursor)
                GridRow {
                    Text("1/ΔT")
                    Text("").gridCellColumns(2)
                    Text(cursors.deltaTime == 0 ? "—" : SI.format(1 / abs(cursors.deltaTime), "Hz"))
                }
                .foregroundStyle(Color.timeCursor)
                ForEach(waveforms.keys.sorted(), id: \.self) { ch in
                    row(names.label(ch), waveforms[ch]?.value(atTime: cursors.timeA),
                        waveforms[ch]?.value(atTime: cursors.timeB), unit: "V", color: .channel(ch))
                }
            }
            if cursors.mode.showsVoltage {
                row("\(names.label(cursors.source)) ↕", cursors.voltA, cursors.voltB, unit: "V", color: .channel(cursors.source))
            }
        }
        .font(.system(size: 11, design: .monospaced))
        .padding(6)
        .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 5))
    }

    /// One row: label, value at A, value at B, B − A.
    private func row(_ label: String, _ a: Double?, _ b: Double?, unit: String, color: Color) -> some View {
        GridRow {
            Text(label)
            Text(SI.format(a, unit))
            Text(SI.format(b, unit))
            Text(SI.format(a.flatMap { a in b.map { $0 - a } }, unit))
        }
        .foregroundStyle(color)
    }
}
