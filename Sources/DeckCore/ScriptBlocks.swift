import Foundation

/// Script blocks: strip blocks that show a script's output.
public enum ScriptBlocks {
    /// A block's `script` value cut at its first colon: the script's name, and its settings (empty when there are none).
    public static func split(_ script: String) -> (name: String, settings: String) {
        guard let colon = script.firstIndex(of: ":") else { return (script, "") }
        return (String(script[..<colon]), String(script[script.index(after: colon)...]))
    }
}
