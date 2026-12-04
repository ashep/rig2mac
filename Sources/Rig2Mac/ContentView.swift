import ScopeCore
import SwiftUI

struct ContentView: View {
    @Environment(ScopeModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 10) {
                ScopeScreen(
                    settings: model.settings, waveforms: model.waveforms, placeholder: placeholder,
                    onTriggerLevel: model.isConnected ? { model.setTriggerLevel($0) } : nil,
                    onTimeOffset: model.isConnected ? { model.setTimeOffset($0) } : nil,
                    onChannelOffset: model.isConnected ? { model.setOffset($0, $1) } : nil,
                    cursors: model.cursors,
                    onCursors: { model.cursors = $0 })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                StatusStrip()
                MeasurementsTable()
            }
            .padding(12)
            Divider()
            ControlsPanel()
                .frame(width: 300)
        }
        .toolbar { ConnectionToolbar() }
        .navigationTitle(model.isConnected ? "Rig2Mac — \(model.modelName)" : "Rig2Mac")
    }

    private var placeholder: String? {
        switch model.link {
        case .disconnected: return "Enter the scope's IP address and press Connect"
        case .connecting: return "Connecting…"
        case .failed(let why): return why
        case .connected:
            return model.settings.channels.contains(where: \.display) ? nil : "All channels are off"
        }
    }
}

// MARK: - Toolbar

struct ConnectionToolbar: ToolbarContent {
    @Environment(ScopeModel.self) private var model

    var body: some ToolbarContent {
        @Bindable var model = model
        ToolbarItemGroup(placement: .navigation) {
            TextField("Scope IP", text: $model.host)
                .textFieldStyle(.roundedBorder)
                .frame(width: 150)
                .disabled(model.isActive)
                .onSubmit { model.connect() }
            if model.isActive {
                Button("Disconnect", systemImage: "bolt.horizontal.circle") { model.disconnect() }
            } else {
                Button("Connect", systemImage: "bolt.horizontal") { model.connect() }
                Button("Demo", systemImage: "waveform") { model.connectDemo() }
                    .help("Simulated scope, no hardware needed")
            }
            LinkBadge()
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button(model.isRunning ? "Stop" : "Run", systemImage: model.isRunning ? "stop.fill" : "play.fill") {
                model.runStop()
            }
            .labelStyle(.titleAndIcon)
            .help(model.isSingleMode && !model.isRunning
                  ? "Return to continuous capture (⌘R)"
                  : "Run/Stop (⌘R)")
            .disabled(!model.isConnected)
            Button("Single", systemImage: "1.circle") { model.single() }
                .labelStyle(.titleAndIcon)
                .foregroundStyle(model.isSingleMode ? Color.orange : Color.primary)
                .help("Capture one frame and stop (⌘T). Press again for the next frame; Run returns to continuous capture.")
                .disabled(!model.isConnected)
            Button("Auto", systemImage: "wand.and.stars") { model.autoScale() }
                .labelStyle(.titleAndIcon)
                .help("Auto scale (AUTO)")
                .disabled(!model.isConnected)
            Menu("Save", systemImage: "square.and.arrow.down") {
                Button("Data (CSV)…") { model.exportCSV() }
                Button("Image (PNG)…") { model.exportPNG() }
            }
            .disabled(model.waveforms.isEmpty)
        }
    }
}

struct LinkBadge: View {
    @Environment(ScopeModel.self) private var model

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.callout).lineLimit(1)
        }
        .frame(maxWidth: 260, alignment: .leading)
        .help(model.identity.isEmpty ? text : model.identity)
    }

    private var color: Color {
        switch model.link {
        case .connected: return .green
        case .connecting: return .yellow
        case .failed: return .red
        case .disconnected: return .gray
        }
    }

    private var text: String {
        switch model.link {
        case .connected: return model.modelName
        case .connecting: return "Connecting…"
        case .failed(let why): return why
        case .disconnected: return "Not connected"
        }
    }
}

// MARK: - Status strip below the screen

struct StatusStrip: View {
    @Environment(ScopeModel.self) private var model

    var body: some View {
        let s = model.settings
        HStack(spacing: 8) {
            ForEach(1...ScopeSettings.channelCount, id: \.self) { ch in
                let c = s.channel(ch)
                HStack(spacing: 6) {
                    Text("CH\(ch)").bold()
                    Text("\(SI.format(c.scale, "V", digits: 3))/div")
                    Text(c.coupling).foregroundStyle(.secondary)
                }
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(c.display ? Color.channel(ch) : .secondary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(c.display ? Color.channel(ch) : .secondary.opacity(0.4)))
                .opacity(c.display ? 1 : 0.5)
            }
            Spacer(minLength: 8)
            Text("H \(SI.format(s.timeScale, "s", digits: 3))/div")
            Text("▸ \(SI.format(s.timeOffset, "s", digits: 3))").foregroundStyle(.secondary)
            TriggerBadge(status: model.triggerStatus)
            Text(triggerText(s.trigger)).foregroundStyle(Color.trigger)
            if model.isConnected {
                Text(String(format: "%.0f fps", model.framesPerSecond))
                    .foregroundStyle(.tertiary)
                    .help("Frames per second")
            }
        }
        .font(.system(size: 12, design: .monospaced))
    }

    private func triggerText(_ t: TriggerSettings) -> String {
        let slope = ["POS": "↑", "NEG": "↓", "RFAL": "↕"][t.slope] ?? t.slope
        let src = t.source > 0 ? "CH\(t.source)" : "—"
        let sweep = ["AUTO": "Auto", "NORM": "Normal", "SING": "Single"][t.sweep] ?? t.sweep
        return "T \(src) \(slope) \(SI.format(t.level, "V", digits: 3)) \(sweep)"
    }
}

struct TriggerBadge: View {
    var status: TriggerStatus

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.85), in: RoundedRectangle(cornerRadius: 4))
            .foregroundStyle(.black)
    }

    private var label: String {
        switch status {
        case .triggered: return "T'D"
        case .waiting: return "WAIT"
        case .running: return "RUN"
        case .auto: return "AUTO"
        case .stopped: return "STOP"
        case .unknown: return "—"
        }
    }

    private var color: Color {
        switch status {
        case .triggered, .running: return .green
        case .waiting: return .orange
        case .auto: return .cyan
        case .stopped: return .red
        case .unknown: return .gray
        }
    }
}
