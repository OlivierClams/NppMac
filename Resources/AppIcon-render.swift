import AppKit
import CoreText

// Draws the NppMac application icon at 1024x1024.
// Usage: swift Resources/AppIcon-render.swift [output.png]

let canvas: CGFloat = 1024
let outputPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Resources/AppIcon-1024.png"

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha)
}

func roundedPath(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func linearGradient(_ ctx: CGContext, path: CGPath, from: CGPoint, to: CGPoint,
                    colors: [NSColor], locations: [CGFloat]) {
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: colors.map { $0.cgColor } as CFArray,
                              locations: locations)!
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(gradient, start: from, end: to,
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

func radialGradient(_ ctx: CGContext, center: CGPoint, radius: CGFloat,
                    colors: [NSColor], locations: [CGFloat]) {
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: colors.map { $0.cgColor } as CFArray,
                              locations: locations)!
    ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                           endCenter: center, endRadius: radius,
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                           pixelsWide: Int(canvas), pixelsHigh: Int(canvas),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                           isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
let base = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = base
let ctx = base.cgContext
ctx.setShouldAntialias(true)
ctx.clear(CGRect(x: 0, y: 0, width: canvas, height: canvas))
// Work in a top-left origin coordinate system.
ctx.translateBy(x: 0, y: canvas)
ctx.scaleBy(x: 1, y: -1)

// MARK: - Full-bleed tile artwork
// macOS applies its own rounded-rectangle mask to app icons, so the artwork
// fills the whole square and stays opaque right into the corners.

let tileRect = CGRect(x: 0, y: 0, width: canvas, height: canvas)
let tile = CGPath(rect: tileRect, transform: nil)

linearGradient(ctx, path: tile,
               from: CGPoint(x: 500, y: 0), to: CGPoint(x: 540, y: canvas),
               colors: [color(0x3B4650), color(0x1A2026), color(0x0D1116)],
               locations: [0, 0.52, 1])

ctx.saveGState()
ctx.addPath(tile)
ctx.clip()

// Soft green halo behind the page, upper-left.
radialGradient(ctx, center: CGPoint(x: 340, y: 280), radius: 560,
               colors: [color(0x6ED64F, 0.28), color(0x6ED64F, 0.08), color(0x6ED64F, 0)],
               locations: [0, 0.55, 1])

// Glassy diagonal sweep.
let sheen = CGMutablePath()
sheen.move(to: CGPoint(x: 0, y: 500))
sheen.addLine(to: CGPoint(x: 480, y: 0))
sheen.addLine(to: CGPoint(x: 740, y: 0))
sheen.addLine(to: CGPoint(x: 0, y: 840))
sheen.closeSubpath()
ctx.saveGState()
ctx.addPath(sheen)
ctx.clip()
linearGradient(ctx, path: sheen,
               from: CGPoint(x: 260, y: 40), to: CGPoint(x: 520, y: 680),
               colors: [color(0xFFFFFF, 0.08), color(0xFFFFFF, 0)],
               locations: [0, 1])
ctx.restoreGState()

// Subtle top-edge highlight.
linearGradient(ctx, path: roundedPath(CGRect(x: 0, y: 0, width: canvas, height: 230), 0),
               from: CGPoint(x: 512, y: 0), to: CGPoint(x: 512, y: 230),
               colors: [color(0xFFFFFF, 0.11), color(0xFFFFFF, 0)],
               locations: [0, 1])
ctx.restoreGState()

// MARK: - Document page

let pageCenter = CGPoint(x: 500, y: 438)
let pageSize = CGSize(width: 424, height: 528)
let pageAngle = -6.0 * CGFloat.pi / 180

ctx.saveGState()
ctx.translateBy(x: pageCenter.x, y: pageCenter.y)
ctx.rotate(by: pageAngle)

let pageRect = CGRect(x: -pageSize.width / 2, y: -pageSize.height / 2,
                      width: pageSize.width, height: pageSize.height)
let pagePath = roundedPath(pageRect, 30)

// Page drop shadow.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 26), blur: 38,
              color: color(0x000000, 0.52).cgColor)
ctx.addPath(pagePath)
ctx.setFillColor(color(0xF5F7F1).cgColor)
ctx.fillPath()
ctx.restoreGState()

linearGradient(ctx, path: pagePath,
               from: CGPoint(x: -180, y: -260), to: CGPoint(x: 210, y: 270),
               colors: [color(0xFFFFFF), color(0xF4F7F0), color(0xE3EADF)],
               locations: [0, 0.62, 1])

// Folded top-right corner.
let foldSize: CGFloat = 88
let fold = CGMutablePath()
fold.move(to: CGPoint(x: pageRect.maxX - foldSize, y: pageRect.minY))
fold.addLine(to: CGPoint(x: pageRect.maxX, y: pageRect.minY + foldSize))
fold.addLine(to: CGPoint(x: pageRect.maxX - foldSize, y: pageRect.minY + foldSize))
fold.closeSubpath()
ctx.saveGState()
ctx.addPath(fold)
ctx.clip()
linearGradient(ctx, path: fold,
               from: CGPoint(x: pageRect.maxX - foldSize, y: pageRect.minY),
               to: CGPoint(x: pageRect.maxX, y: pageRect.minY + foldSize),
               colors: [color(0xD3DDD0), color(0xA9B7A5)],
               locations: [0, 1])
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(fold)
ctx.setStrokeColor(color(0x8C9C89, 0.5).cgColor)
ctx.setLineWidth(2)
ctx.strokePath()
ctx.restoreGState()

// Small green index tab at the top of the page.
let tabPath = roundedPath(CGRect(x: -160, y: -216, width: 92, height: 18), 9)
linearGradient(ctx, path: tabPath,
               from: CGPoint(x: -160, y: -216), to: CGPoint(x: -68, y: -198),
               colors: [color(0x8AE96A), color(0x4FB83A)],
               locations: [0, 1])

// Header rule.
let headerLine = roundedPath(CGRect(x: -46, y: -214, width: 192, height: 14), 7)
ctx.addPath(headerLine)
ctx.setFillColor(color(0xB9C5B5, 0.85).cgColor)
ctx.fillPath()

// Code lines: indentation markers plus varying statement lengths.
let lineHeight: CGFloat = 15
let lineRadius: CGFloat = 7.5
let codeLines: [(CGFloat, CGFloat, UInt32)] = [
    (-160, 72, 0x5BC744), (-78, 208, 0x9EADA0),
    (-128, 56, 0x5BC744), (-62, 174, 0x9EADA0),
    (-128, 94, 0x5BC744), (-24, 136, 0x9EADA0),
    (-160, 58, 0x5BC744), (-92, 188, 0x9EADA0),
    (-160, 42, 0x5BC744), (-108, 112, 0x9EADA0)
]
for (index, line) in codeLines.enumerated() {
    let y = -150 + CGFloat(index) * 31
    let path = roundedPath(CGRect(x: line.0, y: y, width: line.1, height: lineHeight), lineRadius)
    ctx.addPath(path)
    ctx.setFillColor(color(line.2, index % 2 == 0 ? 0.95 : 0.74).cgColor)
    ctx.fillPath()
}

// Hex badge on the lower-right of the page.
let badgeRect = CGRect(x: 40, y: 102, width: 148, height: 148)
let badgePath = roundedPath(badgeRect, 32)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 16,
              color: color(0x000000, 0.35).cgColor)
