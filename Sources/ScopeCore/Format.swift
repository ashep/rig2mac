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
}
