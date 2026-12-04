import Foundation
import ScopeCore

// Check the connection to the scope from the terminal:
//   swift run rigolprobe 192.168.1.100
//   swift run rigolprobe demo

let args = CommandLine.arguments.dropFirst()
guard let target = args.first else {
    print("Usage: rigolprobe <scope IP address | demo> [port]")
    exit(2)
}
let port = args.dropFirst().first.flatMap { UInt16($0) } ?? 5555

do {
    let scope: any ScopeDevice
    if target == "demo" {
        scope = DemoScope()
    } else {
        print("Connecting to \(target):\(port)…")
        scope = try await RigolScope.connect(host: target, port: port)
    }
    print("Instrument: \(try await scope.identify())")

    let s = try await scope.readSettings()
    print("Timebase: \(SI.format(s.timeScale, "s"))/div, offset \(SI.format(s.timeOffset, "s"))")
    print("Trigger: CH\(s.trigger.source) \(s.trigger.slope) \(SI.format(s.trigger.level, "V")), sweep \(s.trigger.sweep), status \(try await scope.readTriggerStatus().rawValue)")

    for ch in 1...ScopeSettings.channelCount {
        let c = s.channel(ch)
        guard c.display else {
            print("CH\(ch): off")
            continue
        }
        let start = Date()
        let w = try await scope.readWaveform(channel: ch)
        let ms = Date().timeIntervalSince(start) * 1000
        print("CH\(ch): \(SI.format(c.scale, "V"))/div, \(c.coupling), probe \(Int(c.probe))x — \(w.samples.count) points in \(Int(ms)) ms")
        if let m = Measurements.compute(w) {
            print("  Vpp \(SI.format(m.peakToPeak, "V"))  Vavg \(SI.format(m.mean, "V"))  Vrms \(SI.format(m.rms, "V"))  F \(SI.format(m.frequency, "Hz"))  D+ \(SI.percent(m.dutyCycle))")
        }
    }
    await scope.close()
} catch {
    print("Error: \(error.localizedDescription)")
    exit(1)
}
