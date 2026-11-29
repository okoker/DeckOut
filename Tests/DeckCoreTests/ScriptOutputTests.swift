import Foundation
import Testing
@testable import DeckCore

@Test func textOutputIsCleanedUp() {                                // T-226
    let r = ScriptReading.parse("\u{1B}[32m  🌤️ +4°C  \u{1B}[0m | color=green\r\nLondon  \r\nthird\r\n")
    #expect(r?.layout == .text([ScriptLine(text: "🌤️ +4°C", color: .green), ScriptLine(text: "London", color: nil)]))
    #expect(ScriptReading.parse("ok | colour=red size=9")?.layout == .text([ScriptLine(text: "ok", color: nil)]))
    #expect(ScriptReading.parse("ok | color=purple")?.layout == .text([ScriptLine(text: "ok", color: nil)]))
    #expect(ScriptReading.parse("ok | Color=Red")?.layout == .text([ScriptLine(text: "ok", color: .red)]))
    #expect(ScriptReading.parse("\n  \r\n") == nil)
}

@Test func columnOutputAndItsLink() {                               // T-227
    let r = ScriptReading.parse("""
        23° | top=🌧️ label=SUN href=https://www.bbc.co.uk/weather/2643743
        25° | top=⛅ label=MON
        26° | top=☀️ label="TUE X"
        """)
    #expect(r?.layout == .columns([ScriptColumn(figure: "23°", top: "🌧️", label: "SUN"),
                                   ScriptColumn(figure: "25°", top: "⛅", label: "MON"),
                                   ScriptColumn(figure: "26°", top: "☀️", label: "TUE X")]))
    #expect(r?.link == URL(string: "https://www.bbc.co.uk/weather/2643743"))
    let five = (1...5).map { "\($0) | label=L" }.joined(separator: "\n")
    if case .columns(let c)? = ScriptReading.parse(five)?.layout { #expect(c.count == 4) } else { Issue.record("not columns") }
    #expect(ScriptReading.parse("x | href=file:///etc/passwd")?.link == nil)
    // A line without label= gets an empty one; an unclosed quote runs to the end of the line.
    if case .columns(let c)? = ScriptReading.parse("1 | label=A\n2 | top=x label=\"B C")?.layout {
        #expect(c.map(\.label) == ["A", "B C"])
    } else { Issue.record("not columns") }
    if case .columns(let c)? = ScriptReading.parse("1 | label=A\n2")?.layout { #expect(c[1].label == "") } else { Issue.record("not columns") }
    #expect(ScriptReading.parse("x | href=https:///nohost")?.link == nil)
}
