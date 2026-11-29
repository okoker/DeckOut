import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Drawing helpers for deck images: a black canvas, the 180° turn the N4 needs, JPEG encoding.
/// (The N3 keeps its own pipeline, `ImageLoader.loadAsJPEG`, unchanged.)
enum Canvas {

    /// Renders a `width`×`height` JPEG on a black background. `draw` paints in upright
    /// coordinates (CG, y up); with `turn180` the result is rotated so it reads upright on the deck.
    static func jpeg(width: Int, height: Int, turn180: Bool = true, quality: Double = 0.9,
                     draw: (CGContext) -> Void) -> Data? {
        guard let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        if turn180 {
            ctx.translateBy(x: CGFloat(width), y: CGFloat(height))
            ctx.rotate(by: .pi)
        }
        ctx.interpolationQuality = .high
        draw(ctx)
        guard let image = ctx.makeImage() else { return nil }
        return encodeJPEG(image, quality: quality)
    }

    static func encodeJPEG(_ image: CGImage, quality: Double = 0.9) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, "public.jpeg" as CFString, 1, nil)
        else { return nil }
        let opts: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(dest, image, opts as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    /// Decodes the first image in a file. Nil, with a log line, when the file is missing,
    /// undecodable, or larger than `maxDimension` pixels on a side (icons only — not photos).
    static func loadImage(path: String, maxDimension: Int = 1024) -> CGImage? {
        firstImage(CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil), path: path,
                   maxDimension: maxDimension)
    }

    /// The same from the file's bytes, already read: `path` names the file in the log lines, and its extension
    /// tells the decoder the type, as it does when decoding from the path.
    static func loadImage(data: Data, path: String, maxDimension: Int = 1024) -> CGImage? {
        var options: [CFString: Any] = [:]
        if let type = UTType(filenameExtension: (path as NSString).pathExtension) {
            options[kCGImageSourceTypeIdentifierHint] = type.identifier
        }
        return firstImage(CGImageSourceCreateWithData(data as CFData, options as CFDictionary), path: path,
                          maxDimension: maxDimension)
    }

    private static func firstImage(_ source: CGImageSource?, path: String, maxDimension: Int) -> CGImage? {
        guard let source, CGImageSourceGetCount(source) > 0 else {
            print("Warning: could not load image at \(path)")
            return nil
        }
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let pw = props[kCGImagePropertyPixelWidth] as? Int,
           let ph = props[kCGImagePropertyPixelHeight] as? Int,
           pw > maxDimension || ph > maxDimension {
            print("Warning: image too large (\(pw)x\(ph), max \(maxDimension)px) at \(path)")
            return nil
        }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            print("Warning: could not decode image at \(path)")
            return nil
        }
        return image
    }

    /// The largest rect with `size`'s proportions that fits in `bounds`, centred.
    static func aspectFit(_ size: CGSize, in bounds: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return bounds }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let w = size.width * scale, h = size.height * scale
        return CGRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
    }

    /// Loads an icon, trims its transparent padding and draws it fitted inside a black
    /// `width`×`height` tile with `margin` on every side, turned 180°.
    static func iconTile(path: String, width: Int, height: Int, margin: CGFloat = 4) -> Data? {
        iconTile(trimmed(loadImage(path: path)), width: width, height: height, margin: margin)
    }

    /// The same tile from the icon file's bytes, already read (`path` names it in the log lines and gives its type).
    static func iconTile(data: Data, path: String, width: Int, height: Int, margin: CGFloat = 4) -> Data? {
        iconTile(trimmed(loadImage(data: data, path: path)), width: width, height: height, margin: margin)
    }

    private static func iconTile(_ icon: CGImage?, width: Int, height: Int, margin: CGFloat) -> Data? {
        guard let icon else { return nil }
        return jpeg(width: width, height: height) { ctx in
            ctx.draw(icon, in: iconRect(icon, width: width, height: height, margin: margin))
        }
    }

    /// The same tile upright, as a person sees it on the deck (the config app's drawing).
    static func iconTileImage(path: String, width: Int, height: Int, margin: CGFloat = 4) -> CGImage? {
        guard let icon = trimmed(loadImage(path: path)) else { return nil }
        return image(width: width, height: height) { ctx in
            ctx.draw(icon, in: iconRect(icon, width: width, height: height, margin: margin))
        }
    }

    /// A `width`×`height` image on black, drawn upright (CG, y up).
    static func image(width: Int, height: Int, draw: (CGContext) -> Void) -> CGImage? {
        guard let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.interpolationQuality = .high
        draw(ctx)
        return ctx.makeImage()
    }

    /// The icon with its transparent padding trimmed.
    private static func trimmed(_ icon: CGImage?) -> CGImage? {
        guard let icon else { return nil }
        return ImageLoader.trimTransparency(icon) ?? icon
    }

    private static func iconRect(_ icon: CGImage, width: Int, height: Int, margin: CGFloat) -> CGRect {
        let box = CGRect(x: 0, y: 0, width: width, height: height).insetBy(dx: margin, dy: margin)
        return aspectFit(CGSize(width: icon.width, height: icon.height), in: box)
    }
}

// MARK: - Text

extension Canvas {

    /// The system font in its rounded design (falls back to the plain system font).
    static func font(size: CGFloat, weight: NSFont.Weight = .bold) -> CTFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        if let rounded = base.fontDescriptor.withDesign(.rounded), let font = NSFont(descriptor: rounded, size: size) {
            return font as CTFont
        }
        return base as CTFont
    }

    static func color(_ hex: UInt32) -> CGColor {
        CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    /// One line of text, its glyphs centred on `center` (upright coordinates).
    /// `runs` lets parts of the line use their own size or colour, e.g. a smaller "%".
    static func drawText(_ runs: [(String, CTFont, CGColor)], in ctx: CGContext, center: CGPoint) {
        let text = NSMutableAttributedString()
        for (string, font, color) in runs {
            text.append(NSAttributedString(string: string, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            ]))
        }
        let line = CTLineCreateWithAttributedString(text)
        // Emoji are bitmap glyphs without paths, so their path bounds are empty and they would draw off-centre.
        let hasEmoji = runs.contains { containsEmoji($0.0) }
        // Image bounds are measured from the context's text position, which CTLineDraw leaves at the end of the
        // last line drawn: reset it first or every later emoji is measured off by that advance.
        ctx.textMatrix = .identity
        ctx.textPosition = .zero
        let bounds = hasEmoji ? CTLineGetImageBounds(line, ctx) : CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: center.x - bounds.midX, y: center.y - bounds.midY)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    /// True when the string holds an emoji: a scalar shown as one by default, or one followed by U+FE0F.
    static func containsEmoji(_ string: String) -> Bool {
        let scalars = Array(string.unicodeScalars)
        for (i, scalar) in scalars.enumerated() {
            if scalar.properties.isEmojiPresentation { return true }
            if scalar.properties.isEmoji, i + 1 < scalars.count, scalars[i + 1].value == 0xFE0F { return true }
        }
        return false
    }

    /// The width of one line of text in points.
    static func textWidth(_ string: String, font: CTFont) -> CGFloat {
        let attributed = NSAttributedString(string: string, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font])
        return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(attributed), nil, nil, nil))
    }

    static func drawText(_ string: String, in ctx: CGContext, center: CGPoint, font: CTFont, color: CGColor) {
        drawText([(string, font, color)], in: ctx, center: center)
    }
}
