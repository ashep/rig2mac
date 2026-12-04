import AppKit
import Foundation
import Observation
import ScopeCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class ScopeModel {
    enum Link: Equatable {
        case disconnected, connecting, connected
        case failed(String)
    }

    private struct PendingCommand {
        var text: String
        /// How long to wait after the command (AUTO takes a few seconds).
        var settle: Duration = .zero
    }

    var host: String = UserDefaults.standard.string(forKey: "scopeHost") ?? "192.168.1.100" {
        didSet { UserDefaults.standard.set(host, forKey: "scopeHost") }
    }

    private(set) var link: Link = .disconnected
    private(set) var identity = ""
    private(set) var isDemo = false
    private(set) var settings = ScopeSettings.initial
    private(set) var triggerStatus: TriggerStatus = .unknown
    private(set) var waveforms: [Int: Waveform] = [:]
    private(set) var measurements: [Int: Measurements] = [:]
    private(set) var framesPerSecond = 0.0
    /// Short confirmation shown in the status line for a couple of seconds ("Image copied").
    private(set) var notice: String?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    /// Cursor mode, channel and positions; saved so they survive a restart.
    var cursors: Cursors = ScopeModel.load("cursors") ?? Cursors() {
        didSet { if cursors != oldValue { Self.save(cursors, "cursors") } }
    }
    /// Names the user gave the channels; saved so they survive a restart.
    var channelNames: ChannelNames = ScopeModel.load("channelNames") ?? ChannelNames() {
        didSet { if channelNames != oldValue { Self.save(channelNames, "channelNames") } }
    }

    @ObservationIgnored private var device: (any ScopeDevice)?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var pending: [PendingCommand] = []
    @ObservationIgnored private var settingsDirty = true
    /// Sweep mode to return to when leaving single mode.
    @ObservationIgnored private var sweepBeforeSingle = "AUTO"

    var isActive: Bool { link == .connecting || link == .connected }
    var isConnected: Bool { link == .connected }
    var isRunning: Bool { triggerStatus != .stopped }
    var isSingleMode: Bool { settings.trigger.sweep == "SING" }

    /// Short model name from *IDN?: "DS1104Z".
    var modelName: String {
        let parts = identity.split(separator: ",")
        return parts.count > 1 ? String(parts[1]) : identity
    }

    // MARK: - Connection

    func connect() {
        let host = self.host.trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty else { return }
        start(demo: false) { try await RigolScope.connect(host: host) }
    }

    func connectDemo() {
        start(demo: true) { DemoScope() }
    }

    func disconnect() {
        generation += 1
        loop?.cancel()
        loop = nil
        if let device { Task { await device.close() } }
        device = nil
        pending.removeAll()
        link = .disconnected
        identity = ""
        triggerStatus = .unknown
        waveforms = [:]
        measurements = [:]
        framesPerSecond = 0
    }

    private func start(demo: Bool, make: @escaping () async throws -> any ScopeDevice) {
        disconnect()
        let gen = generation
        isDemo = demo
        link = .connecting
        loop = Task {
            do {
                let dev = try await make()
                let idn = try await dev.identify()
                guard gen == generation, !Task.isCancelled else {
                    await dev.close()
                    return
                }
                device = dev
                identity = idn
                settingsDirty = true
                link = .connected
                await run(dev, generation: gen)
            } catch {
                if gen == generation { link = .failed(error.localizedDescription) }
            }
        }
    }

    // MARK: - Polling loop

    private func run(_ dev: any ScopeDevice, generation gen: Int) async {
        var lastSettings = Date.distantPast
        var frames = 0
        var fpsWindow = Date()
        while !Task.isCancelled, gen == generation {
            do {
                let commands = pending
                pending.removeAll()
                for c in commands {
                    try await dev.send(c.text)
                    if c.settle > .zero { try await Task.sleep(for: c.settle) }
                }
                if !commands.isEmpty { settingsDirty = true }

                if settingsDirty || Date().timeIntervalSince(lastSettings) > 2 {
                    settingsDirty = false
                    let fresh = try await dev.readSettings()
                    lastSettings = Date()
                    // The user may have changed something during the read — do not overwrite it.
                    if pending.isEmpty { settings = fresh } else { settingsDirty = true }
                }

                let status = try await dev.readTriggerStatus()
                var fresh: [Int: Waveform] = [:]
                for ch in 1...ScopeSettings.channelCount where settings.channel(ch).display {
                    fresh[ch] = try await dev.readWaveform(channel: ch)
                }
                guard gen == generation else { break }
                triggerStatus = status
                waveforms = fresh
                measurements = fresh.compactMapValues(Measurements.compute)

                frames += 1
                let elapsed = Date().timeIntervalSince(fpsWindow)
                if elapsed >= 1 {
                    framesPerSecond = Double(frames) / elapsed
                    frames = 0
                    fpsWindow = Date()
                }
                try await Task.sleep(for: .milliseconds(status == .stopped ? 300 : 15))
            } catch is CancellationError {
                break
            } catch {
                if gen == generation {
                    link = .failed(error.localizedDescription)
                    device = nil
                    triggerStatus = .unknown
                }
                await dev.close()
                break
            }
        }
    }

    /// Queues a command for the polling loop. With `coalesce`, a queued command with the same
    /// header is replaced instead of appended, so dragging a marker sends only the latest value.
    private func enqueue(_ text: String, settle: Duration = .zero, coalesce: Bool = false) {
        guard isConnected else { return }
        let command = PendingCommand(text: text, settle: settle)
        if coalesce {
            let header = text.split(separator: " ").first
            if let i = pending.lastIndex(where: { $0.text.split(separator: " ").first == header }) {
                pending[i] = command
                return
            }
        }
        pending.append(command)
    }

    // MARK: - Controls

    /// Stops a running scope, or starts continuous capture. In single mode the scope would
    /// capture one more frame and stop again, so Run first returns to the previous sweep mode.
    func runStop() {
        if isRunning {
            enqueue(":STOP")
            return
        }
        if isSingleMode { setSweep(sweepBeforeSingle) } else { enqueue(":RUN") }
    }

    /// Arms the scope for one capture; it stops after the next trigger. Press again for the next frame.
    func single() {
        if !isSingleMode { sweepBeforeSingle = settings.trigger.sweep }
        settings.trigger.sweep = "SING"
        enqueue(":SING")
    }
    func autoScale() { enqueue(":AUT", settle: .seconds(4)) }

    func setDisplay(_ ch: Int, _ on: Bool) {
        settings.channels[ch - 1].display = on
        enqueue(":CHAN\(ch):DISP \(on ? 1 : 0)")
    }

    func stepScale(_ ch: Int, up: Bool) {
        let c = settings.channel(ch)
        let value = Steps125.step(c.scale, up: up, min: 1e-3 * c.probe, max: 10 * c.probe)
        settings.channels[ch - 1].scale = value
        enqueue(":CHAN\(ch):SCAL \(SCPI.number(value))")
    }

    func nudgeOffset(_ ch: Int, divisions: Double) {
        let c = settings.channel(ch)
        setOffset(ch, c.offset + divisions * c.scale)
    }

    func setOffset(_ ch: Int, _ value: Double) {
        settings.channels[ch - 1].offset = value
        enqueue(":CHAN\(ch):OFFS \(SCPI.number(value))", coalesce: true)
    }

    func setCoupling(_ ch: Int, _ coupling: String) {
        settings.channels[ch - 1].coupling = coupling
        enqueue(":CHAN\(ch):COUP \(coupling)")
    }

    /// Time/div values the scope accepts in the main timebase (1-2-5 from 5 ns to 50 s).
    static let timeScales = Steps125.values(from: 5e-9, to: 50)

    /// Called on every slider move; coalesced so only the latest value is sent.
    func setTimeScale(_ value: Double) {
        guard value != settings.timeScale else { return }
        settings.timeScale = value
        enqueue(":TIM:MAIN:SCAL \(SCPI.number(value))", coalesce: true)
    }

    func nudgeTimeOffset(divisions: Double) {
        setTimeOffset(settings.timeOffset + divisions * settings.timeScale)
    }

    func setTimeOffset(_ value: Double) {
        settings.timeOffset = value
        enqueue(":TIM:MAIN:OFFS \(SCPI.number(value))", coalesce: true)
    }

    func setTriggerSource(_ ch: Int) {
        settings.trigger.source = ch
        enqueue(":TRIG:EDGE:SOUR CHAN\(ch)")
    }

    func nudgeTriggerLevel(divisions: Double) {
        let src = settings.trigger.source
        let scale = (1...4).contains(src) ? settings.channel(src).scale : 1
        setTriggerLevel(settings.trigger.level + divisions * scale)
    }

    func setTriggerLevel(_ value: Double) {
        settings.trigger.level = value
        enqueue(":TRIG:EDGE:LEV \(SCPI.number(value))", coalesce: true)
    }

    /// Sets the trigger level to the middle of the source signal.
    func triggerAtFiftyPercent() {
        let src = settings.trigger.source
        guard let m = measurements[src] else { return }
        setTriggerLevel((m.top + m.base) / 2)
    }

    func setTriggerSlope(_ slope: String) {
        settings.trigger.slope = slope
        enqueue(":TRIG:EDGE:SLOP \(slope)")
    }

    func setSweep(_ sweep: String) {
        if sweep == "SING" {
            single()
            return
        }
        let leavingSingle = isSingleMode
        settings.trigger.sweep = sweep
        enqueue(":TRIG:SWE \(sweep)")
        // After a single capture the scope is stopped; leaving single mode means "capture continuously".
        if leavingSingle { enqueue(":RUN") }
    }

    // MARK: - Cursors

    func setCursorMode(_ mode: Cursors.Mode) {
        let old = cursors.mode
        cursors.mode = mode
        if mode.showsTime && !old.showsTime { cursors.placeTime(settings) }
        if mode.showsVoltage && !old.showsVoltage { cursors.placeVoltage(settings) }
    }

    func setCursorSource(_ ch: Int) {
        cursors.source = ch
        cursors.placeVoltage(settings)
    }

    func resetCursors() {
        cursors.placeTime(settings)
        cursors.placeVoltage(settings)
    }

    // MARK: - Saved preferences

    private static func load<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private static func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }

    // MARK: - Export

    private var timestamp: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return f.string(from: Date())
    }

    func exportCSV() {
        let channels = waveforms.keys.sorted()
        guard let first = channels.first.flatMap({ waveforms[$0] }) else { return }
        var text = "time_s," + channels.map { Self.csvField("\(channelNames.label($0))_V") }.joined(separator: ",") + "\n"
        for i in first.samples.indices {
            var row = [String(format: "%.9e", first.time(at: i))]
            for ch in channels {
                let s = waveforms[ch]!.samples
                row.append(i < s.count ? String(format: "%.6g", s[i]) : "")
            }
            text += row.joined(separator: ",") + "\n"
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "rigol_\(timestamp).csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Quotes a CSV field when it contains a comma, quote or line break.
    private static func csvField(_ text: String) -> String {
        guard text.contains(where: { ",\"\n\r".contains($0) }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// The scope screen (traces, markers, cursors) with the scales, instrument and time below it,
    /// rendered at 2× as PNG.
    private func renderScreenPNG() -> (png: Data, tiff: Data?)? {
        let view = ExportImage(
            settings: settings, waveforms: waveforms, cursors: cursors, names: channelNames,
            instrument: identity.isEmpty ? "Rig2Mac" : identity, date: Date())
            .frame(width: 1200, height: 900)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let cg = renderer.cgImage else { return nil }
        let rep = NSBitmapImageRep(cgImage: cg)
        guard let png = rep.representation(using: .png, properties: [:]) else { return nil }
        return (png, rep.tiffRepresentation)
    }

    /// Puts the screen image on the clipboard as PNG (plus TIFF for apps that only read TIFF).
    func copyImage() {
        guard let image = renderScreenPNG() else { return }
        let item = NSPasteboardItem()
        item.setData(image.png, forType: .png)
        if let tiff = image.tiff { item.setData(tiff, forType: .tiff) }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([item])
        showNotice("Image copied")
    }

    private func showNotice(_ text: String) {
        notice = text
        noticeTask?.cancel()
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { notice = nil }
        }
    }

    func exportPNG() {
        guard let data = renderScreenPNG()?.png else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "rigol_\(timestamp).png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? data.write(to: url)
    }
}
