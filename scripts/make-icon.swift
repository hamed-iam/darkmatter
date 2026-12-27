#!/usr/bin/env swift
// Generates an .icns app icon for Dark Matter using only AppKit/CoreGraphics.
// Usage: swift scripts/make-icon.swift <output.icns>
import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    FileHandle.standardError.write(Data("usage: make-icon.swift <output.icns>\n".utf8))
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let iconsetURL = FileManager.default.temporaryDirectory.appendingPathComponent("DarkMatter-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

let variants: [(pixels: Int, name: String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png"),
]

func drawIcon(pixels: Int, into url: URL) throws {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "make-icon", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unable to allocate bitmap"])
    }
    rep.size = NSSize(width: pixels, height: pixels)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    defer { NSGraphicsContext.restoreGraphicsState() }

    let size = CGFloat(pixels)
    let bounds = NSRect(x: 0, y: 0, width: size, height: size)
    let inset = size * 0.075
    let card = bounds.insetBy(dx: inset, dy: inset)
    let radius = size * 0.225

    // Outer soft shadow plate + rounded gradient body.
    let body = NSBezierPath(roundedRect: card, xRadius: radius, yRadius: radius)
    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.20, green: 0.23, blue: 0.58, alpha: 1.0),
        NSColor(calibratedRed: 0.075, green: 0.085, blue: 0.22, alpha: 1.0),
    ])
    gradient?.draw(in: body, angle: -62)

    // Accent glow in the upper-left corner.
    let glow = NSBezierPath(ovalIn: NSRect(x: size * 0.08, y: size * 0.48, width: size * 0.62, height: size * 0.62))
    NSGradient(colors: [
        NSColor(calibratedRed: 0.42, green: 0.47, blue: 1.0, alpha: 0.55),
        NSColor(calibratedRed: 0.42, green: 0.47, blue: 1.0, alpha: 0.0),
    ])?.draw(in: glow, relativeCenterPosition: NSPoint(x: -0.15, y: 0.15))

    // Subtle rim highlight.
    NSColor.white.withAlphaComponent(0.16).setStroke()
    let rim = NSBezierPath(roundedRect: card.insetBy(dx: size * 0.008, dy: size * 0.008), xRadius: radius, yRadius: radius)
    rim.lineWidth = max(1, size * 0.008)
    rim.stroke()

    // Central glyph: a stylized ring (matter) with a bright core.
    let center = NSPoint(x: size / 2, y: size / 2)
    let ringRadius = size * 0.215
    let ringWidth = max(1.5, size * 0.060)
    let ring = NSBezierPath(ovalIn: NSRect(x: center.x - ringRadius, y: center.y - ringRadius, width: ringRadius * 2, height: ringRadius * 2))
    ring.lineWidth = ringWidth
    NSColor.white.withAlphaComponent(0.94).setStroke()
    ring.stroke()

    let orbitRadius = size * 0.335
    let orbit = NSBezierPath(ovalIn: NSRect(x: center.x - orbitRadius, y: center.y - orbitRadius * 0.40, width: orbitRadius * 2, height: orbitRadius * 0.80))
    orbit.lineWidth = max(1, size * 0.022)
    orbit.transform(using: AffineTransform(rotationByDegrees: -28))
    NSColor.white.withAlphaComponent(0.45).setStroke()
    orbit.stroke()

    let coreRadius = size * 0.075
    let core = NSBezierPath(ovalIn: NSRect(x: center.x - coreRadius, y: center.y - coreRadius, width: coreRadius * 2, height: coreRadius * 2))
    NSColor(calibratedRed: 0.62, green: 0.68, blue: 1.0, alpha: 1.0).setFill()
    core.fill()

    // Small satellite on the orbit.
    let satellite = NSBezierPath(ovalIn: NSRect(x: center.x + size * 0.235, y: center.y + size * 0.105, width: size * 0.075, height: size * 0.075))
    NSColor.white.setFill()
    satellite.fill()

    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "make-icon", code: 2, userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"])
    }
    try data.write(to: url)
}

for variant in variants {
    try drawIcon(pixels: variant.pixels, into: iconsetURL.appendingPathComponent(variant.name))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconsetURL.path, "-o", outputURL.path]
try iconutil.run()
iconutil.waitUntilExit()
try? FileManager.default.removeItem(at: iconsetURL)
if iconutil.terminationStatus != 0 {
    FileHandle.standardError.write(Data("iconutil failed with status \(iconutil.terminationStatus)\n".utf8))
    exit(1)
}
print("Generated \(outputURL.path)")
