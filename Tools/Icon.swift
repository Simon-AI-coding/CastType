import AppKit
import CoreText

// Draw on a 1024-point grid with the same exterior margin at every resolution.
let canvas: CGFloat = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ivory = CGColor(srgbRed: 1, green: 0.985, blue: 0.945, alpha: 1)
let background = CGGradient(colorsSpace: space, colors: [
    CGColor(srgbRed: 0.41, green: 0.47, blue: 1, alpha: 1),
    CGColor(srgbRed: 0.27, green: 0.31, blue: 0.91, alpha: 1),
    CGColor(srgbRed: 0.18, green: 0.15, blue: 0.62, alpha: 1)
] as CFArray, locations: nil)!

// Use the visible bounds of the glyph so both letters share a precise baseline.
func capitalA(height: CGFloat, weight: NSFont.Weight) -> CGPath {
    let base = NSFont.systemFont(ofSize: canvas, weight: weight)
    let descriptor = base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor
    let font = NSFont(descriptor: descriptor, size: canvas) ?? base
    var character = UniChar(Unicode.Scalar("A").value)
    var glyph = CGGlyph()
    precondition(CTFontGetGlyphsForCharacters(font, &character, &glyph, 1))
    let path = CTFontCreatePathForGlyph(font, glyph, nil)!
    let box = path.boundingBoxOfPath
    let scale = height / box.height
    var transform = CGAffineTransform(scaleX: scale, y: scale)
        .translatedBy(x: -box.minX, y: -box.minY)
    return path.copy(using: &transform)!
}

func draw(in context: CGContext, pixels: Int) {
    let scale = CGFloat(pixels) / canvas
    context.scaleBy(x: scale, y: scale)
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let panel = CGPath(roundedRect: tile, cornerWidth: 187, cornerHeight: 187, transform: nil)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -9 * scale), blur: 20 * scale,
                      color: CGColor(gray: 0, alpha: 0.26))
    context.setFillColor(CGColor(gray: 0.18, alpha: 1))
    context.addPath(panel)
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(panel)
    context.clip()
    context.drawLinearGradient(background,
                               start: CGPoint(x: tile.minX, y: tile.maxY),
                               end: CGPoint(x: tile.maxX, y: tile.minY), options: [])
    context.setStrokeColor(CGColor(gray: 1, alpha: 0.16))
    context.setLineWidth(6)
    context.addPath(panel)
    context.strokePath()
    context.restoreGState()

    // Strengthen thin strokes at Finder's smallest list sizes.
    let compact = pixels <= 32
    let frame = CGRect(x: 214, y: 354, width: 596, height: 412)
    context.setLineCap(.round)
    context.setStrokeColor(ivory)
    context.setLineWidth(compact ? 56 : 42)
    context.addPath(CGPath(roundedRect: frame, cornerWidth: 54, cornerHeight: 54, transform: nil))
    context.move(to: CGPoint(x: frame.midX, y: frame.minY))
    context.addLine(to: CGPoint(x: frame.midX, y: 254))
    context.move(to: CGPoint(x: frame.midX - 104, y: 254))
    context.addLine(to: CGPoint(x: frame.midX + 104, y: 254))
    context.strokePath()

    let small = capitalA(height: compact ? 166 : 153, weight: .bold)
    let large = capitalA(height: 239, weight: .bold)
    let gap: CGFloat = compact ? 32 : 25
    let width = small.boundingBoxOfPath.width + gap + large.boundingBoxOfPath.width
    let baseline = frame.midY - large.boundingBoxOfPath.height / 2
    context.translateBy(x: frame.midX - width / 2, y: baseline)
    context.setFillColor(ivory)
    context.addPath(small)
    context.translateBy(x: small.boundingBoxOfPath.width + gap, y: 0)
    context.addPath(large)
    context.fillPath()
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let output = root.appendingPathComponent("build/CastType.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for density in [1, 2] {
        let pixels = points * density
        let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(in: context, pixels: pixels)
        let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
        let suffix = density == 1 ? "" : "@2x"
        let file = output.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
        try bitmap.representation(using: .png, properties: [:])!.write(to: file, options: .atomic)
    }
}
