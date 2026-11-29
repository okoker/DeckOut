import Foundation

/// Drives every connected deck: start-up, layout, keepalive, and inputs → actions.
/// Lives for the whole process; everything runs on the main thread.
public final class Daemon {
    private var config: AppConfig
    private var dispatcher: ActionDispatcher
    private let decks = DeckManager()
    /// Key icons and picture blocks, rendered again only when a file's bytes change.
    private let slotImages = SlotImageCache()
    private var keepaliveTimer: Timer?
    private let lockMonitor: LockMonitor

    /// A lock photo framing shown on the N4 while unlocked: the config app's photo mode, or `--show-lock-photo`.
    /// Keys and knobs work as usual; live readings pause.
    private var lockPhotoPreview: LockPhotoConfig?
    /// The preview's photo, decoded once while the preview is up (a drag sends a framing per move).
    private let previewPhotos = LockPhoto.PreviewCache()

    /// Live readings pause while the lock photo or the locked layout is up.
    private var livePaused: Bool { lockMonitor.locked || lockPhotoPreview != nil }

    // Live strip blocks: each source runs only while a connected deck shows its block.
    private let volumeWatcher = VolumeWatcher()
    private var volumeReading: (percent: Int?, muted: Bool)?
    private var loadActive = false
    private var cpuTicks: CPUTicks?
    private var loadReading: LoadReading?

    private var latencyProbe: LatencyProbe?
    private var latencyInFlightSince: Date?
    private var latencyPrevious: Double?
    private var internetReading: InternetReading?

    private struct InternetReading: Equatable {
        let ms: Double?
        let trend: Trend
        let failed: Bool
        /// What the block shows; two readings that look the same don't redraw.
        var shown: String { failed ? "failed" : "\(ms.map(StripRenderer.latencyFigure) ?? "–") \(trend)" }
    }

    private struct LoadReading: Equatable {
        let cpu: Int?
        let mem: Int?
        let memLevel: PressureLevel?
    }

    /// Runs the scripts of the script blocks on screen (nil in tests that feed results by hand).
    private let scripts: ScriptRunner?
    /// Each script value's (`weather:London`) last result: a reading, the last reading after a failed run, or a
    /// failure with no reading since the agent started. A script with no result yet has no entry.
    private var scriptStates: [String: ScriptState] = [:]
    /// The image of each entry in `scriptStates`, made once when its state changes. Both are written only by
    /// `receive`.
    private var scriptImages: [String: Data] = [:]

    private enum ScriptState: Equatable {
        case good(ScriptReading)
        case stale(ScriptReading)
        case broken
    }

    /// Monitor brightness (DDC via `m1ddc`). One control lives across reloads: building it runs `m1ddc` to list the
    /// monitors, which can stall, so it is built off the main thread, and again only when `displays` changes.
    private var brightness: BrightnessControl?
    private var brightnessBuilding = false
    private(set) var brightnessGeneration = 0      // a build that finishes after a newer one started is dropped

    /// The user's shell environment, shared with every dispatcher; `refresh` is the owner's business.
    private let environment: ShellEnvironment

    /// `lockMonitor`: tests pass one with a fixed answer; the agent uses the session's. `scripts` runs the script
    /// blocks' scripts; its results come to `receive`.
    init(config: AppConfig, environment: ShellEnvironment, lockMonitor: LockMonitor = LockMonitor(),
         scripts: ScriptRunner? = nil) {
        self.config = config
        self.environment = environment
        self.lockMonitor = lockMonitor
        self.scripts = scripts
        self.dispatcher = ActionDispatcher(config: config, brightness: nil, environment: environment)
        scripts?.onResult = { [weak self] script, result in self?.receive(script: script, result: result) }
    }

    /// True when the monitors to control differ (order included: it decides the cycle order). Nil and empty
    /// both mean "no monitors".
    static func displaysChanged(_ old: [DisplayConfig]?, _ new: [DisplayConfig]?) -> Bool {
        (old ?? []) != (new ?? [])
    }

