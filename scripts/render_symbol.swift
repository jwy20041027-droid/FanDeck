import AppKit
import Foundation

// Renders the SF Symbol "fanblades.fill" as a transparent-background PNG.
// make_icon.py only needs its alpha channel; colour is applied in Pillow.
let arguments = CommandLine.arguments
let outputPath = arguments.count > 1 ? arguments[1] : "fan_symbol.png"
let side = 1024

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: side,
    pixelsHigh: side,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Unable to allocate bitmap\n", stderr)
    exit(1)
}
rep.size = NSSize(width: side, height: side)

NSGraphicsContext.saveGraphicsState()
guard let context = NSGraphicsContext(bitmapImageRep: rep) else {
    fputs("Unable to create graphics context\n", stderr)
    exit(1)
}
NSGraphicsContext.current = context
NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: side, height: side).fill(using: .copy)

let configuration = NSImage.SymbolConfiguration(pointSize: 1000, weight: .medium)
guard let symbol = NSImage(systemSymbolName: "fanblades.fill", accessibilityDescription: nil)?
    .withSymbolConfiguration(configuration) else {
    fputs("Unable to load fanblades.fill symbol\n", stderr)
    exit(2)
}

let symbolSize = symbol.size
let maxSide: CGFloat = 880
let scale = min(maxSide / symbolSize.width, maxSide / symbolSize.height)
let drawSize = NSSize(width: symbolSize.width * scale, height: symbolSize.height * scale)
let drawRect = NSRect(
    x: (CGFloat(side) - drawSize.width) / 2,
    y: (CGFloat(side) - drawSize.height) / 2,
    width: drawSize.width,
    height: drawSize.height
)
NSColor.black.set()
symbol.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    fputs("Unable to encode PNG\n", stderr)
    exit(3)
}
try png.write(to: URL(fileURLWithPath: outputPath))
