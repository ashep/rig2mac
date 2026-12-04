import Foundation

/// Signal parameters computed from a waveform.
public struct Measurements: Sendable, Equatable {
    public var maximum: Double
    public var minimum: Double
    public var peakToPeak: Double
    /// "Top" and "base" levels (from a histogram); more accurate than max/min for pulses.
    public var top: Double
    public var base: Double
    public var amplitude: Double
    public var mean: Double
    public var rms: Double
    public var period: Double?
    public var frequency: Double?
    /// Positive duty cycle, 0...1.
    public var dutyCycle: Double?
    /// Rise time 10–90 %.
    public var riseTime: Double?
    /// Fall time 90–10 %.
    public var fallTime: Double?

    public static func compute(_ wave: Waveform) -> Measurements? {
        let s = wave.samples
        guard s.count >= 2 else { return nil }
        let maximum = s.max()!
        let minimum = s.min()!
        let mean = s.reduce(0, +) / Double(s.count)
        let rms = (s.reduce(0) { $0 + $1 * $1 } / Double(s.count)).squareRoot()
        let (top, base) = topAndBase(s, minimum: minimum, maximum: maximum)
        let amplitude = top - base

        var m = Measurements(
            maximum: maximum, minimum: minimum, peakToPeak: maximum - minimum,
            top: top, base: base, amplitude: amplitude, mean: mean, rms: rms)
        guard amplitude > 0, wave.xIncrement > 0 else { return m }

        let edges = findEdges(s, top: top, base: base)
        let dt = wave.xIncrement

        let reference = edges.rising.count >= 2 ? edges.rising : edges.falling
        if reference.count >= 2 {
            let period = (reference.last! - reference.first!) / Double(reference.count - 1) * dt
            m.period = period
            m.frequency = 1 / period
        }
        m.dutyCycle = dutyCycle(rising: edges.rising, falling: edges.falling)

        let low = base + 0.1 * amplitude
        let high = base + 0.9 * amplitude
        m.riseTime = transitionTime(s, crossings: edges.rising, from: low, to: high).map { $0 * dt }
        m.fallTime = transitionTime(s, crossings: edges.falling, from: high, to: low).map { $0 * dt }
        return m
    }

    // MARK: - Helpers

    static func topAndBase(_ s: [Double], minimum: Double, maximum: Double) -> (Double, Double) {
        let range = maximum - minimum
        guard range > 0 else { return (maximum, minimum) }
        let bins = 100
        var counts = [Int](repeating: 0, count: bins)
        var sums = [Double](repeating: 0, count: bins)
        for v in s {
            let b = min(bins - 1, Int((v - minimum) / range * Double(bins)))
            counts[b] += 1
            sums[b] += v
        }
        let threshold = max(2, s.count / 20)
        func mode(_ r: Range<Int>) -> Double? {
            guard let b = r.max(by: { counts[$0] < counts[$1] }), counts[b] >= threshold else { return nil }
            return sums[b] / Double(counts[b])
        }
        return (mode((bins / 2)..<bins) ?? maximum, mode(0..<(bins / 2)) ?? minimum)
    }

    /// Mid-level crossings (fractional indices) with hysteresis against noise.
    static func findEdges(_ s: [Double], top: Double, base: Double) -> (rising: [Double], falling: [Double]) {
        let amplitude = top - base
        let mid = (top + base) / 2
        let high = mid + 0.15 * amplitude
        let low = mid - 0.15 * amplitude
        var state = 0 // 0 — unknown, 1 — above, -1 — below
        var rising: [Double] = []
        var falling: [Double] = []
        for i in s.indices {
            if s[i] >= high {
                if state == -1 { rising.append(crossing(s, before: i, level: mid, rising: true)) }
                state = 1
            } else if s[i] <= low {
                if state == 1 { falling.append(crossing(s, before: i, level: mid, rising: false)) }
                state = -1
            }
        }
        return (rising, falling)
    }

    static func crossing(_ s: [Double], before index: Int, level: Double, rising: Bool) -> Double {
        var j = index
        while j > 0 {
            let a = s[j - 1], b = s[j]
            let crossed = rising ? (a < level && b >= level) : (a > level && b <= level)
            if crossed { return Double(j - 1) + (level - a) / (b - a) }
            j -= 1
        }
        return Double(index)
    }

    static func dutyCycle(rising: [Double], falling: [Double]) -> Double? {
        var high = 0.0, total = 0.0
        if rising.count >= 2 {
            for k in 0..<(rising.count - 1) {
                guard let f = falling.first(where: { $0 > rising[k] && $0 < rising[k + 1] }) else { continue }
                high += f - rising[k]
                total += rising[k + 1] - rising[k]
            }
        } else if falling.count >= 2 {
            for k in 0..<(falling.count - 1) {
                guard let r = rising.first(where: { $0 > falling[k] && $0 < falling[k + 1] }) else { continue }
                high += (falling[k + 1] - falling[k]) - (r - falling[k])
                total += falling[k + 1] - falling[k]
            }
        }
        return total > 0 ? high / total : nil
    }

    /// Mean transition time (in samples) from level `from` to `to` around each edge.
    static func transitionTime(_ s: [Double], crossings: [Double], from: Double, to: Double) -> Double? {
        let rising = to > from
        func past(_ v: Double, _ level: Double, up: Bool) -> Bool { up ? v >= level : v <= level }
        var sum = 0.0, n = 0
        for c in crossings {
            // Back to level `from`.
            var j = Int(c.rounded(.down))
            while j > 0, !past(s[j], from, up: !rising) { j -= 1 }
            guard j > 0 || past(s[0], from, up: !rising), j + 1 < s.count else { continue }
            let tFrom = Double(j) + (from - s[j]) / (s[j + 1] - s[j])
            // Forward to level `to`.
            var k = Int(c.rounded(.up))
            while k < s.count, !past(s[k], to, up: rising) { k += 1 }
            guard k < s.count, k > 0 else { continue }
            let tTo = Double(k - 1) + (to - s[k - 1]) / (s[k] - s[k - 1])
            if tTo > tFrom {
                sum += tTo - tFrom
                n += 1
            }
        }
        return n > 0 ? sum / Double(n) : nil
    }
}
