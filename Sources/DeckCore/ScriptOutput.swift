import Foundation

/// What a script printed, read into something a strip block can draw. The format is SwiftBar's: the text of a
/// line, then `|`, then `key=value` add-ons separated by spaces. Keys we don't know are ignored.
struct ScriptReading: Equatable {
    enum Layout: Equatable {
        /// One or two lines of text, each with an optional colour.
        case text([ScriptLine])
        /// Up to four columns, drawn as cards.
        case columns([ScriptColumn])
    }

    var layout: Layout
    /// Where a tap goes: the first `href=` on any line that is an http or https URL with a host.
    var link: URL?

    /// Reads a script's output. Returns nil when there is nothing to show (a failed run). The output may be up
    /// to the process runner's cap and may end with a "…(truncated)" line; whatever is there is parsed.
    static func parse(_ output: String) -> ScriptReading? {
        // "\r\n" is one Character in Swift, so the carriage returns go before the split on "\n".
        let clean = output.replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[A-Za-z]", with: "", options: .regularExpression)
        let lines = clean.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map(ParsedLine.init)
        guard !lines.isEmpty else { return nil }

        let link = lines.lazy.compactMap { $0.options["href"] }.compactMap(webURL).first

        if lines.contains(where: { $0.options["label"] != nil }) {
            let columns = lines.prefix(4).map {
                ScriptColumn(figure: $0.text, top: $0.options["top"], label: $0.options["label"] ?? "")
            }
            return ScriptReading(layout: .columns(columns), link: link)
        }
        let text = lines.prefix(2).map {
            ScriptLine(text: $0.text, color: $0.options["color"].flatMap { ScriptColor(rawValue: $0.lowercased()) })
        }
        return ScriptReading(layout: .text(text), link: link)
    }

    /// The URL when it is http or https and has a host; anything else (file:, javascript:, no host) is not a link.
    private static func webURL(_ string: String) -> URL? {
        guard let url = URL(string: string), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", let host = url.host, !host.isEmpty else { return nil }
        return url
    }
}

/// A line of the text layout.
struct ScriptLine: Equatable {
    var text: String
    var color: ScriptColor?
}

/// The colours a line may ask for; anything else is ignored.
enum ScriptColor: String {
    case red, amber, green
}

/// A card of the columns layout: `top` above the big figure, `label` below it.
struct ScriptColumn: Equatable {
    var figure: String
    var top: String?
    var label: String
}

/// One output line split at its first `|`. Keys are lower-cased; values keep their case.
private struct ParsedLine {
    var text: String
    var options: [String: String] = [:]

    init(_ line: String) {
        guard let bar = line.firstIndex(of: "|") else { text = line; return }
        text = line[..<bar].trimmingCharacters(in: .whitespaces)
        var rest = line[line.index(after: bar)...]
        while let start = rest.firstIndex(where: { $0 != " " && $0 != "\t" }) {
            rest = rest[start...]
            let keyEnd = rest.firstIndex(where: { $0 == "=" || $0 == " " || $0 == "\t" }) ?? rest.endIndex
            let key = rest[..<keyEnd].lowercased()
            guard keyEnd < rest.endIndex, rest[keyEnd] == "=" else { rest = rest[keyEnd...]; continue }
            var value = rest[rest.index(after: keyEnd)...]
            if value.first == "\"" {
                // Quoted: runs to the next quote, or to the end of the line when there is none.
                let inner = value.dropFirst()
                let close = inner.firstIndex(of: "\"") ?? inner.endIndex
                if options[key] == nil { options[key] = String(inner[..<close]) }
                rest = close < inner.endIndex ? inner[inner.index(after: close)...] : inner[close...]
            } else {
                let end = value.firstIndex(where: { $0 == " " || $0 == "\t" }) ?? value.endIndex
                if options[key] == nil { options[key] = String(value[..<end]) }
                value = value[end...]
                rest = value
            }
        }
    }
}
