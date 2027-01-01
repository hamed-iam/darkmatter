#!/usr/bin/env swift
// Generates an .icns app icon for Dark Matter from the 1024px brand artwork.
// Usage: swift scripts/make-icon.swift <output.icns> [source.png]
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count >= 2 else {
    FileHandle.standardError.write(Data("usage: make-icon.swift <output.icns> [source.png]\n".utf8))
    exit(1)
}

let fileManager = FileManager.default
let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let defaultSource = fileManager.currentDirectoryPath + "/packaging/macos/AppIcon-1024.png"
let sourceURL = URL(fileURLWithPath: CommandLine.arguments.count >= 3 ? CommandLine.arguments[2] : defaultSource)

guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
      let sourceImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    FileHandle.standardError.write(Data("Unable to read icon source at \(sourceURL.path)\n".utf8))
    exit(1)
}

let iconsetURL = fileManager.temporaryDirectory.appendingPathComponent("DarkMatter-\(UUID().uuidString).iconset")
try fileManager.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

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
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let context = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: pixels * 4,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        throw NSError(domain: "make-icon", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unable to allocate bitmap"])
    }

    context.interpolationQuality = .high
    context.clear(CGRect(x: 0, y: 0, width: pixels, height: pixels))

    // Leave standard macOS transparent padding around the icon artwork.
    let inset = CGFloat(pixels) * 0.10
    let content = CGRect(x: inset, y: inset, width: CGFloat(pixels) - inset * 2, height: CGFloat(pixels) - inset * 2)
    context.draw(sourceImage, in: content)

    guard let rendered = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "make-icon", code: 2, userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"])
    }
    CGImageDestinationAddImage(destination, rendered, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw NSError(domain: "make-icon", code: 2, userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"])
    }
}

for variant in variants {
    try drawIcon(pixels: variant.pixels, into: iconsetURL.appendingPathComponent(variant.name))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconsetURL.path, "-o", outputURL.path]
try iconutil.run()
iconutil.waitUntilExit()
try? fileManager.removeItem(at: iconsetURL)
if iconutil.terminationStatus != 0 {
    FileHandle.standardError.write(Data("iconutil failed with status \(iconutil.terminationStatus)\n".utf8))
    exit(1)
}
print("Generated \(outputURL.path)")
