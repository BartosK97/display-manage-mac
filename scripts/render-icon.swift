// Renders the app icon (1024x1024 PNG) with CoreGraphics.
// Usage: swift scripts/render-icon.swift <output.png>
import AppKit
import CoreGraphics

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let cs = CGColorSpace(name: CGColorSpace.displayP3)!
let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255,
                                         CGFloat(hex & 0xFF) / 255, a])!
}
func linear(_ colors: [CGColor], _ locs: [CGFloat], from: CGPoint, to: CGPoint, in path: CGPath) {
    ctx.saveGState(); ctx.addPath(path); ctx.clip()
    let g = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locs)!
    ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

// macOS icon grid: 824pt squircle centered in 1024 canvas.
let inset: CGFloat = 100
let tile = CGRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

// Drop shadow under tile
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: color(0x000000, 0.35))
ctx.addPath(tilePath); ctx.setFillColor(color(0x1B1F3A)); ctx.fillPath()
ctx.restoreGState()

// Background: deep night gradient
linear([color(0x2A2F6B), color(0x141733)], [0, 1],
       from: CGPoint(x: tile.midX, y: tile.maxY), to: CGPoint(x: tile.midX, y: tile.minY), in: tilePath)

// Monitor body
let mon = CGRect(x: 205, y: 365, width: 614, height: 400)
let monPath = CGPath(roundedRect: mon, cornerWidth: 44, cornerHeight: 44, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.45))
ctx.addPath(monPath); ctx.setFillColor(color(0xE9ECF5)); ctx.fillPath()
ctx.restoreGState()
linear([color(0xF4F6FB), color(0xC9CEDD)], [0, 1],
       from: CGPoint(x: 0, y: mon.maxY), to: CGPoint(x: 0, y: mon.minY), in: monPath)

// Stand
let neck = CGPath(roundedRect: CGRect(x: 472, y: 285, width: 80, height: 90), cornerWidth: 10, cornerHeight: 10, transform: nil)
linear([color(0xC9CEDD), color(0x9AA1B8)], [0, 1], from: CGPoint(x: 0, y: 375), to: CGPoint(x: 0, y: 285), in: neck)
let base = CGPath(roundedRect: CGRect(x: 372, y: 262, width: 280, height: 36), cornerWidth: 18, cornerHeight: 18, transform: nil)
linear([color(0xDCE0EB), color(0xA7AEC4)], [0, 1], from: CGPoint(x: 0, y: 298), to: CGPoint(x: 0, y: 262), in: base)

// Screen: day -> night diagonal
let screen = mon.insetBy(dx: 26, dy: 26)
let screenPath = CGPath(roundedRect: screen, cornerWidth: 22, cornerHeight: 22, transform: nil)
linear([color(0xFFC94D), color(0xFF8A4C), color(0x7B5CFF), color(0x2B2E7A)], [0, 0.38, 0.68, 1],
       from: CGPoint(x: screen.minX, y: screen.maxY), to: CGPoint(x: screen.maxX, y: screen.minY), in: screenPath)

// Sun (upper left)
ctx.saveGState(); ctx.addPath(screenPath); ctx.clip()
let sunC = CGPoint(x: 385, y: 590)
ctx.setFillColor(color(0xFFF6D6)); ctx.fillEllipse(in: CGRect(x: sunC.x - 56, y: sunC.y - 56, width: 112, height: 112))
ctx.setStrokeColor(color(0xFFF6D6)); ctx.setLineWidth(18); ctx.setLineCap(.round)
for i in 0..<8 {
    let a = CGFloat(i) * .pi / 4
    ctx.move(to: CGPoint(x: sunC.x + cos(a) * 82, y: sunC.y + sin(a) * 82))
    ctx.addLine(to: CGPoint(x: sunC.x + cos(a) * 108, y: sunC.y + sin(a) * 108))
}
ctx.strokePath()

// Moon (lower right): crescent via even-odd
let moonC = CGPoint(x: 655, y: 520)
ctx.saveGState()
ctx.addRect(CGRect(x: 0, y: 0, width: size, height: size))
ctx.addEllipse(in: CGRect(x: moonC.x - 30, y: moonC.y - 18, width: 130, height: 130))
ctx.clip(using: .evenOdd) // everything except the "bite"
ctx.setFillColor(color(0xEDEBFF))
ctx.fillEllipse(in: CGRect(x: moonC.x - 72, y: moonC.y - 72, width: 144, height: 144))
ctx.restoreGState()
// Stars
for (x, y, r) in [(760.0, 640.0, 9.0), (720.0, 690.0, 6.0), (590.0, 430.0, 6.0), (780.0, 450.0, 7.0)] {
    ctx.setFillColor(color(0xFFFFFF, 0.9)); ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}
// Glass highlight
linear([color(0xFFFFFF, 0.22), color(0xFFFFFF, 0)], [0, 1],
       from: CGPoint(x: 0, y: screen.maxY), to: CGPoint(x: 0, y: screen.midY), in: screenPath)
ctx.restoreGState()

// Brightness slider below monitor
let track = CGPath(roundedRect: CGRect(x: 300, y: 180, width: 424, height: 22), cornerWidth: 11, cornerHeight: 11, transform: nil)
ctx.addPath(track); ctx.setFillColor(color(0xFFFFFF, 0.18)); ctx.fillPath()
let fill = CGPath(roundedRect: CGRect(x: 300, y: 180, width: 260, height: 22), cornerWidth: 11, cornerHeight: 11, transform: nil)
linear([color(0xFFC94D), color(0x9C7BFF)], [0, 1], from: CGPoint(x: 300, y: 0), to: CGPoint(x: 560, y: 0), in: fill)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 10, color: color(0x000000, 0.4))
ctx.setFillColor(color(0xFFFFFF)); ctx.fillEllipse(in: CGRect(x: 530, y: 161, width: 60, height: 60))
ctx.restoreGState()

// Subtle tile border
ctx.addPath(tilePath); ctx.setStrokeColor(color(0xFFFFFF, 0.08)); ctx.setLineWidth(3); ctx.strokePath()

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
