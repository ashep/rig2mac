import Foundation
import ScopeCore

// Self-checks: swift run selftest

var failures = 0
func check(_ ok: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
    if ok {
        print("ok   \(name)")
    } else {
        failures += 1
        print("FAIL \(name) \(detail())")
    }
}
func close(_ a: Double?, _ b: Double, rel: Double) -> Bool {
    guard let a else { return false }
    return abs(a - b) <= abs(b) * rel
}

// Preamble in DS1104Z format.
let pre = WaveformPreamble(parsing: "0,0,1200,1,2.000000e-06,-1.200000e-03,0,4.000000e-02,0,127\n")
check(pre != nil, "preamble parses")
check(pre?.points == 1200 && pre?.yReference == 127, "preamble fields")
check(WaveformPreamble(parsing: "garbage") == nil, "preamble rejects garbage")

// Bytes → volts.
if let pre {
    let w = Waveform(channel: 1, preamble: pre, bytes: [127, 152, 102])
    check(close(w.samples[1], 1.0, rel: 1e-9) && close(w.samples[2], -1.0, rel: 1e-9) && w.samples[0] == 0, "bytes to volts")
    check(close(w.time(at: 600), 0, rel: 1) && abs(w.time(at: 600)) < 1e-12, "sample 600 is trigger point")
}

// IEEE 488.2 block.
var block = Array("#9000000004".utf8) + [1, 2, 3, 4] + [0x0A]
check(TMCBlock.parse(block) == .complete(payload: [1, 2, 3, 4], consumed: 15), "TMC block complete")
check(TMCBlock.parse(Array(block.prefix(5))) == .needMore(11), "TMC block needs header")
check(TMCBlock.parse(Array(block.prefix(12))) == .needMore(15), "TMC block needs payload")
block[0] = UInt8(ascii: "E")
check(TMCBlock.parse(block) == .invalid, "TMC block invalid")

// Measurements on a 1 kHz sine, 2 Vpp, 0.5 V offset.
func makeWave(_ f: (Double) -> Double, dt: Double = 2e-6, n: Int = 1200) -> Waveform {
    Waveform(channel: 1, xIncrement: dt, xOrigin: -Double(n / 2) * dt, samples: (0..<n).map { f(Double($0) * dt) })
}
let sine = Measurements.compute(makeWave({ 0.5 + sin(2 * .pi * 1000 * $0) }, n: 1000))!
check(close(sine.frequency, 1000, rel: 0.005), "sine frequency", "\(String(describing: sine.frequency))")
check(close(sine.peakToPeak, 2, rel: 0.01), "sine Vpp")
check(close(sine.rms, (0.25 + 0.5).squareRoot(), rel: 0.02), "sine Vrms", "\(sine.rms)")
check(close(sine.dutyCycle, 0.5, rel: 0.02), "sine duty")

// 2 kHz square, 25 %, 0…5 V, 10 µs edges.
let pwm = Measurements.compute(makeWave { t in
    let p = (t * 2000).truncatingRemainder(dividingBy: 1)
    let r = 0.02
    let v = p < r ? p / r : (p < 0.25 ? 1 : (p < 0.25 + r ? 1 - (p - 0.25) / r : 0))
    return 5 * v
})!
check(close(pwm.frequency, 2000, rel: 0.005), "pwm frequency", "\(String(describing: pwm.frequency))")
check(close(pwm.dutyCycle, 0.25, rel: 0.02), "pwm duty", "\(String(describing: pwm.dutyCycle))")
check(close(pwm.top, 5, rel: 0.01) && abs(pwm.base) < 0.05, "pwm top/base")
check(close(pwm.riseTime, 8e-6, rel: 0.1), "pwm rise 10-90", "\(String(describing: pwm.riseTime))")
check(close(pwm.fallTime, 8e-6, rel: 0.1), "pwm fall 90-10", "\(String(describing: pwm.fallTime))")

// DC voltage — no frequency.
let dc = Measurements.compute(makeWave { _ in 1.2 })!
check(dc.frequency == nil && close(dc.mean, 1.2, rel: 1e-9), "dc has no frequency")

// Formatting.
check(SI.format(1234.6, "Hz") == "1.235 kHz", "SI kHz", SI.format(1234.6, "Hz"))
check(SI.format(0.0005, "s") == "500.0 µs", "SI µs", SI.format(0.0005, "s"))
check(SI.format(-0.25, "V") == "-250.0 mV", "SI negative", SI.format(-0.25, "V"))
check(SI.format(nil, "V") == "—", "SI nil")

// 1-2-5 steps.
check(Steps125.step(1, up: true, min: 0, max: 100) == 2, "125 up 1→2")
check(Steps125.step(2, up: true, min: 0, max: 100) == 5, "125 up 2→5")
check(abs(Steps125.step(5e-6, up: true, min: 0, max: 100) - 1e-5) < 1e-15, "125 up 5µ→10µ")
check(Steps125.step(1, up: false, min: 0, max: 100) == 0.5, "125 down 1→0.5")
check(Steps125.step(10, up: true, min: 0, max: 10) == 10, "125 clamps")
let timebase = Steps125.values(from: 5e-9, to: 50)
check(timebase.count == 31, "125 values 5ns…50s count")
check(abs(timebase.first! - 5e-9) < 1e-18 && abs(timebase.last! - 50) < 1e-9, "125 values ends")
check(Steps125.nearestIndex(of: 1e-3, in: timebase) == 16, "125 nearest 1ms")
check(Steps125.nearestIndex(of: 1.9e-6, in: timebase) == 8, "125 nearest 1.9µs→2µs")

// The demo scope returns triggered data.
let demo = DemoScope()
_ = try await demo.readTriggerStatus()
let dw = try await demo.readWaveform(channel: 1)
let dm = Measurements.compute(dw)
check(dw.samples.count == 1200 && close(dm?.frequency, 1000, rel: 0.01), "demo CH1 1 kHz")
check(abs((dw.value(atTime: 0) ?? 99) - 0.2) < 0.1, "demo triggers at level", "\(String(describing: dw.value(atTime: 0)))")
try await demo.send(":CHAN1:SCAL 2.000000e+00")
check(try await demo.readSettings().channel(1).scale == 2, "demo applies commands")

print(failures == 0 ? "\nAll checks passed" : "\nFailed: \(failures)")
exit(failures == 0 ? 0 : 1)
