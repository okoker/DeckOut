import ApplicationServices
import Foundation

/// What the background part reports to the config app.
public struct AgentStatus: Codable, Equatable {
    public var version: String
    /// The build (`CFBundleVersion`, a build timestamp) the agent started with. Nil from an agent older than this
    /// field. The app restarts an agent whose build isn't its own.
    public var build: String?
    public var decks: [String]                    // connected decks, "n3" / "n4", sorted
    public var activePresets: [String: String]    // deck → live preset
    public var configProblem: String?             // why the config file didn't load, if it didn't
    public var environment: EnvironmentStatus
    /// Whether macOS lets the agent post keyboard shortcuts and media keys (Accessibility). Nil from an older agent.
    public var accessibility: Bool?

    public init(version: String, build: String? = nil, decks: [String], activePresets: [String: String],
                configProblem: String?, environment: EnvironmentStatus, accessibility: Bool? = nil) {
        self.version = version
        self.build = build
        self.accessibility = accessibility
        self.decks = decks
        self.activePresets = activePresets
        self.configProblem = configProblem
        self.environment = environment
    }
}

/// The images the N4's live strip blocks show now, keyed by block (`"1"`–`"4"`), as drawn on the deck (JPEG,
/// turned 180°). The app turns them upright for its drawing.
public struct LiveStrip: Codable, Equatable {
    public var images: [String: Data]
    /// Each list knob's pick on the N4's live preset (knob → item index), so the app draws the block above it as
    /// the deck shows it. An empty list has none.
    public var picks: [String: Int]

    public init(images: [String: Data], picks: [String: Int] = [:]) {
        self.images = images
        self.picks = picks
    }

    private enum CodingKeys: String, CodingKey { case images, picks }

    /// A reply from an agent of an older build has no picks.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        images = try c.decode([String: Data].self, forKey: .images)
        picks = try c.decodeIfPresent([String: Int].self, forKey: .picks) ?? [:]
    }
}

/// One action to run as a press would, from the config app's Test button.
public struct TestRequest: Codable, Equatable {
    public var action: String
    public var step: Int?

    public init(action: String, step: Int?) {
        self.action = action
        self.step = step
    }
}

/// What the XPC service asks of the background part. Called on the main thread.
public protocol AgentControl: AnyObject {
    func status() -> AgentStatus
    /// Re-read the config (from the app: no environment refresh).
    func reload(completion: @escaping (ReloadResult) -> Void)
    /// Run one action as a press would, without the lock check.
    func test(_ request: TestRequest, completion: @escaping (ActionResult) -> Void)
    /// Show this lock photo framing on the N4, or nil to go back to the layout.
    func showLockPhoto(_ framing: LockPhotoConfig?)
    func refreshEnvironment(completion: @escaping (EnvironmentStatus) -> Void)
    /// Exit soon, after the reply has gone; launchd's KeepAlive starts the binary now in the bundle.
    func restart()
    func liveStrip() -> LiveStrip
    /// Ask macOS to list the agent under Accessibility (the app opens the pane); returns whether it's allowed now.
    func requestAccessibility() -> Bool
    /// Fires on deck connect and remove, after each reload, and after each environment read.
    var onStatusChange: (() -> Void)? { get set }
    /// Fires once per redraw that gives live strip blocks new images.
    var onLiveStripChange: (() -> Void)? { get set }
}

/// The background part: the config file, the decks, the user's shell environment and reloads.
/// Lives for the whole process; everything runs on the main thread.
public final class Agent: AgentControl {
    public let configPath: String
    private let environment: ShellEnvironment
    let daemon: Daemon                  // internal for tests
    private var config: AppConfig
    private var configProblem: String?
    private var environmentRefreshPending = false
    private var monitorRebuildPending = false
    /// A reload from outside (SIGHUP, `--post-reload`) logs the whole config; the app's own, one line each.
    private var verboseReloadPending = false
    private let log: (String) -> Void
    public var onStatusChange: (() -> Void)?
    public var onLiveStripChange: (() -> Void)?
    /// The latest image of each live block (a built-in type, or a script with its settings); `liveStrip()` maps them
    /// onto the live preset's blocks.
    private var liveImages: [SlotContent: Data] = [:]
    /// Where the scripts DeckOut ships are (`Contents/Resources/blocks` in the app); `start` copies them beside the
    /// config. Nil: none.
    private let shippedScripts: String?
    private let exitProcess: () -> Void
    /// Read once, at launch: a new app copied over the bundle must not change what this running agent reports.
    public let version: String
    public let build: String

