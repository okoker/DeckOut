import Foundation

/// The little form a script's hint line describes: `City,days|hours,celsius|fahrenheit` is a text field "City" and
/// two choices. DeckOut keeps the answers as one comma-separated string, which is what the script gets as `$1`.
struct ScriptForm: Equatable {
    enum Field: Equatable {
        /// A text field, labelled with the hint's word.
        case text(String)
        /// Radio buttons: the options as written in the hint; the first is the default.
        case choice([String])
    }

    let fields: [Field]

    /// The form for a hint line, or nil when the script has none.
    init?(hint: String?) {
        guard let hint else { return nil }
        let parts = hint.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !parts.isEmpty else { return nil }
        fields = parts.map { part in
            part.contains("|")
                ? .choice(part.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
                : .text(part)
        }
    }

    /// One value per field from the stored settings. A choice takes the first word that matches one of its options
    /// (any case), else its default; the words left over fill the text fields (joined with ", " when there is only one).
    func values(from settings: String) -> [String] {
        var words = settings.isEmpty ? [] : settings.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        var values = [String?](repeating: nil, count: fields.count)
        for (i, field) in fields.enumerated() {
            guard case .choice(let options) = field else { continue }
            var picked = options.first ?? ""
            if let at = words.firstIndex(where: { word in options.contains { $0.caseInsensitiveCompare(word) == .orderedSame } }),
               let option = options.first(where: { $0.caseInsensitiveCompare(words[at]) == .orderedSame }) {
                picked = option
                words.remove(at: at)
            }
            values[i] = picked
        }
        let textSlots = fields.indices.filter { values[$0] == nil }
        for (n, slot) in textSlots.enumerated() {
            values[slot] = textSlots.count == 1 ? words.joined(separator: ", ") : (n < words.count ? words[n] : "")
        }
        return values.map { $0 ?? "" }
    }

    /// The stored settings for these values: trimmed, in the hint's order, joined with commas.
    func settings(from values: [String]) -> String {
        values.map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: ",")
    }

    /// The stored settings with one field's value replaced, the others read from `settings` as they are now.
    func updating(settings: String, index: Int, value: String) -> String {
        var changed = values(from: settings)
        changed[index] = value
        return self.settings(from: changed)
    }
}
