// Draws the ThumbDeck app icon (1024×1024 PNG) – a dark tile with a ring of coloured tiles around the pointer.
// Usage: swift scripts/make-icon.swift out.png
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon-1024.png"

let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
    // macOS icon grid: the shape is 824×824 centred, corner radius ≈ 185.
    let shape = rect.insetBy(dx: 100, dy: 100)
    let path = NSBezierPath(roundedRect: shape, xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 24
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.set()
    NSColor.black.setFill(); path.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [NSColor(calibratedRed: 0.13, green: 0.16, blue: 0.30, alpha: 1),
                        NSColor(calibratedRed: 0.05, green: 0.06, blue: 0.13, alpha: 1)])!.draw(in: path, angle: -90)

    let c = NSPoint(x: rect.midX, y: rect.midY)
    // Faint ring
    let ringR: CGFloat = 255
    let ring = NSBezierPath(ovalIn: NSRect(x: c.x - ringR, y: c.y - ringR, width: 2 * ringR, height: 2 * ringR))
    ring.lineWidth = 6
    NSColor.white.withAlphaComponent(0.10).setStroke(); ring.stroke()

    // Six tiles on a hexagon
    let colors: [NSColor] = [.systemTeal, .systemBlue, .systemIndigo, .systemPink, .systemOrange, .systemGreen]
    let tile: CGFloat = 132
    for (i, color) in colors.enumerated() {
        let a = CGFloat.pi / 2 - CGFloat(i) * 2 * .pi / 6
        let p = NSPoint(x: c.x + ringR * cos(a), y: c.y + ringR * sin(a))
        let r = NSRect(x: p.x - tile / 2, y: p.y - tile / 2, width: tile, height: tile)
        let tp = NSBezierPath(roundedRect: r, xRadius: 32, yRadius: 32)
        NSGradient(starting: color.blended(withFraction: 0.35, of: .white)!, ending: color)!.draw(in: tp, angle: -90)
    }

    // Pointer arrow in the centre
    let arrow = NSBezierPath()
    let s: CGFloat = 1.55
    let pts: [(CGFloat, CGFloat)] = [(0, 0), (0, -100), (25, -76), (42, -114), (60, -106), (43, -69), (76, -69)]
    for (i, q) in pts.enumerated() {
        let p = NSPoint(x: c.x - 30 + q.0 * s, y: c.y + 78 + q.1 * s)
        i == 0 ? arrow.move(to: p) : arrow.line(to: p)
    }
    arrow.close()
    arrow.lineJoinStyle = .round
    arrow.lineWidth = 14
    NSColor.black.withAlphaComponent(0.85).setStroke(); arrow.stroke()
    NSColor.white.setFill(); arrow.fill()
    return true
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
