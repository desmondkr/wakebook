// SPDX-License-Identifier: GPL-3.0-or-later
// Draws the app icon: a sun rising behind a closed laptop. Usage: swift make-icon.swift out.iconset
import AppKit
let out = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let px = points * scale, k = CGFloat(px) / 1024
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x * k, y: y * k, width: w * k, height: h * k), xRadius: c * k, yRadius: c * k)
    }
    let night = NSColor(red: 0.09, green: 0.16, blue: 0.30, alpha: 1), sun = NSColor(red: 1.0, green: 0.76, blue: 0.30, alpha: 1)
    night.setFill(); r(100, 100, 824, 824, 185).fill()
    // Sun rising behind a closed laptop.
    sun.setFill(); sun.setStroke()
    let center = NSPoint(x: 512 * k, y: 420 * k), disc = NSBezierPath()
    disc.appendArc(withCenter: center, radius: 165 * k, startAngle: 0, endAngle: 180); disc.close(); disc.fill()
    for degrees in stride(from: 15.0, through: 165.0, by: 30.0) {
        let a = degrees * .pi / 180, ray = NSBezierPath()
        ray.move(to: NSPoint(x: center.x + 225 * k * cos(a), y: center.y + 225 * k * sin(a)))
        ray.line(to: NSPoint(x: center.x + 305 * k * cos(a), y: center.y + 305 * k * sin(a)))
        ray.lineWidth = 42 * k; ray.lineCapStyle = .round; ray.stroke()
    }
    NSColor.white.setFill(); r(210, 330, 604, 74, 30).fill()
    NSColor(white: 1, alpha: 0.55).setFill(); r(250, 290, 524, 26, 13).fill()
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
}
