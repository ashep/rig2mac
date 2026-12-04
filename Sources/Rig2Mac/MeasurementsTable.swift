import ScopeCore
import SwiftUI

/// Signal measurements table: rows are parameters, columns are enabled channels.
struct MeasurementsTable: View {
    @Environment(ScopeModel.self) private var model

    private struct Row {
        var title: String
        var hint: String
        var value: (Measurements) -> String
    }

    private let rows: [Row] = [
        Row(title: "Frequency", hint: "From mid-level crossings") { SI.format($0.frequency, "Hz") },
        Row(title: "Period", hint: "") { SI.format($0.period, "s") },
        Row(title: "Vpp", hint: "Maximum − minimum") { SI.format($0.peakToPeak, "V") },
        Row(title: "Amplitude", hint: "Top − base (from histogram)") { SI.format($0.amplitude, "V") },
        Row(title: "Vmax", hint: "") { SI.format($0.maximum, "V") },
        Row(title: "Vmin", hint: "") { SI.format($0.minimum, "V") },
        Row(title: "Mean", hint: "DC level over the whole screen") { SI.format($0.mean, "V") },
        Row(title: "RMS", hint: "Root mean square over the whole screen") { SI.format($0.rms, "V") },
        Row(title: "Duty +", hint: "Fraction of the period above mid level") { SI.percent($0.dutyCycle) },
        Row(title: "Rise 10–90 %", hint: "Few samples on the edge — reduce time/div") { SI.format($0.riseTime, "s") },
        Row(title: "Fall 90–10 %", hint: "") { SI.format($0.fallTime, "s") },
    ]

    var body: some View {
        let channels = model.measurements.keys.sorted()
        GroupBox {
            if channels.isEmpty {
                Text("No data to measure")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 3) {
                    GridRow {
                        Text("").gridColumnAlignment(.leading)
                        ForEach(channels, id: \.self) { ch in
                            Text(model.channelNames.label(ch)).bold().foregroundStyle(Color.channel(ch))
                                .lineLimit(1)
                                .frame(minWidth: 100, alignment: .trailing)
                        }
                    }
                    Divider()
                    ForEach(rows.indices, id: \.self) { i in
                        GridRow {
                            Text(rows[i].title)
                                .foregroundStyle(.secondary)
                                .help(rows[i].hint)
                            ForEach(channels, id: \.self) { ch in
                                Text(model.measurements[ch].map(rows[i].value) ?? "—")
                                    .monospacedDigit()
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
                .font(.system(size: 12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
        } label: {
            Text("Measurements").font(.headline)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
