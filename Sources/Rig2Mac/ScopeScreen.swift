import AppKit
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

    func volts(y: CGFloat, channel ch: Int) -> Double {
        let c = settings.channel(ch)
        return Double((plot.midY - y) / divHeight) * c.scale - c.offset
    }

    /// Channel offset that puts the channel's 0 V level at screen y.
    func offset(zeroAt y: CGFloat, channel ch: Int) -> Double {
        Double((plot.midY - y) / divHeight) * settings.channel(ch).scale
    }

    /// Where the channel's 0 V marker points (left edge), clamped to the plot.
    func zeroY(channel ch: Int) -> CGFloat {
        min(plot.maxY, max(plot.minY, y(volts: 0, channel: ch)))
    }

    /// Horizontal offset that puts the trigger point (t = 0) at screen x.
    func timeOffset(triggerAt x: CGFloat) -> Double {
        -(Double((x - plot.minX) / divWidth) - ScopeSettings.horizontalDivisions / 2) * settings.timeScale
    }

    /// Source channel of the trigger, if it is an analog channel on screen.
    var triggerChannel: Int? {
        let src = settings.trigger.source
        return (1...ScopeSettings.channelCount).contains(src) && settings.channel(src).display ? src : nil
    }

    /// Where the trigger level marker points (right edge), clamped to the plot.
    func triggerLevelY() -> CGFloat? {
        guard let src = triggerChannel else { return nil }
        return min(plot.maxY, max(plot.minY, y(volts: settings.trigger.level, channel: src)))
    }

    /// Where the trigger position marker points (top edge), clamped to the plot.
    var triggerX: CGFloat { min(plot.maxX, max(plot.minX, x(time: 0))) }
}

struct ScopeScreen: View {
    var settings: ScopeSettings
    var waveforms: [Int: Waveform]
    var placeholder: String?
    /// Called while the trigger level marker is dragged; nil disables dragging.
    var onTriggerLevel: ((Double) -> Void)? = nil
    /// Called while the trigger position marker is dragged; nil disables dragging.
    var onTimeOffset: ((Double) -> Void)? = nil
    /// Called while a channel's 0 V marker is dragged; nil disables dragging.
    var onChannelOffset: ((Int, Double) -> Void)? = nil
    var cursors = Cursors()
    /// Called while a cursor line is dragged; nil makes the cursors read-only.
    var onCursors: ((Cursors) -> Void)? = nil
    var names = ChannelNames()

    private enum DragTarget: Equatable { case level, position, offset(Int), cursor(Cursors.Line) }

