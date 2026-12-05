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
                    onCursors: { model.cursors = $0 },
                    names: model.channelNames)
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
        // No title in the toolbar: the connection badge already names the instrument.
        // An empty title (rather than removing it) keeps Run/Single/Auto/Save on the right.
        .navigationTitle("")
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
                    .labelStyle(.titleAndIcon)
            } else {
                Button("Connect", systemImage: "bolt.horizontal") { model.connect() }
                    .labelStyle(.titleAndIcon)
                    .help("Connect to the scope at this IP address")
                Button("Demo", systemImage: "waveform") { model.connectDemo() }
                    .labelStyle(.titleAndIcon)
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
                Divider()
                Button("Copy Image to Clipboard") { model.copyImage() }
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
                ChannelChip(channel: ch, settings: s.channel(ch), name: model.channelNames.name(ch))
            }
            Spacer(minLength: 8)
            Text("H \(SI.format(s.timeScale, "s", digits: 3))/div")
            Text("▸ \(SI.format(s.timeOffset, "s", digits: 3))").foregroundStyle(.secondary)
            TriggerBadge(status: model.triggerStatus)
            Text(s.trigger.summary).foregroundStyle(Color.trigger)
            if let notice = model.notice {
                Label(notice, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .transition(.opacity)
            }
            if model.isConnected {
                Text(String(format: "%.0f fps", model.framesPerSecond))
                    .foregroundStyle(.tertiary)
                    .help("Frames per second")
            }
        }
        .font(.system(size: 12, design: .monospaced))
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