    /// Called after a deck connects or is removed.
    var onDecksChanged: (() -> Void)?
    /// Called once per redraw with the images it made for live strip blocks, one per live content (a built-in block
    /// type, or a script with its settings), whether they were sent or already showing (the config app shows them in
    /// its drawing).
    var onLiveImages: (([SlotContent: Data]) -> Void)?
    /// Called when a control set to `next_preset` is used (not while locked): the agent owns the file.
    var onNextPreset: ((DeckKind) -> Void)?
    /// Fires after a turn moves a list knob's pick (the agent tells the app, which draws the block above it).
    var onPicksChanged: (() -> Void)?

    /// Where each list knob is in its list, in memory only (docs/design/knob_lists.md).
    private(set) var picks = KnobPicks()

    /// Each list knob's pick on the N4's live preset (knob → item index); an empty list has none.
    func livePicks() -> [String: Int] {
        guard let n4 = config.n4 else { return [:] }
        var shown: [String: Int] = [:]
        for (knob, settings) in n4.knobs {
            guard let list = settings.list else { continue }
            shown[knob] = picks.pick(.n4, preset: n4.active.name, knob: knob, count: list.count)
        }
        return shown
    }

    /// The decks plugged in now.
    var connectedKinds: [DeckKind] { decks.connections.map { $0.model.kind } }

    public func start() {
        rebuildBrightness(for: config.displays)
        decks.onConnect = { [weak self] connection in
            self?.connected(connection)
            self?.onDecksChanged?()
        }
        decks.onRemove = { [weak self] _ in
            self?.updateLiveSources()
            self?.onDecksChanged?()
        }
        decks.onInput = { [weak self] kind, input in self?.handle(kind, input) }
        volumeWatcher.onChange = { [weak self] percent, muted in
            print("Volume: \(percent.map { "\($0)%" } ?? "–")\(muted ? ", muted" : "")")
            self?.volumeReading = (percent, muted)
            self?.redrawLive(.strip(.volume))
        }
        lockMonitor.onChange = { [weak self] locked in self?.lockChanged(locked) }
        lockMonitor.start()
        print("Screen \(lockMonitor.locked ? "locked" : "unlocked") at start")
        decks.start()
        keepaliveTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    /// Switch to a new, already validated config and redraw every connected deck in place, sending only the slots
    /// whose image changed. The monitor control is rebuilt when `displays` changed, or when `rebuildMonitors` asks
    /// (a reload from outside: it finds monitors plugged in, or `m1ddc` installed, since start, as every reload did
    /// in v1.0.0).
    public func reload(_ newConfig: AppConfig, rebuildMonitors: Bool = false) {
        let started = Date()
        let displaysChanged = Self.displaysChanged(config.displays, newConfig.displays)
        config = newConfig
        for preset in newConfig.n4?.presets ?? [] {
            for (knob, settings) in preset.knobs {
                if let list = settings.list { picks.settle(.n4, preset: preset.name, knob: knob, count: list.count) }
            }
        }
        dispatcher = makeDispatcher()
        if displaysChanged || rebuildMonitors { rebuildBrightness(for: newConfig.displays) }
        for connection in decks.connections {
            connection.setBrightness(brightness(for: connection.model.kind))
            showCurrent(connection)
        }
        updateLiveSources()
        // A swipe or an edit may bring other lists, or move a pick a shorter list no longer reaches: the app hears
        // the live preset's picks again.
        if config.n4?.knobs.values.contains(where: { $0.list != nil }) == true { onPicksChanged?() }
        print("Reloaded in \(Int(Date().timeIntervalSince(started) * 1000)) ms")
    }

    private func makeDispatcher() -> ActionDispatcher {
        let dispatcher = ActionDispatcher(config: config, brightness: brightness, environment: environment)
        dispatcher.brightnessBuilding = brightnessBuilding
        return dispatcher
    }

    /// Shuts the old monitor control down and builds one for `displays` off the main thread. Until it is
    /// ready, brightness actions log "monitors not ready yet".
    private func rebuildBrightness(for displays: [DisplayConfig]?) {
        // Off main: shutdown waits on the control's queue, which a hung m1ddc call could hold.
        if let old = brightness { DispatchQueue.global(qos: .utility).async { old.shutdown() } }
        brightness = nil
        brightnessGeneration += 1
        let generation = brightnessGeneration
        guard let displays, !displays.isEmpty else {
            brightnessBuilding = false
            dispatcher.brightnessControl = nil
            dispatcher.brightnessBuilding = false
            return
        }
        brightnessBuilding = true
        dispatcher.brightnessControl = nil
        dispatcher.brightnessBuilding = true
        DispatchQueue.global(qos: .userInitiated).async {
            let started = Date()
            let control = BrightnessControl(displays: displays)
            let ms = Int(Date().timeIntervalSince(started) * 1000)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.brightnessGeneration == generation else {
                    control?.shutdown()          // displays changed again meanwhile
                    return
                }
                print("Monitors ready in \(ms) ms")
                self.brightness = control
                self.brightnessBuilding = false
                self.dispatcher.brightnessControl = control
                self.dispatcher.brightnessBuilding = false
            }
        }
    }

