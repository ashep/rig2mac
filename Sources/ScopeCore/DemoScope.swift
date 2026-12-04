import Foundation

/// Simulated DS1104Z: generates signals and understands the commands the app sends.
/// Lets you try the interface without hardware.
public actor DemoScope: ScopeDevice {
    private struct Signal {
        var frequency: Double
        /// Value at phase 0..<1.
        var shape: @Sendable (Double) -> Double
    }

    private let signals: [Signal] = [
        // CH1: 1 kHz sine, 2 Vpp.
        Signal(frequency: 1_000) { sin(2 * .pi * $0) },
        // CH2: 1 kHz PWM, 30 %, 0…3.3 V, edges 1 % of the period.
        Signal(frequency: 1_000) { p in
            let r = 0.01, duty = 0.3
            let v: Double
            if p < r { v = p / r } else if p < duty { v = 1 } else if p < duty + r { v = 1 - (p - duty) / r } else { v = 0 }
            return 3.3 * v
        },
        // CH3: 2.5 kHz triangle, ±0.8 V.
        Signal(frequency: 2_500) { p in 0.8 * (4 * abs(p - 0.5) - 1) },
        // CH4: 50 Hz "mains" with a third harmonic.
        Signal(frequency: 50) { p in 2 * (sin(2 * .pi * p) + 0.3 * sin(6 * .pi * p)) },
    ]

    private var settings: ScopeSettings
    private var running = true
    private var status: TriggerStatus = .triggered
    private var frame = 0
    private var acquisitionTime: Double = 0
    private var captured: [Int: Waveform] = [:]
    private let started = Date()

    public init() {
        settings = ScopeSettings(
            channels: [
                ChannelSettings(display: true, scale: 0.5, offset: 1.0, coupling: "DC", probe: 10),
                ChannelSettings(display: true, scale: 1.0, offset: -3.0, coupling: "DC", probe: 10),
                ChannelSettings(display: false, scale: 0.5, offset: -1.2, coupling: "DC", probe: 10),
                ChannelSettings(display: false, scale: 1.0, offset: 0, coupling: "DC", probe: 10),
            ],
            timeScale: 200e-6, timeOffset: 0,
            trigger: TriggerSettings(source: 1, level: 0.2, slope: "POS", sweep: "AUTO"))
    }

    public func identify() async throws -> String {
        "RIGOL TECHNOLOGIES,DS1104Z (demo),DEMO0000000001,00.04.05"
    }

    public func readSettings() async throws -> ScopeSettings {
        try await Task.sleep(for: .milliseconds(15))
        return settings
    }

    public func readTriggerStatus() async throws -> TriggerStatus {
        if running { acquire() }
        return running ? status : .stopped
    }

    public func readWaveform(channel: Int) async throws -> Waveform {
        try await Task.sleep(for: .milliseconds(3))
        if let w = captured[channel], !running || status == .waiting { return w }
        let w = generate(channel: channel)
        captured[channel] = w
        return w
    }

    public func close() async {}

    // MARK: - Acquisition

    /// New "frame": find the moment the trigger fires.
    private func acquire() {
        frame += 1
        let trig = settings.trigger
        if trig.source >= 1, let t = triggerTime(source: trig.source, level: trig.level, slope: trig.slope) {
            acquisitionTime = t
            status = .triggered
            captured.removeAll()
            if trig.sweep == "SING" { running = false }
        } else if trig.sweep == "AUTO" {
            acquisitionTime = Date().timeIntervalSince(started)
            status = .auto
            captured.removeAll()
        } else {
            status = .waiting
        }
    }

    /// Absolute time of the level crossing in the next period of the source.
    private func triggerTime(source: Int, level: Double, slope: String) -> Double? {
        let sig = signals[source - 1]
        let steps = 2000
        var prev = sig.shape(0)
        for i in 1...steps {
            let p = Double(i) / Double(steps)
            let v = sig.shape(p.truncatingRemainder(dividingBy: 1))
            let up = prev < level && v >= level
            let down = prev > level && v <= level
            if (slope == "POS" && up) || (slope == "NEG" && down) || (slope == "RFAL" && (up || down)) {
                return (Double(frame) + p) / sig.frequency
            }
            prev = v
        }
        return nil
    }

    private func generate(channel: Int) -> Waveform {
        let ch = settings.channel(channel)
        let sig = signals[channel - 1]
        let points = 1200
        let dx = settings.timeScale * ScopeSettings.horizontalDivisions / Double(points)
        let x0 = settings.timeOffset - settings.timeScale * ScopeSettings.horizontalDivisions / 2
        let lsb = ch.scale / 25 // 8 bits over 10 divisions, as on DS1000Z
        var samples = [Double](repeating: 0, count: points)
        for i in 0..<points {
            let t = acquisitionTime + x0 + Double(i) * dx
            var phase = (t * sig.frequency).truncatingRemainder(dividingBy: 1)
            if phase < 0 { phase += 1 }
            var v = sig.shape(phase)
            if ch.coupling == "AC" { v -= acMean(channel) }
            if ch.coupling == "GND" { v = 0 }
            v += (Double.random(in: -1...1) + Double.random(in: -1...1)) * 0.6 * lsb
            let code = max(-127, min(127, ((v + ch.offset) / lsb).rounded()))
            samples[i] = code * lsb - ch.offset
        }
        return Waveform(channel: channel, xIncrement: dx, xOrigin: x0, samples: samples)
    }

    private func acMean(_ channel: Int) -> Double {
        let sig = signals[channel - 1]
        return (0..<1000).reduce(0) { $0 + sig.shape(Double($1) / 1000) } / 1000
    }

    // MARK: - Commands

    public func send(_ command: String) async throws {
        let parts = command.uppercased().split(separator: " ", maxSplits: 1).map(String.init)
        guard let head = parts.first else { return }
        let arg = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        let number = Double(arg)

        switch head {
        case ":RUN": running = true
        case ":STOP": running = false
        case ":SING":
            settings.trigger.sweep = "SING"
            running = true
        case ":AUT":
            try await Task.sleep(for: .milliseconds(800))
            settings = DemoScope().settingsSnapshot
            running = true
        case ":TIM:MAIN:SCAL": if let number { settings.timeScale = number }
        case ":TIM:MAIN:OFFS": if let number { settings.timeOffset = number }
        case ":TRIG:EDGE:SOUR":
            if arg.hasPrefix("CHAN"), let n = Int(arg.dropFirst(4)) { settings.trigger.source = n }
        case ":TRIG:EDGE:LEV": if let number { settings.trigger.level = number }
        case ":TRIG:EDGE:SLOP": settings.trigger.slope = arg
        case ":TRIG:SWE":
            // Like the real scope, changing the sweep does not start a stopped acquisition.
            settings.trigger.sweep = arg
        default:
            if head.hasPrefix(":CHAN"), let n = Int(String(head.dropFirst(5).prefix(1))), (1...4).contains(n) {
                let field = head.dropFirst(7)
                switch field {
                case "DISP": settings.channels[n - 1].display = arg == "1" || arg == "ON"
                case "SCAL": if let number { settings.channels[n - 1].scale = number }
                case "OFFS": if let number { settings.channels[n - 1].offset = number }
                case "COUP": settings.channels[n - 1].coupling = arg
                default: break
                }
            }
        }
        captured.removeAll()
    }

    private nonisolated var settingsSnapshot: ScopeSettings {
        ScopeSettings(
            channels: [
                ChannelSettings(display: true, scale: 0.5, offset: 1.0, coupling: "DC", probe: 10),
                ChannelSettings(display: true, scale: 1.0, offset: -3.0, coupling: "DC", probe: 10),
                ChannelSettings(display: true, scale: 0.5, offset: -1.2, coupling: "DC", probe: 10),
                ChannelSettings(display: false, scale: 1.0, offset: 0, coupling: "DC", probe: 10),
            ],
            timeScale: 200e-6, timeOffset: 0,
            trigger: TriggerSettings(source: 1, level: 0.2, slope: "POS", sweep: "AUTO"))
    }
}
