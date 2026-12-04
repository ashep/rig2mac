import Foundation

/// Formatting with SI prefixes: 1.234 kHz, 500.0 µs.
public enum SI {
    private static let prefixes: [(Double, String)] = [
        (1e9, "G"), (1e6, "M"), (1e3, "k"), (1, ""), (1e-3, "m"), (1e-6, "µ"), (1e-9, "n"), (1e-12, "p"),
    ]

    public static func format(_ value: Double?, _ unit: String, digits: Int = 4) -> String {
        guard let value, value.isFinite else { return "—" }
        if abs(value) < 1e-12 { return "0 \(unit)" }
        let a = abs(value)
        var chosen = prefixes.last!
        for p in prefixes where a >= p.0 * 0.99995 {
            chosen = p
            break
        }
        let mantissa = value / chosen.0
        let intDigits = max(1, Int(floor(log10(abs(mantissa)))) + 1)
        let decimals = max(0, digits - intDigits)
        return String(format: "%.\(decimals)f", mantissa) + " " + chosen.1 + unit
    }

    public static func percent(_ fraction: Double?) -> String {
        guard let fraction, fraction.isFinite else { return "—" }
        return String(format: "%.1f %%", fraction * 100)
    }
}

/// 1-2-5 sequence for volts/div and time/div.
public enum Steps125 {
    public static func step(_ value: Double, up: Bool, min lower: Double, max upper: Double) -> Double {
        guard value > 0, value.isFinite else { return lower }
        let e = Int(floor(log10(value)))
        var candidates: [Double] = []
        for k in (e - 1)...(e + 1) {
            for m in [1.0, 2.0, 5.0] { candidates.append(m * pow(10, Double(k))) }
        }
        let next = up
            ? candidates.first { $0 > value * 1.0001 }
            : candidates.last { $0 < value * 0.9999 }
        return Swift.min(upper, Swift.max(lower, next ?? value))
    }

    /// All 1-2-5 values from `lower` to `upper` inclusive, ascending (5 ns…50 s gives 31 values).
    public static func values(from lower: Double, to upper: Double) -> [Double] {
        guard lower > 0, upper >= lower else { return [] }
        var result: [Double] = []
        for k in Int(floor(log10(lower)))...Int(ceil(log10(upper))) {
            for m in [1.0, 2.0, 5.0] {
                let v = m * pow(10, Double(k))
                if v >= lower * 0.9999 && v <= upper * 1.0001 { result.append(v) }
            }
        }
        return result
    }

    /// Index of the value closest to `value` on a log scale.
    public static func nearestIndex(of value: Double, in values: [Double]) -> Int {
        guard value > 0, !values.isEmpty else { return 0 }
        let lv = log10(value)
        return values.indices.min { abs(log10(values[$0]) - lv) < abs(log10(values[$1]) - lv) } ?? 0
    }
}
