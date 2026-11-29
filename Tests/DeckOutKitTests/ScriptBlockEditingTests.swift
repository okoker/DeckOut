import DeckCore
import Foundation
import Testing
@testable import DeckOutKit

@MainActor @Test func aScriptBlockKeepsItsScriptThroughEdits() throws {   // T-242
    var config = AppConfig.empty
    config.setStripBlock("2", StripBlockConfig(type: .internet))
    config.setStripBlock("3", StripBlockConfig(type: .empty, action: "key:"))
    let model = try previewModel(config, deck: .n4, selection: nil)
    let path = try #require(model.store).path
    let blocks = ScriptBlocks.folder(forConfig: path)
    try FileManager.default.createDirectory(atPath: blocks, withIntermediateDirectories: true)
    try Data("#!/bin/sh\necho hi\n".utf8).write(to: URL(fileURLWithPath: blocks + "/weather.10m.sh"))

    model.setStripScript("weather", block: "3")
    #expect(model.stripBlock("3") == StripBlockConfig(type: .script, action: "key:", script: "weather"))
    model.setStripScriptSettings("  London,days  ", block: "3")
    #expect(model.stripBlock("3")?.script == "weather:London,days")
    model.setStripTap(ActionChoice(action: "url:https://example.com", step: nil), block: "3")
    model.setStripType(.volume, block: "2")
    let saved = try ConfigFile.load(at: path).get()
    #expect(saved.n4?.strip["3"]?.script == "weather:London,days")           // every save keeps it
    model.setStripScript("weather", block: "3")
    #expect(model.stripBlock("3")?.script == "weather:London,days")          // same script: settings kept
    model.setStripScriptSettings("", block: "3")
    #expect(model.stripBlock("3")?.script == "weather")
    model.setStripType(.load, block: "3")
    #expect(model.stripBlock("3")?.script == nil)
    #expect(model.scripts().map(\.name) == ["weather"])
    #expect(AppModel.liveBlocks(["1": StripBlockConfig(type: .internet), "2": StripBlockConfig(type: .script, script: "weather"),
                                 "3": StripBlockConfig(type: .picture)]) == ["1", "2"])
}

@Test func scriptBlockProblems() throws {   // T-243
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("deckout-blocks-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let path = folder.appendingPathComponent("weather.10m.sh").path
    try Data("#!/bin/sh\necho hi\n".utf8).write(to: URL(fileURLWithPath: path))
    chmod(path, 0o644)
    let scripts = [ScriptFile(name: "weather", path: path, interval: 600)]
    var config = AppConfig.empty
    config.setStripBlock("1", StripBlockConfig(type: .script, script: "weather:London"))
    config.setStripBlock("2", StripBlockConfig(type: .script, script: "price"))
    let p = MissingFiles.check(config, deck: .n4, exists: { _ in true }, scripts: scripts)
    #expect(p["1"] == "The script isn't executable" && p["2"] == "The script isn't in the blocks folder")
    chmod(path, 0o755)
    #expect(MissingFiles.check(config, deck: .n4, exists: { _ in true }, scripts: scripts)["1"] == nil)
}
