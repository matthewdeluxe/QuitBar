// Renders the QuitBar app icon. Usage: swift scripts/make-icon.swift <out.png> [size]
import AppKit

let args = CommandLine.arguments
let out = args.count > 1 ? args[1] : "icon.png"
let size = CGFloat(args.count > 2 ? Double(args[2])! : 1024)
let s = size / 1024

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// macOS icon grid: 824pt rounded square centered in 1024 canvas.
let body = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
let radius = 185 * s
let bodyPath = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)

// Drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12 * s), blur: 28 * s,
              color: NSColor.black.withAlphaComponent(0.35).cgColor)
ctx.addPath(bodyPath); ctx.setFillColor(NSColor.black.cgColor); ctx.fillPath()
ctx.restoreGState()

// Background gradient: warm coral -> deep red
ctx.saveGState()
ctx.addPath(bodyPath); ctx.clip()
let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
    NSColor(red: 1.00, green: 0.47, blue: 0.36, alpha: 1).cgColor,
    NSColor(red: 0.86, green: 0.13, blue: 0.24, alpha: 1).cgColor,
] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: body.minX, y: body.maxY), end: CGPoint(x: body.maxX, y: body.minY), options: [])

// Subtle top sheen
let sheen = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
    NSColor.white.withAlphaComponent(0.22).cgColor, NSColor.white.withAlphaComponent(0).cgColor,
] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(sheen, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.midY), options: [])

// Three stacked "window" cards fanned behind the symbol
func card(_ dx: CGFloat, _ dy: CGFloat, _ alpha: CGFloat) {
    let r = CGRect(x: 262 * s + dx * s, y: 300 * s + dy * s, width: 500 * s, height: 380 * s)
    let p = CGPath(roundedRect: r, cornerWidth: 48 * s, cornerHeight: 48 * s, transform: nil)
    ctx.addPath(p); ctx.setFillColor(NSColor.white.withAlphaComponent(alpha).cgColor); ctx.fillPath()
}
card(-70, 90, 0.16)
card(-35, 45, 0.24)
card(0, 0, 0.0)
ctx.restoreGState()

// Front card: white window with three traffic-light dots
let front = CGRect(x: 262 * s, y: 250 * s, width: 500 * s, height: 400 * s)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 30 * s,
              color: NSColor.black.withAlphaComponent(0.28).cgColor)
ctx.addPath(CGPath(roundedRect: front, cornerWidth: 52 * s, cornerHeight: 52 * s, transform: nil))
ctx.setFillColor(NSColor.white.cgColor); ctx.fillPath()
ctx.restoreGState()
for (i, c) in [NSColor(red: 1, green: 0.37, blue: 0.34, alpha: 1),
               NSColor(red: 1, green: 0.74, blue: 0.18, alpha: 1),
               NSColor(red: 0.16, green: 0.79, blue: 0.26, alpha: 1)].enumerated() {
    let d = 34 * s
    ctx.setFillColor(c.cgColor)
    ctx.fillEllipse(in: CGRect(x: front.minX + 40 * s + CGFloat(i) * 50 * s, y: front.maxY - 62 * s, width: d, height: d))
}

// Big X in the window
ctx.setStrokeColor(NSColor(red: 0.86, green: 0.13, blue: 0.24, alpha: 1).cgColor)
ctx.setLineWidth(56 * s); ctx.setLineCap(.round)
let cx = front.midX, cy = front.minY + 165 * s, a = 95 * s
ctx.move(to: CGPoint(x: cx - a, y: cy - a)); ctx.addLine(to: CGPoint(x: cx + a, y: cy + a))
ctx.move(to: CGPoint(x: cx - a, y: cy + a)); ctx.addLine(to: CGPoint(x: cx + a, y: cy - a))
ctx.strokePath()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
