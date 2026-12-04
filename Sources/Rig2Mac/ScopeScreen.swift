import ScopeCore
import SwiftUI

extension Color {
    /// Channel colors as on the Rigol screen.
    static func channel(_ ch: Int) -> Color {
        switch ch {
        case 1: return Color(red: 0.98, green: 0.88, blue: 0.10)
        case 2: return Color(red: 0.10, green: 0.90, blue: 1.00)
        case 3: return Color(red: 1.00, green: 0.35, blue: 0.85)
        default: return Color(red: 0.30, green: 0.55, blue: 1.00)
        }
    }

    static let trigger = Color(red: 1.0, green: 0.55, blue: 0.1)
}

/// Converts time/voltage ↔ screen points.
struct ScreenGeometry {
    let plot: CGRect
    let settings: ScopeSettings

    init(size: CGSize, settings: ScopeSettings) {
        plot = CGRect(x: 26, y: 18, width: max(10, size.width - 52), height: max(10, size.height - 36))
        self.settings = settings
    }

    var divWidth: CGFloat { plot.width / ScopeSettings.horizontalDivisions }
    var divHeight: CGFloat { plot.height / ScopeSettings.verticalDivisions }

    func x(time t: Double) -> CGFloat {
        plot.minX + CGFloat((t - settings.timeOffset) / settings.timeScale + ScopeSettings.horizontalDivisions / 2) * divWidth
    }

    func time(x: CGFloat) -> Double {
        (Double((x - plot.minX) / divWidth) - ScopeSettings.horizontalDivisions / 2) * settings.timeScale + settings.timeOffset
    }

    func y(volts v: Double, channel ch: Int) -> CGFloat {
        let c = settings.channel(ch)
        return plot.midY - CGFloat((v + c.offset) / c.scale) * divHeight
    }
}

struct ScopeScreen: View {
    var settings: ScopeSettings
    var waveforms: [Int: Waveform]
    var placeholder: String?

    @State private var hover: CGPoint?

