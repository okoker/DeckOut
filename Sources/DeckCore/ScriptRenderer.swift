import AppKit
import CoreGraphics
import Foundation
import ImageIO

/// Drawing a script block: lines of text, the weather's blue cards, the test card for a broken script, and the
/// grey version shown while the Mac is offline.
extension StripRenderer {

    private static let palette: [ScriptColor: CGColor] = [
        .red: Canvas.color(0xFF453A), .amber: Canvas.color(0xFFB340), .green: Canvas.color(0x30D158),
    ]

    /// `text` at the largest size from `start` down to `minimum`, a point at a time, that fits `width`.
    /// Still too wide at `minimum`: cut, with "…" at the end.
    static func fitted(_ text: String, start: CGFloat, minimum: CGFloat, width: CGFloat,
                       weight: NSFont.Weight) -> (text: String, size: CGFloat) {
        var size = start
        while size > minimum, Canvas.textWidth(text, font: Canvas.font(size: size, weight: weight)) > width {
            size -= 1
        }
        size = max(size, minimum)
        let font = Canvas.font(size: size, weight: weight)
        guard Canvas.textWidth(text, font: font) > width else { return (text, size) }
        var cut = text
        while !cut.isEmpty, Canvas.textWidth(cut + "…", font: font) > width { cut.removeLast() }
        return (cut + "…", size)
    }

    /// A script's reading as a strip block: text lines, or up to four cards. `label` sits small at the bottom of
    /// a text block (a card carries its own).
    static func script(_ reading: ScriptReading, label: String) -> Data {
        Canvas.jpeg(width: width, height: height) { ctx in
            switch reading.layout {
            case .text(let lines): drawTextLines(lines, label: label, in: ctx)
            case .columns(let columns): drawCards(columns, in: ctx)
            }
        } ?? blank()
    }

    private static func drawTextLines(_ lines: [ScriptLine], label: String, in ctx: CGContext) {
        let two = lines.count > 1
        if let first = lines.first {
            let fit = fitted(first.text, start: two ? 34 : 38, minimum: 16, width: 160, weight: .bold)
            Canvas.drawText(fit.text, in: ctx, center: CGPoint(x: 88, y: two ? 68 : 60),
                            font: Canvas.font(size: fit.size, weight: .bold),
                            color: first.color.flatMap { palette[$0] } ?? textColor)
        }
        if two {
            let second = lines[1]
            let fit = fitted(second.text, start: 16, minimum: 11, width: 160, weight: .semibold)
            Canvas.drawText(fit.text, in: ctx, center: CGPoint(x: 88, y: 40),
                            font: Canvas.font(size: fit.size, weight: .semibold),
                            color: second.color.flatMap { palette[$0] } ?? dimText)
        }
        Canvas.drawText(label, in: ctx, center: CGPoint(x: 88, y: 18),
                        font: Canvas.font(size: 12, weight: .semibold), color: dimText)
    }

    /// Rounded blue cards in a 2 px margin with 2 px gaps; one gradient runs across all of them.
    private static func drawCards(_ columns: [ScriptColumn], in ctx: CGContext) {
        let n = max(1, min(4, columns.count))
        let area = CGRect(x: 2, y: 2, width: width - 4, height: height - 4)
        let cardWidth = (area.width - 2 * CGFloat(n - 1)) / CGFloat(n)
        let blue = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [Canvas.color(0x22ACD8), Canvas.color(0x1B8ED2), Canvas.color(0x1E82D0)] as CFArray,
                              locations: [0, 0.5, 1])!
        let white = Canvas.color(0xFFFFFF)
        let gloss = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [CGColor(red: 1, green: 1, blue: 1, alpha: 0.12),
                                        CGColor(red: 1, green: 1, blue: 1, alpha: 0)] as CFArray,
                               locations: [0, 1])!
        for (i, column) in columns.prefix(n).enumerated() {
            let card = CGRect(x: area.minX + CGFloat(i) * (cardWidth + 2), y: area.minY,
                              width: cardWidth, height: area.height)
            ctx.saveGState()
            ctx.addPath(CGPath(roundedRect: card, cornerWidth: 7, cornerHeight: 7, transform: nil))
            ctx.clip()
            ctx.drawLinearGradient(blue, start: CGPoint(x: area.minX, y: area.maxY),
                                   end: CGPoint(x: area.maxX, y: area.minY), options: [])
            ctx.drawLinearGradient(gloss, start: CGPoint(x: card.midX, y: card.maxY),
                                   end: CGPoint(x: card.midX, y: card.minY), options: [])
            ctx.restoreGState()

            func put(_ text: String, start: CGFloat, weight: NSFont.Weight, at fraction: CGFloat) {
                let fit = fitted(text, start: start, minimum: 10, width: cardWidth - 4, weight: weight)
                Canvas.drawText(fit.text, in: ctx, center: CGPoint(x: card.midX, y: area.minY + area.height * fraction),
                                font: Canvas.font(size: fit.size, weight: weight), color: white)
            }
            if let top = column.top, !top.isEmpty { put(top, start: 26, weight: .bold, at: 0.76) }
            put(column.figure, start: 25, weight: .bold, at: 0.44)
            put(column.label, start: 12, weight: .heavy, at: 0.15)
        }
    }

    /// The TV test card: colour bars, the reversed row, and `label` in white on black below. Shown when the script
    /// fails, so the block never lies with an old reading.
    static func testCard(label: String) -> Data {
        let bars: [UInt32] = [0xF0F0F0, 0xFFFF00, 0x00FFFF, 0x00FF00, 0xFF00FF, 0xED1C24, 0x0000FF]
        let reversed: [UInt32] = [0x0000FF, 0x000000, 0xFF00FF, 0x000000, 0x00FFFF, 0x000000, 0xFFFFFF]
        return Canvas.jpeg(width: width, height: height) { ctx in
            let barWidth = CGFloat(width) / CGFloat(bars.count)
            for (i, hex) in bars.enumerated() {
                ctx.setFillColor(Canvas.color(hex))
                ctx.fill(CGRect(x: CGFloat(i) * barWidth, y: 40, width: barWidth + 1, height: CGFloat(height) - 40))
            }
            for (i, hex) in reversed.enumerated() {
                ctx.setFillColor(Canvas.color(hex))
                ctx.fill(CGRect(x: CGFloat(i) * barWidth, y: 30, width: barWidth + 1, height: 10))
            }
            Canvas.drawText(label, in: ctx, center: CGPoint(x: 88, y: 15),
                            font: Canvas.font(size: 12, weight: .semibold), color: Canvas.color(0xFFFFFF))
        } ?? blank()
    }

    /// The same picture in grey, re-encoded from an RGB context: the deck has only ever been sent RGB JPEGs.
    /// The pixels are already turned, so nothing is turned again. Undecodable input comes back unchanged.
    static func blackAndWhite(_ jpeg: Data) -> Data {
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let greyContext = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                          bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return jpeg }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        greyContext.draw(image, in: rect)
        guard let grey = greyContext.makeImage(),
              let rgbContext = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                         bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return jpeg }
        rgbContext.draw(grey, in: rect)
        guard let rgb = rgbContext.makeImage() else { return jpeg }
        return Canvas.encodeJPEG(rgb, quality: 0.9) ?? jpeg
    }
}