ctx.addPath(badgePath)
ctx.setFillColor(color(0x10161B).cgColor)
ctx.fillPath()
ctx.restoreGState()

linearGradient(ctx, path: badgePath,
               from: CGPoint(x: 40, y: 102), to: CGPoint(x: 188, y: 250),
               colors: [color(0x222D33), color(0x0E1317)],
               locations: [0, 1])
ctx.saveGState()
ctx.addPath(roundedPath(badgeRect.insetBy(dx: 2.5, dy: 2.5), 29.5))
ctx.setStrokeColor(color(0x6FD451, 0.55).cgColor)
ctx.setLineWidth(3)
ctx.strokePath()
ctx.restoreGState()

// "0F" in monospaced type.
let font = NSFont(name: "Menlo-Bold", size: 52)
    ?? NSFont.monospacedSystemFont(ofSize: 52, weight: .bold)
let text = NSAttributedString(string: "0F", attributes: [
    .font: font,
    .foregroundColor: color(0xF7FAF5),
    .kern: 1.0
])
let line = CTLineCreateWithAttributedString(text)
var ascent: CGFloat = 0
var descent: CGFloat = 0
let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
ctx.saveGState()
ctx.textMatrix = .identity
ctx.translateBy(x: badgeRect.midX - width / 2,
                y: badgeRect.minY + 25 + ascent + (96 - ascent - descent) / 2)
