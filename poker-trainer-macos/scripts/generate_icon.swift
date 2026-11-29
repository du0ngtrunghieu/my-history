import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output_png_path>\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()

guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: size * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("Failed to create CGContext\n", stderr)
    exit(1)
}

let rect = CGRect(x: 0, y: 0, width: size, height: size)

// Rounded macOS squircle background
let cornerRadius: CGFloat = 224
let bgPath = CGPath(roundedRect: rect.insetBy(dx: 24, dy: 24), cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
ctx.addPath(bgPath)
ctx.clip()

let bgColors = [
    CGColor(red: 0.06, green: 0.25, blue: 0.18, alpha: 1.0),
    CGColor(red: 0.03, green: 0.09, blue: 0.08, alpha: 1.0)
] as CFArray
if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(grad, start: CGPoint(x: 512, y: 1000), end: CGPoint(x: 512, y: 24), options: [])
}

// Outer gold poker chip ring
let center = CGPoint(x: 512, y: 512)
let outerRadius: CGFloat = 370
ctx.setStrokeColor(CGColor(red: 0.85, green: 0.69, blue: 0.37, alpha: 0.95))
ctx.setLineWidth(38)
ctx.setLineDash(phase: 0, lengths: [62, 34])
ctx.addEllipse(in: CGRect(x: center.x - outerRadius, y: center.y - outerRadius, width: outerRadius * 2, height: outerRadius * 2))
ctx.strokePath()

// Inner thin gold circle
ctx.setLineDash(phase: 0, lengths: [])
ctx.setLineWidth(10)
ctx.setStrokeColor(CGColor(red: 0.85, green: 0.69, blue: 0.37, alpha: 0.70))
let innerRadius: CGFloat = 310
ctx.addEllipse(in: CGRect(x: center.x - innerRadius, y: center.y - innerRadius, width: innerRadius * 2, height: innerRadius * 2))
ctx.strokePath()

// White playing card in center
let cardRect = CGRect(x: 342, y: 270, width: 340, height: 484)
let cardPath = CGPath(roundedRect: cardRect, cornerWidth: 36, cornerHeight: 36, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 32, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.6))
ctx.setFillColor(CGColor(red: 0.98, green: 0.98, blue: 0.97, alpha: 1.0))
ctx.addPath(cardPath)
ctx.fillPath()
ctx.restoreGState()

ctx.setStrokeColor(CGColor(red: 0.85, green: 0.69, blue: 0.37, alpha: 1.0))
ctx.setLineWidth(8)
ctx.addPath(cardPath)
ctx.strokePath()

// Draw "A♠" using NSGraphicsContext
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
let image = NSImage(size: NSSize(width: size, height: size))
image.addRepresentation(rep)

let finalRep = NSBitmapImageRep(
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
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: finalRep)
image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))

let spadeAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 230, weight: .bold),
    .foregroundColor: NSColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1.0)
]
let spade = NSAttributedString(string: "♠", attributes: spadeAttrs)
let spadeSize = spade.size()
spade.draw(at: NSPoint(x: 512 - spadeSize.width / 2, y: 470 - spadeSize.height / 2))

let rankAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 98, weight: .black),
    .foregroundColor: NSColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1.0)
]
let rankStr = NSAttributedString(string: "A", attributes: rankAttrs)
rankStr.draw(at: NSPoint(x: 372, y: 632))

let badgeAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.monospacedDigitSystemFont(ofSize: 44, weight: .heavy),
    .foregroundColor: NSColor(red: 0.72, green: 0.52, blue: 0.14, alpha: 1.0)
]
let badge = NSAttributedString(string: "$5/$10", attributes: badgeAttrs)
let bSize = badge.size()
badge.draw(at: NSPoint(x: 512 - bSize.width / 2, y: 295))

NSGraphicsContext.restoreGraphicsState()

guard let pngData = finalRep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}
try pngData.write(to: URL(fileURLWithPath: outputPath))
print("Generated icon PNG at \(outputPath)")
