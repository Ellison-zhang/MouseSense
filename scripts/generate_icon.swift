import AppKit
import Foundation

// Generates a 1024x1024 master PNG icon for MouseSense.app
let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon-1024.png"
let size = 1024

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let rect = NSRect(x: 0, y: 0, width: size, height: size)
let insetRect = rect.insetBy(dx: 88, dy: 88)
let bgPath = NSBezierPath(roundedRect: insetRect, xRadius: 196, yRadius: 196)

let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.08, green: 0.14, blue: 0.30, alpha: 1.0),
    NSColor(calibratedRed: 0.10, green: 0.36, blue: 0.62, alpha: 1.0),
    NSColor(calibratedRed: 0.08, green: 0.62, blue: 0.66, alpha: 1.0)
])!
gradient.draw(in: bgPath, angle: -45)

// Speed gauge arc
let center = NSPoint(x: 512, y: 492)
let trackArc = NSBezierPath()
trackArc.appendArc(withCenter: center, radius: 280, startAngle: 215, endAngle: -35, clockwise: true)
trackArc.lineWidth = 44
trackArc.lineCapStyle = .round
NSColor.white.withAlphaComponent(0.18).setStroke()
trackArc.stroke()

let activeArc = NSBezierPath()
activeArc.appendArc(withCenter: center, radius: 280, startAngle: 215, endAngle: 15, clockwise: true)
activeArc.lineWidth = 44
activeArc.lineCapStyle = .round
NSColor(calibratedRed: 0.34, green: 0.96, blue: 0.78, alpha: 1.0).setStroke()
activeArc.stroke()

// Stylized mouse silhouette in center
let mouseBody = NSBezierPath(
    roundedRect: NSRect(x: 422, y: 312, width: 180, height: 284),
    xRadius: 90,
    yRadius: 90
)
NSColor.white.setFill()
mouseBody.fill()

// Scroll wheel slot
let wheel = NSBezierPath(
    roundedRect: NSRect(x: 498, y: 494, width: 28, height: 64),
    xRadius: 14,
    yRadius: 14
)
NSColor(calibratedRed: 0.10, green: 0.34, blue: 0.58, alpha: 1.0).setFill()
wheel.fill()

NSGraphicsContext.restoreGraphicsState()

if let pngData = rep.representation(using: .png, properties: [:]) {
    try pngData.write(to: URL(fileURLWithPath: outputPath))
}
