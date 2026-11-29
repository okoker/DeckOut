import Foundation
import Testing
@testable import DeckCore

// The Daemon's script states, fed by hand: no runner, no deck, nothing on disk.

@Test func aScriptBlockGoesGreyThenTestCard() {                     // T-235
    // A failure after a reading keeps that reading in black and white (and its link); a failure with no reading
    // yet shows the test card; a script with no result yet has no image (black).
    let daemon = Daemon(config: .empty, environment: ShellEnvironment(fixed: [:]))
    let link = URL(string: "https://www.bbc.co.uk/weather/2643743")!
    let good = ScriptReading(layout: .columns([ScriptColumn(figure: "11°", top: "🌦️", label: "SUN")]), link: link)
    daemon.receive(script: "weather:London", result: .reading(good))
    let colour = StripRenderer.script(good, label: "WEATHER")
    #expect(daemon.liveImage(.script("weather:London")) == colour)
    daemon.receive(script: "weather:London", result: .failed("exit 6"))
    #expect(daemon.liveImage(.script("weather:London")) == StripRenderer.blackAndWhite(colour))
    #expect(daemon.scriptLinks() == ["weather:London": link])        // offline, the tap still opens the page
    daemon.receive(script: "weather:Paris", result: .failed("exit 6"))
    #expect(daemon.liveImage(.script("weather:Paris")) == StripRenderer.testCard(label: "WEATHER"))
    #expect(daemon.liveImage(.script("weather:Rome")) == nil)
}
