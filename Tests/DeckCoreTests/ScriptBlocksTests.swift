import Foundation
import Testing
@testable import DeckCore

// Every test works in its own fresh temporary folder; nothing touches ~/.deckout.

private func freshFolder() throws -> String {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("deckcore-scripts-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url.path
}

private func put(_ text: String, at path: String, mode: mode_t = 0o755) throws {
    try Data(text.utf8).write(to: URL(fileURLWithPath: path))
    #expect(chmod(path, mode) == 0)
}

private func mode(_ path: String) -> mode_t {
    var st = stat()
    _ = lstat(path, &st)
    return st.st_mode & 0o777
}

private func same(_ a: String, _ b: String) -> Bool {
    FileManager.default.contents(atPath: a) == FileManager.default.contents(atPath: b)
}

private func names(_ folder: String) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).sorted()
}

/// Empties `folder` and writes `files` into it.
private func reset(_ folder: String, _ files: [String: String]) throws {
    for name in names(folder) { try FileManager.default.removeItem(atPath: folder + "/" + name) }
    for (name, text) in files { try put(text, at: folder + "/" + name) }
}

@Test func scriptFilesAreReadFromTheirNames() throws {              // T-223
    #expect(ScriptBlocks.interval(fileName: "weather.10m.sh") == 600)
    #expect(ScriptBlocks.interval(fileName: "price.2h.py") == 7200)
    #expect(ScriptBlocks.interval(fileName: "fast.30s.sh") == 60)    // never under a minute
    #expect(ScriptBlocks.interval(fileName: "weather.sh") == 60)
    #expect(ScriptBlocks.interval(fileName: "odd.ten.sh") == 60)
    #expect(ScriptBlocks.interval(fileName: "slow.24h.sh") == 86_400 && ScriptBlocks.interval(fileName: "slow.25h.sh") == 86_400)
    #expect(ScriptBlocks.interval(fileName: "slow.100000s.sh") == 86_400)
    #expect(ScriptBlocks.interval(fileName: "x.10000000000000000h.sh") == 86_400)   // fits an Int, clamped
    #expect(ScriptBlocks.interval(fileName: "x.99999999999999999999h.sh") == 60)    // doesn't fit: invalid
    #expect(ScriptBlocks.label("cpu-temp") == "CPU TEMP" && ScriptBlocks.title("weather") == "Weather")
    #expect(ScriptBlocks.title("cpu-temp") == "Cpu temp")
    let folder = try freshFolder()
    try put("#!/bin/zsh\n# City,days|hours\n# version: 3\n", at: folder + "/weather.10m.sh")
    try put("#!/bin/zsh\n", at: folder + "/weather.5m.sh")
    try put("#!/bin/zsh\n", at: folder + "/.hidden.sh")
    try FileManager.default.createDirectory(atPath: folder + "/sub", withIntermediateDirectories: false)
    let files = ScriptBlocks.list(in: folder)
    #expect(files.map(\.name) == ["weather"] && files[0].path.hasSuffix("/weather.10m.sh") && files[0].interval == 600)
    #expect(ScriptBlocks.hint(path: files[0].path) == "City,days|hours")
    #expect(ScriptBlocks.version(path: files[0].path) == 3)
    #expect(ScriptBlocks.list(in: folder + "/missing").isEmpty)
    #expect(ScriptBlocks.folder(forConfig: "/x/.deckout/config.json") == "/x/.deckout/blocks")
    // No hint line, no version line, no file.
    try put("#!/bin/zsh\necho hi\n", at: folder + "/plain.sh")
    #expect(ScriptBlocks.hint(path: folder + "/plain.sh") == nil && ScriptBlocks.version(path: folder + "/plain.sh") == nil)
    #expect(ScriptBlocks.hint(path: folder + "/nope.sh") == nil)
}

@Test func shippedScriptsAreCopiedAndUpdated() throws {             // T-224
    let root = try freshFolder()
    let shipped = root + "/shipped", blocks = root + "/blocks"
    try FileManager.default.createDirectory(atPath: shipped, withIntermediateDirectories: true)
    try put("#!/bin/zsh\n# City,days|hours\n# version: 2\n", at: shipped + "/weather.10m.sh", mode: 0o644)
    // The folder starts missing.
    let log = ScriptBlocks.installShipped(from: shipped, to: blocks)
    #expect(log.count == 1 && log[0].contains("weather.10m.sh"))
    #expect(mode(blocks) == 0o700 && mode(blocks + "/weather.10m.sh") == 0o755 && same(blocks + "/weather.10m.sh", shipped + "/weather.10m.sh"))
    // Nothing changed: nothing logged.
    #expect(ScriptBlocks.installShipped(from: shipped, to: blocks).isEmpty)
    // An older one, under another interval: replaced by the shipped file and name.
    try reset(blocks, ["weather.15m.sh": "#!/bin/zsh\n# x\n# version: 1\n"])
    _ = ScriptBlocks.installShipped(from: shipped, to: blocks)
    #expect(names(blocks) == ["weather.10m.sh"])
    // The same version, or the person's own file of that name with no version line: kept, no second copy.
    for kept in ["weather.15m.sh": "#!/bin/zsh\n# x\n# version: 2\n", "weather.sh": "#!/bin/zsh\necho mine\n"] {
        try reset(blocks, [kept.key: kept.value])
        _ = ScriptBlocks.installShipped(from: shipped, to: blocks)
        #expect(names(blocks) == [kept.key])
    }
    // Another script is never touched; a deleted shipped script comes back.
    try reset(blocks, ["price.1h.sh": "#!/bin/zsh\n"])
    _ = ScriptBlocks.installShipped(from: shipped, to: blocks)
    #expect(names(blocks) == ["price.1h.sh", "weather.10m.sh"])
    // A symlink named like a shipped script is the person's own: its target is never written or chmod-ed.
    try reset(blocks, [:])
    let target = root + "/elsewhere.sh"
    try put("#!/bin/zsh\n# version: 1\n", at: target, mode: 0o644)
    #expect(symlink(target, blocks + "/weather.10m.sh") == 0)
    _ = ScriptBlocks.installShipped(from: shipped, to: blocks)
    #expect(try String(contentsOfFile: target, encoding: .utf8) == "#!/bin/zsh\n# version: 1\n" && mode(target) == 0o644)
    #expect(names(blocks) == ["weather.10m.sh"])
    // A blocks folder that is a symlink gets nothing written through it, and the log says why.
    let real = root + "/real", linked = root + "/linked"
    try FileManager.default.createDirectory(atPath: real, withIntermediateDirectories: false)
    #expect(symlink(real, linked) == 0)
    let refused = ScriptBlocks.installShipped(from: shipped, to: linked)
    #expect(refused.count == 1 && refused[0].contains("symlink") && names(real).isEmpty)
    // A shipped folder that is missing is not a crash.
    #expect(ScriptBlocks.installShipped(from: root + "/none", to: blocks).isEmpty)
}