ctx.scaleBy(x: 1, y: -1)
ctx.textPosition = .zero
CTLineDraw(line, ctx)
ctx.restoreGState()

// Tiny 4x2 hex grid under the label.
for row in 0..<2 {
    for column in 0..<4 {
        let dot = CGRect(x: badgeRect.minX + 32 + CGFloat(column) * 22,
                         y: badgeRect.minY + 96 + CGFloat(row) * 18,
                         width: 8, height: 8)
        ctx.addPath(CGPath(ellipseIn: dot, transform: nil))
        ctx.setFillColor(color(0x6FD451, row == 0 ? 0.9 : 0.5).cgColor)
        ctx.fillPath()
    }
}

ctx.restoreGState()

// MARK: - Pencil

ctx.saveGState()
ctx.translateBy(x: 372, y: 686)
ctx.rotate(by: -44.0 * CGFloat.pi / 180)

let pencilLength: CGFloat = 310
let pencilWidth: CGFloat = 58
let pencilRect = CGRect(x: -pencilLength / 2, y: -pencilWidth / 2,
                        width: pencilLength, height: pencilWidth)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 4, height: 16), blur: 22,
              color: color(0x000000, 0.45).cgColor)
ctx.addPath(roundedPath(pencilRect, 18))
ctx.setFillColor(color(0x57C63F).cgColor)
ctx.fillPath()
ctx.restoreGState()

linearGradient(ctx, path: roundedPath(pencilRect, 18),
               from: CGPoint(x: 0, y: -pencilWidth / 2),
               to: CGPoint(x: 0, y: pencilWidth / 2),
               colors: [color(0x9AF078), color(0x60CC45), color(0x2E8F27)],
               locations: [0, 0.48, 1])

// Highlight along the top of the pencil.
let pencilHighlight = roundedPath(CGRect(x: -pencilLength / 2 + 24,
                                         y: -pencilWidth / 2 + 8,
                                         width: pencilLength - 78, height: 10), 5)
ctx.addPath(pencilHighlight)
ctx.setFillColor(color(0xE8FFD9, 0.42).cgColor)
ctx.fillPath()

// Wooden tip and graphite point at the right end.
let tip = CGMutablePath()
tip.move(to: CGPoint(x: pencilRect.maxX, y: -pencilWidth / 2))
tip.addLine(to: CGPoint(x: pencilRect.maxX + 54, y: 0))
tip.addLine(to: CGPoint(x: pencilRect.maxX, y: pencilWidth / 2))
tip.closeSubpath()
ctx.saveGState()
ctx.addPath(tip)
ctx.clip()
linearGradient(ctx, path: tip,
               from: CGPoint(x: pencilRect.maxX, y: -pencilWidth / 2),
               to: CGPoint(x: pencilRect.maxX + 54, y: 0),
               colors: [color(0xE8C98D), color(0xC49A55)],
               locations: [0, 1])
ctx.restoreGState()

let point = CGMutablePath()
point.move(to: CGPoint(x: pencilRect.maxX + 34, y: -13))
point.addLine(to: CGPoint(x: pencilRect.maxX + 54, y: 0))
point.addLine(to: CGPoint(x: pencilRect.maxX + 34, y: 13))
point.closeSubpath()
ctx.addPath(point)
ctx.setFillColor(color(0x2A2E2B).cgColor)
ctx.fillPath()

// Ferrule at the left end.
let ferruleRect = CGRect(x: pencilRect.minX, y: -pencilWidth / 2,
                         width: 28, height: pencilWidth)
ctx.saveGState()
ctx.addPath(roundedPath(ferruleRect, 12))
ctx.setFillColor(color(0x4A5550).cgColor)
ctx.fillPath()
ctx.restoreGState()
let ferruleLine = roundedPath(CGRect(x: pencilRect.minX + 8, y: -pencilWidth / 2 + 6,
                                     width: 5, height: pencilWidth - 12), 2.5)
ctx.addPath(ferruleLine)
ctx.setFillColor(color(0xAEBDB2, 0.55).cgColor)
ctx.fillPath()

ctx.restoreGState()

// MARK: - Save

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    fputs("Could not encode PNG\n", stderr)
    exit(1)
}
try png.write(to: URL(fileURLWithPath: outputPath))
print("Wrote \(outputPath) (\(rep.pixelsWide)x\(rep.pixelsHigh))")
