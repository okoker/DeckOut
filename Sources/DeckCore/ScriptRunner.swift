import Foundation

/// What one run of a script came to: a reading to draw, or the reason it failed.
enum ScriptResult: Equatable {
    case reading(ScriptReading)
    case failed(String)
}

/// Runs the scripts that blocks on screen name, each on its own interval. The agent calls `show` when the blocks on
/// screen change and `tick` every few seconds; both, and `onResult`, run on the main thread, and the runner's own
/// state is touched there only. A script value (`name` or `name:settings`) is one unit: it runs once at a time, and
/// its next run is counted from the end of the last one, the file's interval after a reading, a minute after a
/// failure. A script that is no longer shown is not started again, but a run already under way still reports.
final class ScriptRunner {
    /// Starts a run of `file` with `settings` as its one argument and calls `done` with what it produced.
    typealias Launch = (_ file: ScriptFile, _ settings: String, _ done: @escaping (ActionResult) -> Void) -> Void

    /// How long to wait before trying a script again after a failed run.
    static let retryDelay: TimeInterval = 60

    var onResult: ((_ script: String, _ result: ScriptResult) -> Void)?

    private let folder: String
    private let now: () -> Date
    private let launch: Launch
    private var shown: Set<String> = []
    private var running: Set<String> = []
    private var nextRun: [String: Date] = [:]

    init(folder: String, environment: ShellEnvironment, timeout: TimeInterval = 30,
         now: @escaping () -> Date = Date.init, launch: Launch? = nil) {
        self.folder = folder
        self.now = now
        self.launch = launch ?? { file, settings, done in
            DispatchQueue.global(qos: .utility).async {
                let result = ProcessRunner.run(executable: file.path, arguments: [settings],
                                               environment: environment.current, timeout: timeout)
                DispatchQueue.main.async { done(result) }
            }
        }
    }

    /// Sets the script values on screen now (empty while the deck is locked) and runs those that are due.
    func show(_ scripts: Set<String>) {
        shown = scripts
        tick()
    }

    /// Runs the shown scripts that are due: never run, or their next time has come.
    func tick() {
        for script in shown.sorted() where !running.contains(script) {
            if let next = nextRun[script], now() < next { continue }
            start(script)
        }
    }

    private func start(_ script: String) {
        let (name, settings) = ScriptBlocks.split(script)
        guard let file = ScriptBlocks.list(in: folder).first(where: { $0.name == name }) else {
            return fail(script, "no script named \"\(name)\" in blocks/")
        }
        if let problem = ConfigFile.securityProblem(at: folder, as: .folder)
            ?? ConfigFile.securityProblem(at: file.path, as: .script) {
            return fail(script, problem)
        }
        guard access(file.path, X_OK) == 0 else {
            let fileName = (file.path as NSString).lastPathComponent
            return fail(script, "\(fileName) isn't executable (Make Executable in DeckOut, or chmod +x)")
        }
        running.insert(script)
        launch(file, settings) { [weak self] result in
            self?.finished(script, interval: file.interval, result)
        }
    }

    private func finished(_ script: String, interval: TimeInterval, _ result: ActionResult) {
        running.remove(script)
        if let reason = Self.failure(of: result) { return fail(script, reason) }
        guard let reading = ScriptReading.parse(result.stdout) else { return fail(script, "printed nothing to show") }
        nextRun[script] = now().addingTimeInterval(interval)
        onResult?(script, .reading(reading))
    }

    private func fail(_ script: String, _ reason: String) {
        nextRun[script] = now().addingTimeInterval(Self.retryDelay)
        onResult?(script, .failed(reason))
    }

    /// Why a run failed, or nil when it ended with exit 0.
    private static func failure(of result: ActionResult) -> String? {
        if let error = result.error { return error }
        guard let status = result.exitStatus else { return "did not run" }
        if status == 0 { return nil }
        let line = result.stderr.split(separator: "\n").lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
        return line.map { "exit \(status): \($0)" } ?? "exit \(status)"
    }
}