    /// Every 5 s: keepalive to every deck, the lock re-check, then the periodic live-block readings and the scripts
    /// that are due.
    private func tick() {
        decks.connections.forEach { $0.keepalive() }
        lockMonitor.recheck()
        if loadActive { sampleLoad() }
        if latencyProbe != nil { measureLatency() }
        scripts?.tick()
    }

    // MARK: - Decks

    private func connected(_ connection: DeckConnection) {
        connection.start(brightness: brightness(for: connection.model.kind))
        showCurrent(connection)
        updateLiveSources()
    }

    /// The layout, or — while the Mac is locked — the N4's lock photo if one is set. Only the slots whose image
    /// changed are sent; with `everySlot`, every slot (unlock: a deck may have reset itself meanwhile).
    private func showCurrent(_ connection: DeckConnection, everySlot: Bool = false) {
        if livePaused, drawLockPhoto(connection, everySlot: everySlot) { return }
        drawAll(connection, everySlot: everySlot)
    }

    private func brightness(for kind: DeckKind) -> Int {
        switch kind {
        case .n3: return config.n3?.brightness ?? 50
        case .n4: return config.n4?.brightness ?? 50
        }
    }

    /// Makes the image of every slot of the deck's layout plan (a black image where nothing is set; icons from the
    /// cache, live blocks and script blocks from their latest reading, black without one) and sends, in place, those
    /// that differ from what the deck shows — every slot with `everySlot` — then one commit if any was sent. No
    /// clear, unless the model needs one.
    func drawAll(_ connection: DeckConnection, everySlot: Bool = false) {
        let started = Date()
        let model = connection.model
        let plan = LayoutPlan.slots(model: model, config: config, picks: picks)
        if model.clearsBeforeRedraw { connection.clearAll() }
        var images = slotImages.images(plan: plan, model: model)
        var live: [SlotContent: Data] = [:]
        for (slot, content) in plan.sorted(by: { $0.key < $1.key }) {
            switch content {
            case .strip, .script:
                let jpeg = liveImage(content)
                if let jpeg { live[content] = jpeg }
                images[slot] = jpeg ?? LayoutPlan.blank(slot: slot, model: model)
            case .icon, .picture, .blank:
                continue
            }
        }
        let sent = connection.drawChanged(images, everySlot: everySlot)
        if !live.isEmpty { onLiveImages?(live) }
        let ms = Int(Date().timeIntervalSince(started) * 1000)
        print("Drew \(sent) of \(plan.count) slots on \(model.kind.rawValue) in \(ms) ms")
    }

    // MARK: - Lock

    /// Locked: live readings pause and the N4 shows its lock photo (without one, every deck keeps its
    /// layout, inert). Unlocked: every deck redraws every slot (a deck that reset itself while locked, e.g.
    /// through sleep, is put right) and live readings resume.
    private func lockChanged(_ locked: Bool) {
        print(locked ? "Screen locked" : "Screen unlocked")
        updateLiveSources()
        for connection in decks.connections {
            if locked {
                _ = drawLockPhoto(connection)
            } else {
                showCurrent(connection, everySlot: true)
            }
        }
    }

    /// Shows `framing` on the N4 until called with nil, which goes back to the layout (or, while locked, to the
    /// configured lock photo). Live readings pause meanwhile.
    public func showLockPhoto(_ framing: LockPhotoConfig?) {
        lockPhotoPreview = framing
        if framing == nil { previewPhotos.clear() }
        updateLiveSources()
        for connection in decks.connections where connection.model.kind == .n4 {
            showCurrent(connection)
        }
    }

