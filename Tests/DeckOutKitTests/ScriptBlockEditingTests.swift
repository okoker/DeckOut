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
    // The agent's own refusals show in the app, and Make Executable is offered only when it could work.
    #expect(MissingFiles.canMakeExecutable(path) == false)               // already executable
    chmod(path, 0o644)
    #expect(MissingFiles.canMakeExecutable(path))
    chmod(path, 0o664)                                                   // writable by the group
    let groupProblem = try #require(MissingFiles.scriptProblems(config, deck: .n4, scripts: scripts)["1"])
    #expect(groupProblem.contains("writable by other users") && groupProblem.contains("chmod 755"))
    #expect(!MissingFiles.canMakeExecutable(path))
    let target = folder.appendingPathComponent("real.txt").path
    try Data("echo".utf8).write(to: URL(fileURLWithPath: target))
    chmod(target, 0o644)
    let link = folder.appendingPathComponent("linked.10m.sh").path
    try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: target)
    config.setStripBlock("4", StripBlockConfig(type: .script, script: "linked"))
    let linked = [ScriptFile(name: "linked", path: link, interval: 600)]
    #expect(MissingFiles.scriptProblems(config, deck: .n4, scripts: linked)["4"]?.contains("is a symlink") == true)
    #expect(!MissingFiles.canMakeExecutable(link))
    #expect(MissingFiles.makeExecutable(link) != nil)
    #expect(chmod(target, 0o644) == 0 && access(target, X_OK) != 0)      // the target was left alone
}

@Test func theEveryNoteReadsWholeMinutesAndOddSeconds() {   // T-245
    #expect(StripEditor.every(60) == "minute" && StripEditor.every(600) == "10 minutes")
    #expect(StripEditor.every(90) == "90 seconds")
    #expect(StripEditor.every(3600) == "hour" && StripEditor.every(7200) == "2 hours")
    #expect(StripEditor.every(86_400) == "24 hours")
}

@MainActor @Test func aScriptOnlyProblemStillMarksTheBlock() throws {   // T-244
    var config = AppConfig.empty
    config.setStripBlock("2", StripBlockConfig(type: .script, script: "price"))
    let model = try previewModel(config, deck: .n4, selection: nil)
    #expect(model.problems["2"] == nil)
    #expect(model.scriptProblem("2") == "The script isn't in the blocks folder")
    #expect(model.markedControls == ["2"])
}

@Test func aScriptsHintLineBecomesAFormAndBack() {   // T-246
    let form = ScriptForm(hint: "City,days|hours,celsius|fahrenheit")
    #expect(form?.fields == [.text("City"), .choice(["days", "hours"]), .choice(["celsius", "fahrenheit"])])
    #expect(form?.values(from: "Paris, US,hours,FAHRENHEIT") == ["Paris, US", "hours", "fahrenheit"])
    #expect(form?.values(from: "") == ["", "days", "celsius"])
    #expect(form?.values(from: "london") == ["london", "days", "celsius"])
    #expect(form?.settings(from: ["London", "hours", "celsius"]) == "London,hours,celsius")
    #expect(form?.settings(from: form?.values(from: "Paris, US,days,celsius") ?? []) == "Paris, US,days,celsius")
    #expect(ScriptForm(hint: nil) == nil)
    #expect(form?.updating(settings: "London,days,celsius", index: 1, value: "hours") == "London,hours,celsius")
    #expect(form?.updating(settings: ",days,celsius", index: 0, value: "Paris") == "Paris,days,celsius")
}