    /// A burst of reload requests (a save per slider step) becomes one reload.
    private lazy var merger = ReloadMerger { [unowned self] in self.reloadNow() }

    /// Reads the config. Without a usable one the decks stay blank and the problem is reported: under launchd's
    /// KeepAlive, exiting would restart it into the same failure forever. A reload that loads replaces it.
    public convenience init(configPath: String, environment: ShellEnvironment = .init(),
                            version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev",
                            build: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "dev",
                            exit: @escaping () -> Void = { Darwin.exit(0) },
                            log: @escaping (String) -> Void = { print($0) }) {
        self.init(configPath: configPath, environment: environment, version: version, build: build, exit: exit,
                  log: log, lockMonitor: LockMonitor(), shippedScripts: Bundle.main.resourcePath.map { $0 + "/blocks" })
    }

    /// The same, with the lock state to use (tests pass one with a fixed answer) and where the shipped scripts are.
    init(configPath: String, environment: ShellEnvironment = .init(), version: String = "dev", build: String = "dev",
         exit: @escaping () -> Void = { Darwin.exit(0) }, log: @escaping (String) -> Void = { print($0) },
         lockMonitor: LockMonitor, shippedScripts: String? = nil) {
        self.configPath = configPath
        self.shippedScripts = shippedScripts
        self.log = log
        self.exitProcess = exit
        self.environment = environment
        self.version = version
        self.build = build
        let startup = ConfigFile.startupConfig(at: configPath)
        if let problem = startup.problem {
            print(problem)
            print("Starting with no decks set up (they stay blank) until a reload loads a config.")
        } else {
            Self.printConfig(startup.config, path: configPath)
        }
        config = startup.config
        configProblem = startup.problem
        // The config's path never changes, so neither does the blocks folder beside it.
        let scripts = ScriptRunner(folder: ScriptBlocks.folder(forConfig: configPath), environment: environment)
        daemon = Daemon(config: startup.config, environment: environment, lockMonitor: lockMonitor, scripts: scripts)
    }

    /// Copies the shipped scripts into the blocks folder, reads the shell environment and opens the decks.
    /// `showLockPhoto`: keep the N4's lock photo up (`--show-lock-photo`).
    public func start(showLockPhoto: Bool) {
        daemon.onDecksChanged = { [weak self] in self?.onStatusChange?() }
        daemon.onLiveImages = { [weak self] images in self?.receiveLiveImages(images) }
        daemon.onNextPreset = { [weak self] deck in self?.switchToNextPreset(deck) }
        daemon.onPicksChanged = { [weak self] in self?.picksChanged() }
        if let shippedScripts {
            ScriptBlocks.installShipped(from: shippedScripts, to: ScriptBlocks.folder(forConfig: configPath)).forEach(log)
        }
        refreshEnvironment { _ in }
        daemon.start()
        if showLockPhoto { daemon.showLockPhoto(config.n4?.lockPhoto) }
    }

    /// A reload from outside (SIGHUP, `--post-reload`): merged with others; it also looks for monitors again,
    /// then reads the environment once.
    public func externalReload() {
        environmentRefreshPending = true
        monitorRebuildPending = true
        verboseReloadPending = true
        merger.request { [weak self] _ in
            guard let self, self.environmentRefreshPending else { return }
            self.environmentRefreshPending = false
            self.refreshEnvironment { _ in }
        }
    }

    // MARK: - AgentControl

    public func status() -> AgentStatus {
        var presets: [String: String] = [:]
        if let n3 = config.n3 { presets[DeckKind.n3.rawValue] = n3.active.name }
        if let n4 = config.n4 { presets[DeckKind.n4.rawValue] = n4.active.name }
        return AgentStatus(version: version, build: build, decks: daemon.connectedKinds.map(\.rawValue).sorted(),
                           activePresets: presets, configProblem: configProblem, environment: environment.status,
                           accessibility: AXIsProcessTrusted())
    }