    @State private var hover: CGPoint?
    @State private var dragging: DragTarget?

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
                if cursors.mode != .off, !waveforms.isEmpty {
                    CursorReadout(cursors: cursors, waveforms: waveforms, names: names)
                        .padding(.trailing, geo.size.width - g.plot.maxX + 6)
                        .padding(.top, g.plot.minY + 6)
                        .frame(maxWidth: .infinity, alignment: .topTrailing)
                        .allowsHitTesting(false)
                }
                if !waveforms.isEmpty { cursorHandles(g) }
                markerHandles(g)
            }
            .coordinateSpace(name: "screen")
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

        // Cursors measure the traces, so they are hidden while there is nothing on screen.
        if !waveforms.isEmpty { drawCursors(in: &ctx, g) }
        drawMarkers(in: &ctx, g)
        drawDragGuide(in: &ctx, g)

        if dragging == nil, let hover, g.plot.contains(hover) {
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
            let y = g.zeroY(channel: ch)
            flag(in: &ctx, at: CGPoint(x: p.minX - 2, y: y), pointing: .right, color: .channel(ch), label: "\(ch)")
            // The channel's name just above its 0 V level, like a label on the scope.
            let name = names.name(ch)
            if !name.isEmpty {
                ctx.draw(
                    Text(name).font(.system(size: 11, weight: .semibold)).foregroundColor(.channel(ch)),
                    at: CGPoint(x: p.minX + 6, y: y - 3), anchor: .bottomLeading)
            }
        }
        // Trigger level — marker on the right.
        if let y = g.triggerLevelY() {
            flag(in: &ctx, at: CGPoint(x: p.maxX + 2, y: y), pointing: .left, color: .trigger, label: "T")
        }
        // Trigger point — marker at the top.
        let tx = g.triggerX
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

    // MARK: - Dragging the trigger markers

    @ViewBuilder
    private func markerHandles(_ g: ScreenGeometry) -> some View {
        if let onChannelOffset {
            ForEach(1...ScopeSettings.channelCount, id: \.self) { ch in
                if settings.channel(ch).display {
                    handle(width: 30, height: 22, cursor: .resizeUpDown)
                        .position(x: g.plot.minX - 12, y: g.zeroY(channel: ch))
                        .gesture(
                            DragGesture(minimumDistance: 0, coordinateSpace: .named("screen"))
                                .onChanged { value in
                                    dragging = .offset(ch)
                                    let y = min(g.plot.maxY, max(g.plot.minY, value.location.y))
                                    onChannelOffset(ch, g.offset(zeroAt: y, channel: ch))
                                }
                                .onEnded { _ in dragging = nil }
                        )
                        .help("Drag to change the \(names.label(ch)) offset")
                }
            }
        }
        if let onTriggerLevel, let src = g.triggerChannel, let y = g.triggerLevelY() {
            handle(width: 30, height: 22, cursor: .resizeUpDown)
                .position(x: g.plot.maxX + 12, y: y)
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .named("screen"))
                        .onChanged { value in
                            dragging = .level
                            let y = min(g.plot.maxY, max(g.plot.minY, value.location.y))
                            onTriggerLevel(g.volts(y: y, channel: src))
                        }
                        .onEnded { _ in dragging = nil }
                )
                .help("Drag to change the trigger level")
        }
        if let onTimeOffset {
            handle(width: 22, height: 22, cursor: .resizeLeftRight)
                .position(x: g.triggerX, y: g.plot.minY - 7)
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .named("screen"))
                        .onChanged { value in
                            dragging = .position
                            let x = min(g.plot.maxX, max(g.plot.minX, value.location.x))
                            onTimeOffset(g.timeOffset(triggerAt: x))
                        }
                        .onEnded { _ in dragging = nil }
                )
                .help("Drag to move the trigger point horizontally")
        }
    }

    // MARK: - Cursors

    private func cursorX(_ line: Cursors.Line, _ g: ScreenGeometry) -> CGFloat { g.x(time: cursors[line]) }
    private func cursorY(_ line: Cursors.Line, _ g: ScreenGeometry) -> CGFloat {
        g.y(volts: cursors[line], channel: cursors.source)
    }

    private func drawCursors(in ctx: inout GraphicsContext, _ g: ScreenGeometry) {
        let p = g.plot
        var layer = ctx
        layer.clip(to: Path(p.insetBy(dx: -1, dy: -1)))
        let style = StrokeStyle(lineWidth: 1, dash: [6, 3])
        func tag(_ text: String, at point: CGPoint, _ color: Color) {
            let r = CGRect(x: point.x - 8, y: point.y - 7, width: 16, height: 14)
            layer.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(color))
            layer.draw(Text(text).font(.system(size: 10, weight: .bold)).foregroundColor(.black), at: point)
        }
        if cursors.mode.showsTime {
            for (line, name) in [(Cursors.Line.timeA, "A"), (.timeB, "B")] {
                let x = cursorX(line, g)
                guard x >= p.minX - 1, x <= p.maxX + 1 else { continue }
                var path = Path()
                path.move(to: CGPoint(x: x, y: p.minY))
                path.addLine(to: CGPoint(x: x, y: p.maxY))
                layer.stroke(path, with: .color(.timeCursor), style: style)
                tag(name, at: CGPoint(x: x, y: p.maxY - 9), .timeCursor)
            }
        }
        if cursors.mode.showsVoltage {
            let color = Color.channel(cursors.source)
            for (line, name) in [(Cursors.Line.voltA, "A"), (.voltB, "B")] {
                let y = cursorY(line, g)
                guard y >= p.minY - 1, y <= p.maxY + 1 else { continue }
                var path = Path()
                path.move(to: CGPoint(x: p.minX, y: y))
                path.addLine(to: CGPoint(x: p.maxX, y: y))
                layer.stroke(path, with: .color(color), style: style)
                tag(name, at: CGPoint(x: p.maxX - 30, y: y), color)
            }
        }
    }

    @ViewBuilder
    private func cursorHandles(_ g: ScreenGeometry) -> some View {
        if let onCursors {
            if cursors.mode.showsTime {
                ForEach([Cursors.Line.timeA, .timeB], id: \.self) { line in
                    let x = cursorX(line, g)
                    if x >= g.plot.minX - 1, x <= g.plot.maxX + 1 {
                        handle(width: 10, height: g.plot.height, cursor: .resizeLeftRight)
                            .position(x: x, y: g.plot.midY)
                            .gesture(cursorDrag(line, g) { location in
                                var c = cursors
                                c[line] = g.time(x: min(g.plot.maxX, max(g.plot.minX, location.x)))
                                onCursors(c)
                            })
                    }
                }
            }
            if cursors.mode.showsVoltage {
                ForEach([Cursors.Line.voltA, .voltB], id: \.self) { line in
                    let y = cursorY(line, g)
                    if y >= g.plot.minY - 1, y <= g.plot.maxY + 1 {
                        handle(width: g.plot.width, height: 10, cursor: .resizeUpDown)
                            .position(x: g.plot.midX, y: y)
                            .gesture(cursorDrag(line, g) { location in
                                var c = cursors
                                c[line] = g.volts(y: min(g.plot.maxY, max(g.plot.minY, location.y)), channel: c.source)
                                onCursors(c)
                            })
                    }
                }
            }
        }
    }

    private func cursorDrag(_ line: Cursors.Line, _ g: ScreenGeometry, _ move: @escaping (CGPoint) -> Void) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("screen"))
            .onChanged { value in
                dragging = .cursor(line)
                move(value.location)
            }
            .onEnded { _ in dragging = nil }
    }

    /// Invisible hit area that shows a resize cursor on hover.
    private func handle(width: CGFloat, height: CGFloat, cursor: NSCursor) -> some View {
        Color.clear
            .frame(width: width, height: height)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { cursor.push() } else { NSCursor.pop() }
            }
    }

    /// Guide line and value while a trigger marker is being dragged.
    private func drawDragGuide(in ctx: inout GraphicsContext, _ g: ScreenGeometry) {
        guard let dragging else { return }
        let p = g.plot
        var line = Path()
        let label: String
        let at: CGPoint
        var color = Color.trigger
        switch dragging {
        case .cursor:
            return // cursor values are always shown in the readout
        case .offset(let ch):
            let y = g.zeroY(channel: ch)
            line.move(to: CGPoint(x: p.minX, y: y))
            line.addLine(to: CGPoint(x: p.maxX, y: y))
            label = "\(names.label(ch)) offset \(SI.format(settings.channel(ch).offset, "V", digits: 3))"
            at = CGPoint(x: p.minX + 90, y: y < p.minY + 20 ? y + 12 : y - 12)
            color = .channel(ch)
        case .level:
            guard let y = g.triggerLevelY() else { return }
            line.move(to: CGPoint(x: p.minX, y: y))
            line.addLine(to: CGPoint(x: p.maxX, y: y))
            label = "Trigger level \(SI.format(settings.trigger.level, "V", digits: 3))"
            at = CGPoint(x: p.maxX - 90, y: y < p.minY + 20 ? y + 12 : y - 12)
        case .position:
            let x = g.triggerX
            line.move(to: CGPoint(x: x, y: p.minY))
            line.addLine(to: CGPoint(x: x, y: p.maxY))
            label = "Position \(SI.format(settings.timeOffset, "s", digits: 3))"
            at = CGPoint(x: x > p.maxX - 120 ? x - 70 : x + 70, y: p.minY + 14)
        }
        ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1, dash: [5, 3]))
        ctx.draw(
            Text(label).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundColor(color),
            at: at)
    }

    // MARK: - Cursor

    private func readout(at point: CGPoint, _ g: ScreenGeometry) -> some View {
        let t = g.time(x: point.x)
        return VStack(alignment: .leading, spacing: 2) {
            Text("t = \(SI.format(t, "s"))").foregroundStyle(.white)
            ForEach(waveforms.keys.sorted(), id: \.self) { ch in
                if let v = waveforms[ch]?.value(atTime: t) {
                    Text("\(names.label(ch)) = \(SI.format(v, "V"))").foregroundStyle(Color.channel(ch))
                }
            }
        }
        .font(.system(size: 11, design: .monospaced))
        .padding(6)
        .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 5))
    }
}