    /// Draws the lock photo across an N4's keys and strip: the preview framing if one is up, else the config's.
    /// Sends only the pieces that differ from what the deck shows (every piece with `everySlot`).
    /// False (nothing drawn) for another deck, with no photo set, or when the photo can't be read.
    @discardableResult
    private func drawLockPhoto(_ connection: DeckConnection, everySlot: Bool = false) -> Bool {
        guard connection.model.kind == .n4, let framing = lockPhotoPreview ?? config.n4?.lockPhoto else { return false }
        let started = Date()
        let slices = LockPhoto.slicesToDraw(framing, previewing: lockPhotoPreview != nil, cache: previewPhotos)
        guard !slices.isEmpty else { return false }
        let sent = connection.drawChanged(slices, everySlot: everySlot)
        print("Drew lock photo on n4 (\(sent) of \(slices.count) slots) in \(Int(Date().timeIntervalSince(started) * 1000)) ms")
        return true
    }

    // MARK: - Live strip blocks

    /// The live blocks (built-in types, and scripts with their settings) shown on any connected deck.
    private func liveContentShown() -> Set<SlotContent> {
        var shown = Set<SlotContent>()
        for connection in decks.connections {
            for content in LayoutPlan.slots(model: connection.model, config: config).values {
                switch content {
                case .strip, .script: shown.insert(content)
                case .icon, .picture, .blank: break
                }
            }
        }
        return shown
    }

    /// Runs the measurements and scripts something on screen needs and stops the rest.
    private func updateLiveSources() {
        let shown = livePaused ? [] : liveContentShown()
        if shown.contains(.strip(.volume)) {
            volumeWatcher.start()
        } else {
            volumeWatcher.stop()
            volumeReading = nil
        }

        if shown.contains(.strip(.load)), !loadActive {
            loadActive = true
            cpuTicks = SystemLoad.readTicks()
            loadReading = nil
            // First CPU figure after 1 s rather than at the next 5 s tick.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self, self.loadActive else { return }
                self.sampleLoad()
                if let r = self.loadReading {
                    print("Load block running: CPU \(r.cpu.map(String.init) ?? "–")%, memory \(r.mem.map(String.init) ?? "–")% (\(r.memLevel.map { "\($0)" } ?? "–"))")
                }
            }
        } else if !shown.contains(.strip(.load)), loadActive {
            loadActive = false
            cpuTicks = nil
            loadReading = nil
        }

        if shown.contains(.strip(.internet)), let block = internetBlock() {
            if latencyProbe?.host != block.host || latencyProbe?.timeout != block.timeoutS {
                latencyProbe = LatencyProbe(host: block.host, timeout: block.timeoutS)
                latencyInFlightSince = nil
                latencyPrevious = nil
                internetReading = nil
                measureLatency()
            }
        } else if latencyProbe != nil {
            latencyProbe = nil
            latencyInFlightSince = nil
            latencyPrevious = nil
            internetReading = nil
        }