    var body: some View {
        GeometryReader { geo in
            let g = ScreenGeometry(size: geo.size, settings: settings)
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in draw(in: &ctx, g) }
                if let hover, g.plot.contains(hover), !waveforms.isEmpty {
                    readout(at: hover, g)
                        .padding(.leading, g.plot.minX + 6)
                        .padding(.top, g.plot.minY + 6)
                }
                if let placeholder {
                    Text(placeholder)
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let p): hover = p
                case .ended: hover = nil
                }
            }
        }
        .background(Color(white: 0.04))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Drawing

    private func draw(in ctx: inout GraphicsContext, _ g: ScreenGeometry) {
        drawGrid(in: &ctx, g)

        var traces = ctx
        traces.clip(to: Path(g.plot))
        for ch in waveforms.keys.sorted() {
            guard let w = waveforms[ch], settings.channel(ch).display, !w.samples.isEmpty else { continue }
            var path = Path()
            for (i, v) in w.samples.enumerated() {
                let p = CGPoint(x: g.x(time: w.time(at: i)), y: g.y(volts: v, channel: ch))
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            traces.stroke(path, with: .color(.channel(ch)), lineWidth: 1.3)
        }

        drawMarkers(in: &ctx, g)

        if let hover, g.plot.contains(hover) {
            var cross = Path()
            cross.move(to: CGPoint(x: hover.x, y: g.plot.minY))
            cross.addLine(to: CGPoint(x: hover.x, y: g.plot.maxY))
            cross.move(to: CGPoint(x: g.plot.minX, y: hover.y))
            cross.addLine(to: CGPoint(x: g.plot.maxX, y: hover.y))
            ctx.stroke(cross, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 0.7, dash: [4, 3]))
        }
    }

    private func drawGrid(in ctx: inout GraphicsContext, _ g: ScreenGeometry) {
        let p = g.plot
        var grid = Path()
        for i in 0...Int(ScopeSettings.horizontalDivisions) {
            let x = p.minX + CGFloat(i) * g.divWidth
            grid.move(to: CGPoint(x: x, y: p.minY))
            grid.addLine(to: CGPoint(x: x, y: p.maxY))
        }
        for j in 0...Int(ScopeSettings.verticalDivisions) {
            let y = p.minY + CGFloat(j) * g.divHeight
            grid.move(to: CGPoint(x: p.minX, y: y))
            grid.addLine(to: CGPoint(x: p.maxX, y: y))
        }
        ctx.stroke(grid, with: .color(.white.opacity(0.16)), style: StrokeStyle(lineWidth: 0.6, dash: [2, 3]))

        // Axes with minor ticks (5 per division).
        var axes = Path()
        axes.move(to: CGPoint(x: p.midX, y: p.minY))
        axes.addLine(to: CGPoint(x: p.midX, y: p.maxY))
        axes.move(to: CGPoint(x: p.minX, y: p.midY))
        axes.addLine(to: CGPoint(x: p.maxX, y: p.midY))
        let ticksX = Int(ScopeSettings.horizontalDivisions) * 5
        for i in 0...ticksX {
            let x = p.minX + CGFloat(i) * g.divWidth / 5
            axes.move(to: CGPoint(x: x, y: p.midY - 3))
            axes.addLine(to: CGPoint(x: x, y: p.midY + 3))
        }
        let ticksY = Int(ScopeSettings.verticalDivisions) * 5
        for j in 0...ticksY {
            let y = p.minY + CGFloat(j) * g.divHeight / 5
            axes.move(to: CGPoint(x: p.midX - 3, y: y))
            axes.addLine(to: CGPoint(x: p.midX + 3, y: y))
        }
        ctx.stroke(axes, with: .color(.white.opacity(0.32)), lineWidth: 0.6)
        ctx.stroke(Path(p), with: .color(.white.opacity(0.35)), lineWidth: 1)
    }

    private func drawMarkers(in ctx: inout GraphicsContext, _ g: ScreenGeometry) {
        let p = g.plot
        // Each channel's 0 V level — marker on the left.
        for ch in 1...ScopeSettings.channelCount where settings.channel(ch).display {
            let y = min(p.maxY, max(p.minY, g.y(volts: 0, channel: ch)))
            flag(in: &ctx, at: CGPoint(x: p.minX - 2, y: y), pointing: .right, color: .channel(ch), label: "\(ch)")
        }
        // Trigger level — marker on the right.
        let src = settings.trigger.source
        if (1...4).contains(src), settings.channel(src).display {
            let y = min(p.maxY, max(p.minY, g.y(volts: settings.trigger.level, channel: src)))
            flag(in: &ctx, at: CGPoint(x: p.maxX + 2, y: y), pointing: .left, color: .trigger, label: "T")
        }
        // Trigger point — marker at the top.
        let tx = min(p.maxX, max(p.minX, g.x(time: 0)))
        var tri = Path()
        tri.move(to: CGPoint(x: tx - 6, y: p.minY - 12))
        tri.addLine(to: CGPoint(x: tx + 6, y: p.minY - 12))
        tri.addLine(to: CGPoint(x: tx, y: p.minY - 1))
        tri.closeSubpath()
        ctx.fill(tri, with: .color(.trigger))
    }

    private enum Direction { case left, right }

    private func flag(in ctx: inout GraphicsContext, at tip: CGPoint, pointing: Direction, color: Color, label: String) {
        let w: CGFloat = 20, h: CGFloat = 14
        let s: CGFloat = pointing == .right ? -1 : 1
        var path = Path()
        path.move(to: tip)
        path.addLine(to: CGPoint(x: tip.x + s * 6, y: tip.y - h / 2))
        path.addLine(to: CGPoint(x: tip.x + s * w, y: tip.y - h / 2))
        path.addLine(to: CGPoint(x: tip.x + s * w, y: tip.y + h / 2))
        path.addLine(to: CGPoint(x: tip.x + s * 6, y: tip.y + h / 2))
        path.closeSubpath()
        ctx.fill(path, with: .color(color))
        ctx.draw(
            Text(label).font(.system(size: 10, weight: .bold)).foregroundColor(.black),
            at: CGPoint(x: tip.x + s * (w + 6) / 2, y: tip.y))
    }

    // MARK: - Cursor

    private func readout(at point: CGPoint, _ g: ScreenGeometry) -> some View {
        let t = g.time(x: point.x)
        return VStack(alignment: .leading, spacing: 2) {
            Text("t = \(SI.format(t, "s"))").foregroundStyle(.white)
            ForEach(waveforms.keys.sorted(), id: \.self) { ch in
                if let v = waveforms[ch]?.value(atTime: t) {
                    Text("CH\(ch) = \(SI.format(v, "V"))").foregroundStyle(Color.channel(ch))
                }
            }
        }
        .font(.system(size: 11, design: .monospaced))
        .padding(6)
        .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 5))
    }
}
