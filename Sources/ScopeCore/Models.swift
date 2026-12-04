import Foundation

/// Settings of one analog channel.
public struct ChannelSettings: Sendable, Equatable {
    public var display: Bool
    /// Volts per division (including the probe ratio).
    public var scale: Double
    /// Vertical offset, V.
    public var offset: Double
    /// DC / AC / GND
    public var coupling: String
    /// Probe ratio (1, 10, ...).
    public var probe: Double

    public init(display: Bool = false, scale: Double = 1, offset: Double = 0, coupling: String = "DC", probe: Double = 1) {
        self.display = display
        self.scale = scale
        self.offset = offset
        self.coupling = coupling
        self.probe = probe
    }
}

public enum TriggerStatus: String, Sendable {
    case triggered = "TD", waiting = "WAIT", running = "RUN", auto = "AUTO", stopped = "STOP", unknown = "?"

    public init(scpi: String) {
        self = TriggerStatus(rawValue: scpi.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()) ?? .unknown
    }
}

public struct TriggerSettings: Sendable, Equatable {
    /// 1...4 — analog channel, 0 — another source (EXT, AC line, digital).
    public var source: Int
    public var level: Double
    /// POS / NEG / RFAL
    public var slope: String
    /// AUTO / NORM / SING
    public var sweep: String

    public init(source: Int = 1, level: Double = 0, slope: String = "POS", sweep: String = "AUTO") {
        self.source = source
        self.level = level
        self.slope = slope
        self.sweep = sweep
    }
}

public struct ScopeSettings: Sendable, Equatable {
    public static let channelCount = 4
    public static let horizontalDivisions = 12.0
    public static let verticalDivisions = 8.0

    public var channels: [ChannelSettings]
    /// Seconds per division.
    public var timeScale: Double
    /// Horizontal offset (time at screen center relative to the trigger), s.
    public var timeOffset: Double
    public var trigger: TriggerSettings

    public init(channels: [ChannelSettings], timeScale: Double, timeOffset: Double, trigger: TriggerSettings) {
        self.channels = channels
        self.timeScale = timeScale
        self.timeOffset = timeOffset
        self.trigger = trigger
    }

    public static let initial = ScopeSettings(
        channels: Array(repeating: ChannelSettings(), count: channelCount),
        timeScale: 1e-3, timeOffset: 0, trigger: TriggerSettings())

    public func channel(_ number: Int) -> ChannelSettings { channels[number - 1] }
}

/// Reply to :WAVeform:PREamble?
/// format,type,points,count,xincrement,xorigin,xreference,yincrement,yorigin,yreference
public struct WaveformPreamble: Sendable, Equatable {
    public var format: Int
    public var type: Int
    public var points: Int
    public var count: Int
    public var xIncrement: Double
    public var xOrigin: Double
    public var xReference: Double
    public var yIncrement: Double
    public var yOrigin: Double
    public var yReference: Double

    public init?(parsing text: String) {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ",")
            .map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count >= 10, !parts.contains(where: { $0 == nil }) else { return nil }
        let v = parts.map { $0! }
        format = Int(v[0]); type = Int(v[1]); points = Int(v[2]); count = Int(v[3])
        xIncrement = v[4]; xOrigin = v[5]; xReference = v[6]
        yIncrement = v[7]; yOrigin = v[8]; yReference = v[9]
    }
}

/// Waveform of one channel, in volts.
public struct Waveform: Sendable, Equatable {
    public var channel: Int
    /// Interval between samples, s.
    public var xIncrement: Double
    /// Time of the first sample relative to the trigger point, s.
    public var xOrigin: Double
    public var samples: [Double]

    public init(channel: Int, xIncrement: Double, xOrigin: Double, samples: [Double]) {
        self.channel = channel
        self.xIncrement = xIncrement
        self.xOrigin = xOrigin
        self.samples = samples
    }

    /// Converts raw bytes (:WAV:FORM BYTE) to volts using the preamble.
    public init(channel: Int, preamble p: WaveformPreamble, bytes: [UInt8]) {
        self.channel = channel
        xIncrement = p.xIncrement
        xOrigin = p.xOrigin - p.xReference * p.xIncrement
        samples = bytes.map { (Double($0) - p.yOrigin - p.yReference) * p.yIncrement }
    }

    public func time(at index: Int) -> Double { xOrigin + Double(index) * xIncrement }

    /// Value at time t (linear interpolation), nil outside the record.
    public func value(atTime t: Double) -> Double? {
        guard samples.count > 1, xIncrement > 0 else { return samples.first }
        let pos = (t - xOrigin) / xIncrement
        guard pos >= 0, pos <= Double(samples.count - 1) else { return nil }
        let i = Int(pos)
        if i >= samples.count - 1 { return samples.last }
        let f = pos - Double(i)
        return samples[i] + (samples[i + 1] - samples[i]) * f
    }
}

/// Data source: a real scope or the demo.
public protocol ScopeDevice: Actor {
    func identify() async throws -> String
    func readSettings() async throws -> ScopeSettings
    func readTriggerStatus() async throws -> TriggerStatus
    func readWaveform(channel: Int) async throws -> Waveform
    func send(_ command: String) async throws
    func close() async
}

public enum SCPI {
    /// A number in the format the scope accepts.
    public static func number(_ value: Double) -> String { String(format: "%.6e", value) }
}
