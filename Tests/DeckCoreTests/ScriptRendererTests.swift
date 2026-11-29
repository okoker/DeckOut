import CoreGraphics
import Foundation
import Testing
@testable import DeckCore

/// Image pixel of a point given in upright tile coordinates (CG, y up): the tile is turned 180°,
/// so upright (x, y) lands at image column 176 − x, row y counted from the top.
private func uprightPixel(_ img: CGImage, _ x: Int, _ yUp: Int) -> (r: Int, g: Int, b: Int) {
    pixel(img, StripRenderer.width - x, yUp)
}

private let threeDays = ScriptReading(layout: .columns([ScriptColumn(figure: "104°", top: "☀️", label: "SUN"),
                                                         ScriptColumn(figure: "-12°", top: "🌨️", label: "MON"),
                                                         ScriptColumn(figure: "26°", top: "⛅", label: "TUE")]), link: nil)

@Test func columnsDrawAsBlueCards() throws {                        // T-228
    let img = try decodeImage(StripRenderer.script(threeDays, label: "WEATHER"))
    #expect(img.width == 176 && img.height == 112)
    let card = uprightPixel(img, 30, 104)                            // card 1, above its icon
    #expect(card.b > 180 && card.r < 120)
    let corner = uprightPixel(img, 1, 110)                           // outside the rounded corner
    #expect(corner.r < 60 && corner.g < 60 && corner.b < 60)
    let narrow = StripRenderer.fitted("104°", start: 25, minimum: 10, width: 40, weight: .bold)
    // An emoji sits in its own card: a sun in column 3 only is yellow there and nowhere in column 1.
    let sunOnly = ScriptReading(layout: .columns([ScriptColumn(figure: "1°", top: nil, label: "A"),
                                                   ScriptColumn(figure: "2°", top: nil, label: "B"),
                                                   ScriptColumn(figure: "3°", top: "☀️", label: "C")]), link: nil)
    let sunImg = try decodeImage(StripRenderer.script(sunOnly, label: "WEATHER"))
    func yellow(_ xs: ClosedRange<Int>) -> Bool {
        xs.contains { x in (70...100).contains { y in
            let p = uprightPixel(sunImg, x, y); return p.r > 200 && p.g > 150 && p.b < 100
        } }
    }
    #expect(yellow(120...172))
    #expect(!yellow(4...56))
    #expect(narrow.size < 25 && narrow.text == "104°")                       // shrinks before it cuts
    for figure in ["104°", "-12°"] {                                         // a three-column card is 56 px: 52 for text
        let fit = StripRenderer.fitted(figure, start: 25, minimum: 10, width: 52, weight: .bold)
        #expect(Canvas.textWidth(fit.text, font: Canvas.font(size: fit.size, weight: .bold)) <= 52)
    }
}

@Test func textBlocksAndTheTestCard() throws {                      // T-229
    #expect(StripRenderer.fitted("4°C", start: 38, minimum: 16, width: 160, weight: .bold).size == 38)
    let long = StripRenderer.fitted(String(repeating: "reading ", count: 10), start: 38, minimum: 16, width: 160, weight: .bold)
    #expect(long.size == 16 && long.text.hasSuffix("…"))
    let card = try decodeImage(StripRenderer.testCard(label: "WEATHER"))
    let first = uprightPixel(card, 12, 80), last = uprightPixel(card, 164, 80), band = uprightPixel(card, 4, 10)
    #expect(first.r > 200 && first.g > 200 && first.b > 200)         // 0xF0F0F0
    #expect(last.b > 180 && last.r < 60 && last.g < 60)              // 0x0000FF
    #expect(band.r < 40 && band.g < 40 && band.b < 40)
}

@Test func offlineIsBlackAndWhite() throws {                        // T-230
    let grey = try decodeImage(StripRenderer.blackAndWhite(StripRenderer.script(threeDays, label: "WEATHER")))
    #expect(grey.width == 176 && grey.height == 112 && grey.colorSpace?.numberOfComponents == 3)
    for (x, y) in [(30, 104), (88, 56), (150, 20)] {
        let p = uprightPixel(grey, x, y)
        #expect(abs(p.r - p.g) <= 4 && abs(p.g - p.b) <= 4)
    }
    #expect(uprightPixel(grey, 30, 104).r > 60)                      // the card is grey, not black: still turned the same way
}
