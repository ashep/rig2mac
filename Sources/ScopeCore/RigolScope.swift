import Foundation

/// Rigol DS1000Z (DS1104Z, DS1104Z Plus, DS1054Z, ...) over LAN.
public actor RigolScope: ScopeDevice {
    private let io: SCPIConnection
    private var waveformConfigured = false

    private init(io: SCPIConnection) {
        self.io = io
    }

    public static func connect(host: String, port: UInt16 = 5555, timeout: TimeInterval = 4) async throws -> RigolScope {
        let io = SCPIConnection(host: host, port: port, timeout: timeout)
        try await io.open()
        return RigolScope(io: io)
    }

    public func identify() async throws -> String {
        try await io.query("*IDN?")
    }

    private func number(_ query: String) async throws -> Double {
        let reply = try await io.query(query)
        guard let value = Double(reply) else { throw SCPIError.badResponse("\(query) → \(reply)") }
        return value
    }

    public func readSettings() async throws -> ScopeSettings {
        var channels: [ChannelSettings] = []
        for ch in 1...ScopeSettings.channelCount {
            let p = ":CHAN\(ch)"
            let display = try await io.query("\(p):DISP?")
            channels.append(ChannelSettings(
                display: display == "1" || display.uppercased() == "ON",
                scale: try await number("\(p):SCAL?"),
                offset: try await number("\(p):OFFS?"),
                coupling: try await io.query("\(p):COUP?").uppercased(),
                probe: try await number("\(p):PROB?")))
        }
        let timeScale = try await number(":TIM:MAIN:SCAL?")
        let timeOffset = try await number(":TIM:MAIN:OFFS?")

        let sourceText = try await io.query(":TRIG:EDGE:SOUR?").uppercased()
        var source = 0
        if sourceText.hasPrefix("CHAN"), let n = Int(sourceText.dropFirst(4)) { source = n }
        let trigger = TriggerSettings(
            source: source,
            level: try await number(":TRIG:EDGE:LEV?"),
            slope: try await io.query(":TRIG:EDGE:SLOP?").uppercased(),
            sweep: try await io.query(":TRIG:SWE?").uppercased())

        return ScopeSettings(channels: channels, timeScale: timeScale, timeOffset: timeOffset, trigger: trigger)
    }

    public func readTriggerStatus() async throws -> TriggerStatus {
        TriggerStatus(scpi: try await io.query(":TRIG:STAT?"))
    }

    public func readWaveform(channel: Int) async throws -> Waveform {
        if !waveformConfigured {
            // NORMal — 1200 on-screen points, BYTE — one byte per point.
            try await io.write(":WAV:MODE NORM")
            try await io.write(":WAV:FORM BYTE")
            waveformConfigured = true
        }
        try await io.write(":WAV:SOUR CHAN\(channel)")
        let preambleText = try await io.query(":WAV:PRE?")
        guard let preamble = WaveformPreamble(parsing: preambleText) else {
            throw SCPIError.badResponse(preambleText)
        }
        let bytes = try await io.queryBlock(":WAV:DATA?")
        return Waveform(channel: channel, preamble: preamble, bytes: bytes)
    }

    public func send(_ command: String) async throws {
        try await io.write(command)
        if command.uppercased().hasPrefix(":WAV") { waveformConfigured = false }
    }

    public func close() async {
        await io.close()
    }
}
