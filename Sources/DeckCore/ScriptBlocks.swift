import Foundation

/// A script in the blocks folder: the name a block's `script` value uses, where the file is, and how often it runs.
public struct ScriptFile: Equatable {
    public let name: String
    public let path: String
    public let interval: TimeInterval

    public init(name: String, path: String, interval: TimeInterval) {
        self.name = name
        self.path = path
        self.interval = interval
    }
}

/// Script blocks: strip blocks that show a script's output.
public enum ScriptBlocks {
    /// A block's `script` value cut at its first colon: the script's name, and its settings (empty when there are none).
    public static func split(_ script: String) -> (name: String, settings: String) {
        guard let colon = script.firstIndex(of: ":") else { return (script, "") }
        return (String(script[..<colon]), String(script[script.index(after: colon)...]))
    }

    /// The blocks folder that belongs to the config at `configPath`: `blocks` beside it.
    public static func folder(forConfig configPath: String) -> String {
        (configPath as NSString).deletingLastPathComponent + "/blocks"
    }

    /// The scripts in `folder`, sorted by file name; hidden entries and folders are left out, symlinks are listed
    /// (the run says why it refuses them). When two files share a name, the first wins. A missing folder gives none.
    public static func list(in folder: String) -> [ScriptFile] {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: folder) else { return [] }
        var files: [ScriptFile] = []
        for entry in entries.sorted() where !entry.hasPrefix(".") {
            let path = folder + "/" + entry
            var st = stat()
            guard lstat(path, &st) == 0, st.st_mode & S_IFMT != S_IFDIR else { continue }
            let name = String(entry.prefix { $0 != "." })
            if name.isEmpty || files.contains(where: { $0.name == name }) { continue }
            files.append(ScriptFile(name: name, path: path, interval: interval(fileName: entry)))
        }
        return files
    }

    /// How often a script runs, from `name.<n>{s,m,h}.<ext>`. No interval, or one that isn't a number and a unit,
    /// gives a minute; nothing runs more often than that, or less often than once a day.
    public static func interval(fileName: String) -> TimeInterval {
        let minimum: TimeInterval = 60, maximum: TimeInterval = 86_400
        let parts = fileName.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 3, let unit = parts[1].last,
              let count = Int(parts[1].dropLast()), count > 0 else { return minimum }
        switch unit {
        case "s": return min(maximum, max(minimum, TimeInterval(count)))
        case "m": return min(maximum, max(minimum, TimeInterval(count) * 60))
        case "h": return min(maximum, max(minimum, TimeInterval(count) * 3600))
        default: return minimum
        }
    }

    /// The script's second line when it is a comment: what settings it takes, without the `#` and the spaces.
    public static func hint(path: String) -> String? {
        let lines = head(path).split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.count > 1, lines[1].hasPrefix("#") else { return nil }
        let text = lines[1].drop { $0 == "#" || $0 == " " }
        return text.isEmpty || versionNumber(in: lines[1]) != nil ? nil : String(text)
    }

    /// The number in a `# version: N` line within the first 10 lines, or nil.
    public static func version(path: String) -> Int? {
        for line in head(path).split(separator: "\n").prefix(10) {
            if let number = versionNumber(in: line) { return number }
        }
        return nil
    }

    /// A block's heading on the strip: `cpu-temp` becomes `CPU TEMP`.
    public static func label(_ name: String) -> String {
        name.replacingOccurrences(of: "-", with: " ").uppercased()
    }

    /// A script's name as the app lists it: `cpu-temp` becomes `Cpu temp`.
    public static func title(_ name: String) -> String {
        let spaced = name.replacingOccurrences(of: "-", with: " ")
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }

    /// Puts the scripts DeckOut ships into `folder`. A shipped script with no installed one of that name is copied
    /// (the folder is made, mode 0700, when it is missing); one whose installed copy has a lower `# version:` replaces
    /// it, under the shipped file's name. The person's own scripts, symlinks, and copies at the same or a higher
    /// version or with no version line, are left alone. Every copy is written to a temporary file and renamed into
    /// place, so a failed write never leaves a half script. A folder that fails the security check (a symlink,
    /// writable by others, not a folder) gets nothing. Returns a log line for each change; a failed copy is logged
    /// and skipped.
    public static func installShipped(from shipped: String, to folder: String) -> [String] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(atPath: shipped) else { return [] }
        var st = stat()
        if lstat(folder, &st) == 0, let problem = ConfigFile.securityProblem(at: folder, as: .folder) {
            return ["Script blocks: nothing copied, \(problem)"]
        }
        var log: [String] = []
        var folderReady = false
        for entry in entries.sorted() where !entry.hasPrefix(".") {
            let source = shipped + "/" + entry
            var isFolder: ObjCBool = false
            guard fm.fileExists(atPath: source, isDirectory: &isFolder), !isFolder.boolValue else { continue }
            let name = String(entry.prefix { $0 != "." })
            let installed = list(in: folder).first { $0.name == name }
            var note = "copied \(entry)"
            if let installed {
                // A symlink is the person's own, whatever it points at.
                guard lstat(installed.path, &st) == 0, st.st_mode & S_IFMT != S_IFLNK,
                      let old = version(path: installed.path), let new = version(path: source), old < new else { continue }
                note = "updated \(entry) (version \(old) → \(new))"
            }
            let target = folder + "/" + entry
            let temporary = folder + "/.install-\(UUID().uuidString).tmp"
            do {
                if !folderReady {
                    if lstat(folder, &st) != 0 {
                        try fm.createDirectory(atPath: folder, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
                    }
                    folderReady = true
                }
                try Data(contentsOf: URL(fileURLWithPath: source)).write(to: URL(fileURLWithPath: temporary))
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: temporary)
                guard rename(temporary, target) == 0 else {
                    throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno),
                                  userInfo: [NSLocalizedDescriptionKey: String(cString: strerror(errno))])
                }
                if let installed, installed.path != target { try fm.removeItem(atPath: installed.path) }
                log.append("Script blocks: " + note)
            } catch {
                try? fm.removeItem(atPath: temporary)
                log.append("Script blocks: could not install \(entry): \(error.localizedDescription)")
            }
        }
        return log
    }

    /// The first few KB of a file as text; empty when it can't be read.
    private static func head(_ path: String) -> String {
        guard let handle = FileHandle(forReadingAtPath: path) else { return "" }
        defer { try? handle.close() }
        let data = (try? handle.read(upToCount: 4096)) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    /// N from a `# version: N` line.
    private static func versionNumber(in line: Substring) -> Int? {
        let text = line.drop { $0 == "#" || $0 == " " }
        guard text.hasPrefix("version:") else { return nil }
        return Int(text.dropFirst("version:".count).trimmingCharacters(in: .whitespaces))
    }
}
