// Draws the app icon and writes Resources/AppIcon.icns.
// Run from the repository root: swift scripts/make-icon.swift
import AppKit
import Foundation

/// Draws the icon on a 1024×1024 canvas (Apple's macOS icon grid: 824×824 body with a margin for the shadow).
func drawIcon(in ctx: CGContext) {
    let rgb = CGColorSpaceCreateDeviceRGB()
    func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    // Body: rounded square with a soft shadow and a dark metal gradient.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 34, color: color(0x000000, 0.45))
    ctx.addPath(bodyPath)
    ctx.setFillColor(color(0x1A2029))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    let bodyGradient = CGGradient(
        colorsSpace: rgb, colors: [color(0x3A4553), color(0x141920)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bodyGradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    ctx.restoreGState()

    // Screen.
    let screen = body.insetBy(dx: 74, dy: 74)
    let screenPath = CGPath(roundedRect: screen, cornerWidth: 64, cornerHeight: 64, transform: nil)
    ctx.addPath(screenPath)
    ctx.setFillColor(color(0x05070A))
    ctx.fillPath()

    ctx.saveGState()
    ctx.addPath(screenPath)
    ctx.clip()

    // Grid: 6×6 divisions, brighter center axes.
    let divisions = 6
    ctx.setLineWidth(4)
    ctx.setStrokeColor(color(0xFFFFFF, 0.10))
    for i in 1..<divisions {
        let x = screen.minX + screen.width * CGFloat(i) / CGFloat(divisions)
        let y = screen.minY + screen.height * CGFloat(i) / CGFloat(divisions)
        ctx.move(to: CGPoint(x: x, y: screen.minY)); ctx.addLine(to: CGPoint(x: x, y: screen.maxY))
        ctx.move(to: CGPoint(x: screen.minX, y: y)); ctx.addLine(to: CGPoint(x: screen.maxX, y: y))
    }
    ctx.strokePath()
    ctx.setStrokeColor(color(0xFFFFFF, 0.22))
    ctx.move(to: CGPoint(x: screen.midX, y: screen.minY)); ctx.addLine(to: CGPoint(x: screen.midX, y: screen.maxY))
    ctx.move(to: CGPoint(x: screen.minX, y: screen.midY)); ctx.addLine(to: CGPoint(x: screen.maxX, y: screen.midY))
    ctx.strokePath()

    // Traces with a phosphor glow: a yellow sine (CH1) and a cyan pulse train (CH2).
    func trace(_ points: [CGPoint], _ hex: UInt32, width: CGFloat) {
        let path = CGMutablePath()
        path.addLines(between: points)
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setShadow(offset: .zero, blur: 28, color: color(hex, 0.9))
        ctx.addPath(path)
        ctx.setStrokeColor(color(hex))
        ctx.setLineWidth(width)
        ctx.strokePath()
        ctx.restoreGState()
    }

    let left = screen.minX - 10, right = screen.maxX + 10
    var sine: [CGPoint] = []
    for i in 0...400 {
        let x = left + (right - left) * CGFloat(i) / 400
        let phase = (x - screen.minX) / screen.width * 1.5 * 2 * .pi
        sine.append(CGPoint(x: x, y: screen.midY + 95 + 120 * sin(phase)))
    }
    trace(sine, 0xF9E11A, width: 24)

    let low = screen.minY + 95, high = screen.minY + 235
    let period = screen.width / 2.5
    var pulse: [CGPoint] = [CGPoint(x: left, y: low)]
    var x = screen.minX + period * 0.35
    while x < right {
        pulse += [CGPoint(x: x, y: low), CGPoint(x: x, y: high),
                  CGPoint(x: x + period * 0.4, y: high), CGPoint(x: x + period * 0.4, y: low)]
        x += period
    }
    pulse.append(CGPoint(x: right, y: low))
    trace(pulse, 0x19E5FF, width: 20)
    ctx.restoreGState()

    // Trigger marker at the top of the screen.
    ctx.move(to: CGPoint(x: screen.midX - 30, y: screen.maxY + 40))
    ctx.addLine(to: CGPoint(x: screen.midX + 30, y: screen.maxY + 40))
    ctx.addLine(to: CGPoint(x: screen.midX, y: screen.maxY + 4))
    ctx.closePath()
    ctx.setFillColor(color(0xFF8C1A))
    ctx.fillPath()

    // Thin bezel highlight around the screen.
    ctx.addPath(screenPath)
    ctx.setStrokeColor(color(0xFFFFFF, 0.14))
    ctx.setLineWidth(5)
    ctx.strokePath()
}

func renderPNG(size: Int) -> Data {
    let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    drawIcon(in: ctx)
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try renderPNG(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try renderPNG(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try renderPNG(size: 1024).write(to: URL(fileURLWithPath: "docs/icon.png"))

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
print("Wrote Resources/AppIcon.icns and docs/icon.png")
