import Foundation
import Testing
@testable import DeckCore

// Every test works in its own fresh temporary folder; nothing touches ~/.deckout.

private func blocksFolder(mode: Int = 0o700) throws -> String {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("deckcore-runner-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: mode])
    return url.path
}

@discardableResult
private func writeScript(_ folder: String, _ name: String, _ body: String = "#!/bin/sh\n", mode: Int = 0o755) throws -> String {
    let path = folder + "/" + name
    try body.write(toFile: path, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: path)
    return path
}

private let fixedEnvironment = ShellEnvironment(fixed: ["PATH": "/usr/bin:/bin"])

/// A runner with an injected clock and launch; `finish` completes the latest launch with those settings.
private final class Harness {
    var clock = Date(timeIntervalSince1970: 1_000_000)
    var launches: [(settings: String, done: (ActionResult) -> Void)] = []
    var results: [(String, ScriptResult)] = []
    var runner: ScriptRunner!

    init(folder: String, launching: Bool = true) {
        runner = ScriptRunner(folder: folder, environment: fixedEnvironment, now: { [unowned self] in clock },
                              launch: { [unowned self] _, settings, done in launches.append((settings, done)) })
        runner.onResult = { [unowned self] in results.append(($0, $1)) }
    }

    func finish(_ settings: String, _ result: ActionResult) {
        launches.last { $0.settings == settings }!.done(result)
    }
}

@Test func scriptsRunOnTheirTimers() throws {                       // T-231
    let folder = try blocksFolder()
    try writeScript(folder, "weather.10m.sh")
    let h = Harness(folder: folder)
    h.runner.show(["weather:London", "weather:Paris"])
    #expect(h.launches.map(\.settings).sorted() == ["London", "Paris"])
    h.runner.tick(); #expect(h.launches.count == 2)
    h.clock += 5; h.finish("London", ActionResult(exitStatus: 0, stdout: "11° | label=SUN"))
    let reading = ScriptReading(layout: .columns([ScriptColumn(figure: "11°", top: nil, label: "SUN")]), link: nil)
    #expect(h.results.last! == ("weather:London", .reading(reading)))
    h.clock += 599; h.runner.tick(); #expect(h.launches.count == 2)
    h.clock += 1; h.runner.tick(); #expect(h.launches.count == 3 && h.launches[2].settings == "London")
    h.finish("Paris", ActionResult(exitStatus: 6, stderr: "curl: (6) Could not resolve host\n"))
    #expect(h.results.last! == ("weather:Paris", .failed("exit 6: curl: (6) Could not resolve host")))
    h.runner.show(["weather:London"]); h.clock += 60; h.runner.tick()
    #expect(h.launches.count == 3)
    h.runner.show(["weather:London", "weather:Paris"])
    #expect(h.launches.count == 4 && h.launches[3].settings == "Paris")
}

@Test func unsafeOrMissingScriptsAreNotRun() throws {               // T-232
    func check(_ script: String, folderMode: Int = 0o700, file: (String, Int)? = nil, expect text: String) throws {
        let folder = try blocksFolder(mode: folderMode)
        if let file { try writeScript(folder, file.0, mode: file.1) }
        let h = Harness(folder: folder)
        h.runner.show([script])
        guard case .failed(let reason)? = h.results.last?.1 else { Issue.record("no failure for \(script)"); return }
        #expect(reason.contains(text), "\(reason)")
        #expect(h.launches.isEmpty)
        h.clock += 60; h.runner.tick()
        #expect(h.results.count == 2 && h.launches.isEmpty)
    }
    try check("nope:x", expect: "no script named \"nope\"")
    try check("weather:x", file: ("weather.10m.sh", 0o775), expect: "writable by other users")
    try check("weather:x", file: ("weather.10m.sh", 0o644), expect: "isn't executable")
    try check("weather:x", folderMode: 0o777, file: ("weather.10m.sh", 0o755), expect: "writable by other users")
}

/// Waits for the next result from `runner` (delivered on the main queue), or gives up after `seconds`. The limit is
/// only a guard against a hang: in a full run other tests keep the main queue busy for several seconds.
private func nextResult(_ runner: ScriptRunner, within seconds: Double) async -> ScriptResult? {
    await withCheckedContinuation { (cont: CheckedContinuation<ScriptResult?, Never>) in
        let lock = NSLock()
        var finished = false
        func finish(_ value: ScriptResult?) {
            lock.lock(); defer { lock.unlock() }
            if !finished { finished = true; cont.resume(returning: value) }
        }
        runner.onResult = { _, result in finish(result) }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { finish(nil) }
    }
}

@Test func aRealScriptRunsAndIsCutOff() async throws {             // T-233
    let folder = try blocksFolder()
    try writeScript(folder, "echo.1m.sh", "#!/bin/zsh\nprint -r -- \"$1 | label=X\"")
    try writeScript(folder, "slow.1m.sh", "#!/bin/zsh\nsleep 5")
    let runner = ScriptRunner(folder: folder, environment: fixedEnvironment)
    async let first = nextResult(runner, within: 30)
    await MainActor.run { runner.show(["echo:hello world"]) }
    #expect(await first == .reading(ScriptReading(
        layout: .columns([ScriptColumn(figure: "hello world", top: nil, label: "X")]), link: nil)))
    let slow = ScriptRunner(folder: folder, environment: fixedEnvironment, timeout: 1)
    async let second = nextResult(slow, within: 30)
    await MainActor.run { slow.show(["slow"]) }
    guard case .failed(let reason)? = await second else { Issue.record("no failed result"); return }
    #expect(reason.contains("timed out"), "\(reason)")
}
