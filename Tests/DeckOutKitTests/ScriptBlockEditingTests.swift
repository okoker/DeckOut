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
    config.setStripBlock("3", StripBlockConfig(type: .script, action: "app:/Applications/Gone Away.app", script: "price"))
    let scriptProblems = MissingFiles.scriptProblems(config, deck: .n4, scripts: scripts)
    #expect(scriptProblems["1"] == "The script isn't executable")
    #expect(scriptProblems["2"] == "The script isn't in the blocks folder" && scriptProblems["3"] == "The script isn't in the blocks folder")
    // The tap and icon check never says anything about the script: block 3 has both problems, each from its own source.
    let fileProblems = MissingFiles.check(config, deck: .n4, exists: { _ in false })
    #expect(fileProblems["1"] == nil && fileProblems["2"] == nil)
    #expect(fileProblems["3"] == "The app isn't there any more")
    chmod(path, 0o755)
    #expect(MissingFiles.scriptProblems(config, deck: .n4, scripts: scripts)["1"] == nil)
}

@MainActor @Test func aScriptOnlyProblemStillMarksTheBlock() throws {   // T-244
    var config = AppConfig.empty
    config.setStripBlock("2", StripBlockConfig(type: .script, script: "price"))
    let model = try previewModel(config, deck: .n4, selection: nil)
    #expect(model.problems["2"] == nil)
    #expect(model.scriptProblem("2") == "The script isn't in the blocks folder")
    #expect(model.markedControls == ["2"])
}