    public func reload(completion: @escaping (ReloadResult) -> Void) {
        merger.request(completion)
    }

    public func test(_ request: TestRequest, completion: @escaping (ActionResult) -> Void) {
        daemon.run(action: request.action, step: request.step, completion: completion)
    }

    public func showLockPhoto(_ framing: LockPhotoConfig?) {
        daemon.showLockPhoto(framing)
    }

    public func refreshEnvironment(completion: @escaping (EnvironmentStatus) -> Void) {
        environment.refresh { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                let status = self.environment.status
                print(status.state == .resolved ? "Shell environment: resolved"
                                                : "Shell environment: fell back (\(status.detail ?? "unknown"))")
                completion(status)
                self.onStatusChange?()
            }
        }
    }

    public func restart() {
        print("Restart requested by the app")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [exitProcess] in exitProcess() }
    }

    public func requestAccessibility() -> Bool {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let trusted = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        log("Accessibility: \(trusted ? "allowed" : "asked macOS to list DeckOutAgent")")
        return trusted
    }

    public func liveStrip() -> LiveStrip {
        var images: [String: Data] = [:]
        for (block, settings) in config.n4?.strip ?? [:] {
            if let image = liveImages[LayoutPlan.content(of: settings)] { images[block] = image }
        }
        return LiveStrip(images: images, picks: daemon.livePicks())
    }

    /// A turn moved a list knob's pick: the app hears it as a live strip change.
    func picksChanged() {
        onLiveStripChange?()
    }

    /// One redraw's new live block images, one per built-in type or script value (from the Daemon, on the main
    /// thread): the app hears one change. Those not in it keep their last image.
    func receiveLiveImages(_ images: [SlotContent: Data]) {
        liveImages.merge(images) { _, new in new }
        onLiveStripChange?()
    }

    // MARK: - Next preset

    /// Makes `deck`'s next preset live (the file's order, wrapping round) and saves it as the file's `active_preset`, so
    /// the app and a restart follow (BL-033). The file is read fresh, so a hand edit not yet reloaded is built on; a
    /// file that doesn't load is never saved over. One preset, or no section for the deck: nothing is written.
    func switchToNextPreset(_ deck: DeckKind) {
        let name = deck.rawValue.uppercased()
        var fresh: AppConfig
        switch ConfigFile.load(at: configPath) {
        case .success(let loaded): fresh = loaded
        case .failure(let error):
            log("Next preset: \(error.description) — preset not changed")
            return
        }
        let names = deck == .n4 ? fresh.n4?.presets.map(\.name) : fresh.n3?.presets.map(\.name)
        let live = deck == .n4 ? fresh.n4?.active.name : fresh.n3?.active.name
        guard let names, let live else {
            log("Next preset: no \(name) in the config")
            return
        }
        guard names.count > 1 else {
            log("Next preset: \(name) has one preset, nothing to switch to")
            return
        }
        let next = names[((names.firstIndex(of: live) ?? 0) + 1) % names.count]
        if deck == .n4 { fresh.n4?.activePreset = next } else { fresh.n3?.activePreset = next }
        do {
            try ConfigFile.save(fresh, to: configPath)
        } catch {
            let why = (error as? ConfigFile.SaveError)?.description ?? error.localizedDescription
            log("Next preset: couldn't save (\(why)) — preset not changed")
            return
        }
        log("Next preset: \(name) \(live) → \(next)")
        _ = reloadNow(reason: "next preset")
    }

    // MARK: - Reload

    /// Re-read the config through the same security checks; on any failure keep the previous one.
    /// `reason` names, in the one-line log, who asked for a reload that isn't from outside.
    private func reloadNow(reason: String = "from the app") -> ReloadResult {
        let verbose = verboseReloadPending
        verboseReloadPending = false
        if verbose { log("\nReloading config...") }
        let result: ReloadResult
        let rebuildMonitors = monitorRebuildPending
        monitorRebuildPending = false
        switch ConfigFile.load(at: configPath) {
        case .success(let newConfig):
            if verbose { Self.printConfig(newConfig, path: configPath) }
            config = newConfig
            configProblem = nil
            daemon.reload(newConfig, rebuildMonitors: rebuildMonitors)
            log(verbose ? "Config reloaded." : "Config reloaded (\(reason)): \(Self.summary(newConfig))")
            result = ReloadResult(loaded: true, problem: nil)
        case .failure(let error):
            log("\(error.description) — keeping previous config.")
            configProblem = error.description
            result = ReloadResult(loaded: false, problem: error.description)
        }
        onStatusChange?()
        return result
    }

    // MARK: - Load summary

    /// "N3 Default, N4 Work": each deck set up and its live preset.
    static func summary(_ config: AppConfig) -> String {
        let decks = [config.n3.map { "N3 \($0.active.name)" }, config.n4.map { "N4 \($0.active.name)" }].compactMap { $0 }
        return decks.isEmpty ? "no decks set up" : decks.joined(separator: ", ")
    }

    private static func printConfig(_ config: AppConfig, path: String) {
        print("Config loaded from: \(path)")
        if let n3 = config.n3 {
            print(" N3:")
            printPreset(active: n3.activePreset, live: n3.active.name, count: n3.presets.count)
            print("  Brightness:        \(n3.brightness)")
            printButtons(n3.buttons, label: "Buttons")
            printKnobs(n3.knobs)
        }
        if let n4 = config.n4 {
            print(" N4:")
            printPreset(active: n4.activePreset, live: n4.active.name, count: n4.presets.count)
            print("  Brightness:        \(n4.brightness)")
            printButtons(n4.keys, label: "Keys")
            printKnobs(n4.knobs)
            // A hand edit may set a block whose knob below holds a list: the list wins (LayoutPlan.slots).
            for preset in n4.presets {
                for (knob, _) in preset.knobs.filter({ $0.value.list != nil }).sorted(by: { $0.key < $1.key }) {
                    let block = String(knob.dropFirst("knob_".count))
                    if preset.strip[block] != nil {
                        print("  Warning: \(preset.name): \(knob) has a list: strip block \(block)'s own setting is set aside")
                    }
                }
            }
            print("  Strip blocks:      \(n4.strip.count)")
            for (name, block) in n4.strip.sorted(by: { $0.key < $1.key }) {
                let tap = block.action.map { ", tap=\($0)" } ?? ""
                let script = block.type == .script ? " \(block.script ?? "")" : ""
                print("    \(name): \(block.type.rawValue)\(script)\(tap)")
            }
            print("  Swipe:             \(n4.swipe?.action ?? "none")")
            print("  Lock photo:        \(n4.lockPhoto.map { "\($0.path) (zoom \($0.zoom), offset \($0.offsetX), \($0.offsetY))" } ?? "none")")
        }
        if let displays = config.displays, !displays.isEmpty {
            print("  Displays configured: \(displays.count)")
            for d in displays {
                print("    \(d.name): serial=\(d.serial)")
            }
        }
    }

    /// "Preset: Music (2 presets)", and a warning when `active_preset` names no preset.
    private static func printPreset(active: String, live: String, count: Int) {
        if active != live { print("  Warning: active_preset \"\(active)\" not found, using \"\(live)\"") }
        print("  Preset: \(live) (\(count) preset\(count == 1 ? "" : "s"))")
    }

    private static func printButtons(_ buttons: [String: ButtonConfig], label: String) {
        print("  \(label) configured: \(buttons.count)")
        for (name, btn) in buttons.sorted(by: { $0.key < $1.key }) {
            let iconNote = btn.icon.map { " (icon: \($0))" } ?? ""
            print("    \(name): \(btn.action)\(iconNote)")
        }
    }

    private static func printKnobs(_ knobs: [String: KnobConfig]) {
        print("  Knobs configured:  \(knobs.count)")
        for (name, knob) in knobs.sorted(by: { $0.key < $1.key }) {
            if let list = knob.list {
                print("    \(name): list of \(list.count)")
                continue
            }
            let rotateStep = knob.rotate.step.map { ", step: \($0)" } ?? ""
            print("    \(name): rotate=\(knob.rotate.action)\(rotateStep), press=\(knob.press.action)")
        }
    }
}
