import ScopeCore
import SwiftUI

struct ControlsPanel: View {
    @Environment(ScopeModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(1...ScopeSettings.channelCount, id: \.self) { ch in
                    ChannelControls(channel: ch)
                }
                HorizontalControls()
                TriggerControls()
                CursorControls()
            }
            .padding(12)
            .disabled(!model.isConnected)
        }
        .background(.background.secondary)
    }
}

/// A row: "title  [−] value [+] [⟲]".
struct StepRow: View {
    var title: String
    var value: String
    var minus: () -> Void
    var plus: () -> Void
    var reset: (() -> Void)?

    var body: some View {
        HStack(spacing: 4) {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Button(action: minus) { Image(systemName: "minus") }
            Text(value)
                .monospacedDigit()
                .frame(width: 82)
                .lineLimit(1)
            Button(action: plus) { Image(systemName: "plus") }
            if let reset {
                Button(action: reset) { Image(systemName: "arrow.counterclockwise") }
                    .help("Reset to 0")
            } else {
                Color.clear.frame(width: 24, height: 1)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }
}

struct ChannelControls: View {
    @Environment(ScopeModel.self) private var model
    var channel: Int

    var body: some View {
        let c = model.settings.channel(channel)
        GroupBox {
            VStack(spacing: 6) {
                HStack {
                    Text("Name").foregroundStyle(.secondary)
                    Spacer()
                    TextField("e.g. Clock", text: Binding(
                        get: { model.channelNames[channel] },
                        set: { model.channelNames[channel] = $0 }))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 150)
                        .help("Channel name, shown on the screen, in the measurements and in exports")
                }
                .controlSize(.small)
                VStack(spacing: 6) {
                    StepRow(
                        title: "Volts/div", value: SI.format(c.scale, "V", digits: 3),
                        minus: { model.stepScale(channel, up: false) },
                        plus: { model.stepScale(channel, up: true) })
                    StepRow(
                        title: "Offset", value: SI.format(c.offset, "V", digits: 3),
                        minus: { model.nudgeOffset(channel, divisions: -0.5) },
                        plus: { model.nudgeOffset(channel, divisions: 0.5) },
                        reset: { model.setOffset(channel, 0) })
                    Picker("Coupling", selection: Binding(get: { c.coupling }, set: { model.setCoupling(channel, $0) })) {
                        Text("DC").tag("DC")
                        Text("AC").tag("AC")
                        Text("GND").tag("GND")
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                }
                .disabled(!c.display)
                .opacity(c.display ? 1 : 0.5)
            }
        } label: {
            Toggle(isOn: Binding(get: { c.display }, set: { model.setDisplay(channel, $0) })) {
                HStack {
                    Text("CH\(channel)").bold().foregroundStyle(Color.channel(channel))
                    Text("probe \(Int(c.probe))×").font(.caption).foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
        }
    }
}

struct HorizontalControls: View {
    @Environment(ScopeModel.self) private var model

    var body: some View {
        let s = model.settings
        GroupBox {
            VStack(spacing: 6) {
                TimebaseSlider()
                StepRow(
                    title: "Position", value: SI.format(s.timeOffset, "s", digits: 3),
                    minus: { model.nudgeTimeOffset(divisions: -1) },
                    plus: { model.nudgeTimeOffset(divisions: 1) },
                    reset: { model.setTimeOffset(0) })
            }
        } label: {
            Text("Horizontal").bold()
        }
    }
}

/// Time/div as a slider over the 1-2-5 steps (log scale, one position per step).
struct TimebaseSlider: View {
    @Environment(ScopeModel.self) private var model

    var body: some View {
        let scales = ScopeModel.timeScales
        let index = Binding<Double>(
            get: { Double(Steps125.nearestIndex(of: model.settings.timeScale, in: scales)) },
            set: { model.setTimeScale(scales[Int($0.rounded())]) })
        VStack(spacing: 2) {
            HStack {
                Text("Time/div").foregroundStyle(.secondary)
                Spacer()
                Text(SI.format(model.settings.timeScale, "s", digits: 3))
                    .monospacedDigit()
            }
            Slider(value: index, in: 0...Double(scales.count - 1), step: 1) {
                EmptyView()
            } minimumValueLabel: {
                Text(SI.format(scales.first!, "s", digits: 1)).font(.caption2).foregroundStyle(.secondary)
            } maximumValueLabel: {
                Text(SI.format(scales.last!, "s", digits: 1)).font(.caption2).foregroundStyle(.secondary)
            }
            .controlSize(.small)
            .disabled(!model.isConnected)
        }
    }
}

struct TriggerControls: View {
    @Environment(ScopeModel.self) private var model

    var body: some View {
        let t = model.settings.trigger
        GroupBox {
            VStack(spacing: 8) {
                Picker("Source", selection: Binding(get: { t.source }, set: { model.setTriggerSource($0) })) {
                    ForEach(1...ScopeSettings.channelCount, id: \.self) { ch in
                        Text("CH\(ch)").tag(ch)
                    }
                    if t.source == 0 { Text("other").tag(0) }
                }
                .pickerStyle(.segmented)
                Picker("Slope", selection: Binding(get: { t.slope }, set: { model.setTriggerSlope($0) })) {
                    Text("↑ rising").tag("POS")
                    Text("↓ falling").tag("NEG")
                    Text("↕ both").tag("RFAL")
                }
                .pickerStyle(.segmented)
                StepRow(
                    title: "Level", value: SI.format(t.level, "V", digits: 3),
                    minus: { model.nudgeTriggerLevel(divisions: -0.2) },
                    plus: { model.nudgeTriggerLevel(divisions: 0.2) })
                HStack {
                    Picker("Sweep", selection: Binding(get: { t.sweep }, set: { model.setSweep($0) })) {
                        Text("Auto").tag("AUTO")
                        Text("Normal").tag("NORM")
                        Text("Single").tag("SING")
                    }
                    .pickerStyle(.segmented)
                    Button("50 %") { model.triggerAtFiftyPercent() }
                        .controlSize(.small)
                        .help("Set trigger level to the middle of the signal")
                        .disabled(model.measurements[t.source] == nil)
                }
            }
            .controlSize(.small)
            .labelsHidden()
        } label: {
            Text("Trigger").bold().foregroundStyle(Color.trigger)
        }
    }
}