        // Results can come back at once (a failed check); `receive` only records and redraws.
        var scriptsShown = Set<String>()
        for case .script(let script) in shown { scriptsShown.insert(script) }
        scripts?.show(scriptsShown)
    }

    /// The settings of the (first) internet block; every internet block shows the same reading.
    private func internetBlock() -> StripBlockConfig? {
        config.n4?.strip.sorted(by: { $0.key < $1.key }).first(where: { $0.value.type == .internet })?.value
    }

    /// Starts one latency reading, unless one is still running. A lookup can hang far past the echo
    /// timeout when DNS is down: then the block turns red now instead of waiting for it.
    private func measureLatency() {
        guard let probe = latencyProbe else { return }
        if let since = latencyInFlightSince {
            if Date().timeIntervalSince(since) > probe.timeout { showLatency(nil, stillRunning: true) }
            return
        }
        latencyInFlightSince = Date()
        probe.measure { [weak self] ms in
            guard let self, self.latencyProbe === probe else { return }   // probe replaced or stopped
            self.latencyInFlightSince = nil
            self.showLatency(ms)
        }
    }

    private func showLatency(_ ms: Double?, stillRunning: Bool = false) {
        let reading: InternetReading
        if let ms {
            let threshold = internetBlock()?.arrowMs ?? 2
            reading = InternetReading(ms: ms, trend: Trend.from(previous: latencyPrevious, current: ms, thresholdMs: threshold),
                                      failed: false)
        } else {
            reading = InternetReading(ms: nil, trend: .none, failed: true)
        }
        latencyPrevious = ms
        if internetReading == nil || internetReading?.failed != reading.failed {
            let host = latencyProbe?.host ?? "?"
            print(reading.failed
                  ? "Internet: no reply from \(host)\(stillRunning ? " (lookup or echo still running)" : "")"
                  : "Internet: \(host) answers in \(StripRenderer.latencyFigure(ms ?? 0)) ms")
        }
        let changed = internetReading?.shown != reading.shown
        internetReading = reading
        if changed { redrawLive(.strip(.internet)) }
    }

    /// One load reading; redraws the load blocks only when a figure changed.
    private func sampleLoad() {
        let ticks = SystemLoad.readTicks()
        var cpu: Int?
        if let previous = cpuTicks, let ticks { cpu = SystemLoad.cpuPercent(prev: previous, cur: ticks) }
        cpuTicks = ticks
        let reading = LoadReading(cpu: cpu, mem: SystemLoad.memoryPercent(), memLevel: SystemLoad.pressureLevel())
        guard reading != loadReading else { return }
        loadReading = reading
        redrawLive(.strip(.load))
    }

    /// The image for a live block from its latest reading: a built-in block's, or a script block's from its state.
    /// Nil for a script with no result yet (it shows black), and for slots that aren't live.
    func liveImage(_ content: SlotContent) -> Data? {
        switch content {
        case .strip(.volume):
            let reading = volumeReading ?? VolumeControl.current().map { (percent: Optional($0.percent), muted: $0.muted) }
            return StripRenderer.volume(percent: reading?.percent, muted: reading?.muted ?? false)
        case .strip(.load):
            let r = loadReading ?? LoadReading(cpu: nil, mem: SystemLoad.memoryPercent(), memLevel: SystemLoad.pressureLevel())
            return StripRenderer.load(cpu: r.cpu, mem: r.mem, memLevel: r.memLevel)
        case .strip(.internet):
            let r = internetReading
            return StripRenderer.internet(ms: r?.ms, trend: r?.trend ?? .none, failed: r?.failed ?? false)
        case .script(let script):
            return scriptImages[script]
        case .strip, .icon, .picture, .blank:
            return nil
        }
    }

    /// Redraws only the slots showing `content`, on every deck that shows it, and only where the image differs.
    func redrawLive(_ content: SlotContent) {
        guard !livePaused, let jpeg = liveImage(content) else { return }   // never over the lock photo
        onLiveImages?([content: jpeg])
        for connection in decks.connections {
            let slots = LayoutPlan.slots(model: connection.model, config: config).filter { $0.value == content }
            connection.drawChanged(slots.mapValues { _ in jpeg }, everySlot: false)
        }
    }

    // MARK: - Script blocks

    /// One run's result for a script value (from the runner, on the main thread): a reading shows in colour; a
    /// failure after a reading keeps that reading in black and white, and with none, shows the test card. Logs when
    /// the state changes kind, and redraws the script's blocks when their image changed. It never starts a run: the
    /// runner may call it from inside `show` or `tick`.
    func receive(script: String, result: ScriptResult) {
        let old = scriptStates[script]
        let new: ScriptState
        switch (result, old) {
        case (.reading(let reading), _):
            new = .good(reading)
        case (.failed, .good(let reading)?), (.failed, .stale(let reading)?):
            new = .stale(reading)
        case (.failed, .broken?), (.failed, nil):
            new = .broken
        }
        if !Self.sameKind(old, new) {
            switch result {
            case .reading: print("Script \(script): reading")
            case .failed(let reason): print("Script \(script): \(reason)")
            }
        }
        guard new != old else { return }      // another failure, or the same reading: nothing changed
        scriptStates[script] = new
        let label = ScriptBlocks.label(ScriptBlocks.split(script).name)
        let image: Data
        switch new {
        case .good(let reading): image = StripRenderer.script(reading, label: label)
        case .stale(let reading): image = StripRenderer.blackAndWhite(StripRenderer.script(reading, label: label))
        case .broken: image = StripRenderer.testCard(label: label)
        }
        guard image != scriptImages[script] else { return }
        scriptImages[script] = image
        redrawLive(.script(script))
    }

    /// The link each script value's last reading gave, kept while it is shown in black and white: a tap on a script
    /// block with no tap of its own opens it.
    func scriptLinks() -> [String: URL] {
        scriptStates.compactMapValues { state in
            switch state {
            case .good(let reading), .stale(let reading): return reading.link
            case .broken: return nil
            }
        }
    }

    /// Whether two states are the same kind (both readings, both offline, both broken, or both no result).
    private static func sameKind(_ a: ScriptState?, _ b: ScriptState?) -> Bool {
        switch (a, b) {
        case (.good?, .good?), (.stale?, .stale?), (.broken?, .broken?), (nil, nil): return true
        default: return false
        }
    }

    // MARK: - Input

    /// Runs one action exactly as a press would, minus the lock check (the config app's Test button).
    func run(action: String, step: Int?, completion: @escaping (ActionResult) -> Void) {
        print("Test → \(action)\(step.map { " step \($0)" } ?? "")")
        dispatcher.execute(ResolvedAction(action: action, step: step), completion: completion)
    }

    func handle(_ kind: DeckKind, _ input: DeckInput) {
        if let outcome = ActionResolver.listOutcome(input, deck: kind, config: config, picks: picks) {
            handleList(kind, input, outcome)
            return
        }
        switch input {
        case .keyDown, .stripTap, .swipe: lockMonitor.recheck()     // don't trust a stale "unlocked"
        default: break
        }
        guard let resolved = ActionResolver.resolve(input, deck: kind, config: config, scriptLinks: scriptLinks()) else {
            switch input {
            case .keyUp, .knobUp: break
            default: print("Input \(kind.rawValue) \(input) → nothing")
            }
            return
        }
        let step = resolved.step.map { " step \($0)" } ?? ""
        guard LockPolicy.allows(input, action: resolved.action, locked: lockMonitor.locked) else {
            print("Input \(kind.rawValue) \(input) → \(resolved.action)\(step): ignored while locked")
            return
        }
        print("Input \(kind.rawValue) \(input) → \(resolved.action)\(step)")
        perform(kind, resolved)
    }

    /// Runs an action that passed the lock check: `next_preset` goes to the agent, which owns the file; the rest to
    /// the dispatcher.
    private func perform(_ kind: DeckKind, _ resolved: ResolvedAction) {
        if resolved.action == ActionConfig.nextPreset.action {
            onNextPreset?(kind)
            return
        }
        dispatcher.execute(resolved)
    }

    /// A list knob's turn, press, or the tap of the block above it. While the Mac is locked none of them does
    /// anything, whatever the pick is. A turn moves the pick and redraws (only the block above changes, so only it
    /// is sent); a press or tap runs the pick as a key press would.
    private func handleList(_ kind: DeckKind, _ input: DeckInput, _ outcome: ListOutcome) {
        lockMonitor.recheck()                                       // a press may open a site or an app
        guard !lockMonitor.locked else {
            print("Input \(kind.rawValue) \(input) → list: ignored while locked")
            return
        }
        switch outcome {
        case .turn(let knob, let sign):
            guard let n4 = config.n4, let list = n4.knobs[knob]?.list,
                  let at = picks.turn(.n4, preset: n4.active.name, knob: knob, by: sign, count: list.count) else {
                print("Input \(kind.rawValue) \(input) → list is empty")
                return
            }
            print("Input \(kind.rawValue) \(input) → list \(at + 1)/\(list.count) \(list[at].action)")
            for connection in decks.connections where connection.model.kind == .n4 { showCurrent(connection) }
            onPicksChanged?()
        case .empty:
            print("Input \(kind.rawValue) \(input) → list is empty")
        case .run(let resolved):
            let step = resolved.step.map { " step \($0)" } ?? ""
            print("Input \(kind.rawValue) \(input) → list: \(resolved.action)\(step)")
            perform(kind, resolved)
        }
    }
}
