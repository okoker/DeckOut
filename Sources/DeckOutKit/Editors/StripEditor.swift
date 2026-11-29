import DeckCore
import SwiftUI

/// A strip block, laid out like a key: what a tap does, then what the block shows (an icon like a key's, a live
/// reading, or nothing) and its settings. The two are independent, except that a block showing an app's own icon
/// follows its tap to another app, as a key does (your image, text or symbol stays); setting a tap never puts an
/// image on a block.
struct StripEditor: View {
    @ObservedObject var model: AppModel
    let control: FaceControl

    var body: some View {
        let knob = "knob_" + control.id
        if model.config?.knob(.n4, knob)?.list != nil {
            listNote(knob)
        } else {
            settings
        }
    }

    /// The knob below holds a list: this block shows its pick, so it has no settings of its own.
    private func listNote(_ knob: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Shows knob \(control.id)'s list")
                .font(.system(size: 12.5, weight: .semibold))
            Text("Turning knob \(control.id) picks what this block shows; pressing the knob or tapping the block opens it.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Edit Knob \(control.id)") { model.selection = knob }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var settings: some View {
        let block = model.stripBlock(control.id)
        let type = block?.type ?? .empty
        let tap = ActionChoice(action: block?.action ?? "none", step: block?.step)
        VStack(alignment: .leading, spacing: 12) {
            FieldRow("Tap") {
                ActionPicker(slot: .stripTap, choice: tap) { model.setStripTap($0, block: control.id) }
            }
            ActionFields(model: model, slot: .stripTap, choice: tap) { model.setStripTap($0, block: control.id) }
            ProblemNote(model: model, id: control.id, choice: tap)
            if tap.needsAccessibility { AccessibilityBanner(model: model) }
            Divider().padding(.vertical, 2)
            FieldRow("Shows") {
                let scripts = model.scripts()
                let own = block?.script.map { ScriptBlocks.split($0).name }
                Picker("", selection: Binding(get: { own.map(ShowsChoice.script) ?? .type(type) }, set: { choice in
                    switch choice {
                    case .type(let type): model.setStripType(type, block: control.id)
                    case .script(let name): model.setStripScript(name, block: control.id)
                    }
                })) {
                    Text("An image").tag(ShowsChoice.type(.picture))
                    Divider()
                    Text("Internet latency").tag(ShowsChoice.type(.internet))
                    Text("CPU and memory").tag(ShowsChoice.type(.load))
                    Text("Volume").tag(ShowsChoice.type(.volume))
                    Divider()
                    ForEach(scripts, id: \.name) { Text(ScriptBlocks.title($0.name)).tag(ShowsChoice.script($0.name)) }
                    if let own, !scripts.contains(where: { $0.name == own }) {
                        Text("\(ScriptBlocks.title(own)) (missing)").tag(ShowsChoice.script(own))
                    }
                    if !scripts.isEmpty || own != nil { Divider() }
                    Text("Nothing").tag(ShowsChoice.type(.empty))
                }
                .labelsHidden()
            }
            switch type {
            case .internet: internetFields(block ?? StripBlockConfig(type: .internet))
            case .picture:
                IconRow(model: model, shape: .stripBlock, choice: tap, icon: block?.icon, tile: block?.tile,
                        setIcon: { model.setStripIcon($0, block: control.id) },
                        setTile: { model.setStripTile($0, block: control.id) })
            case .load: FieldNote(text: "CPU use and memory, every few seconds; red when the Mac is short of memory.")
            case .volume: FieldNote(text: "The Mac's volume, as it changes.")
            case .script: scriptFields(block)
            case .empty: EmptyView()
            }
            Divider().padding(.vertical, 2)
            TestRow(choice: tap) { await model.test(tap) }
            Spacer(minLength: 0)
            Button("Clear Block") { model.clearStripBlock(control.id) }
                .buttonStyle(.plain)
                .foregroundStyle(Color(rgb: 0xFF3B30))
                .disabled(block == nil)
        }
    }

    /// A script block: the settings the script takes (its own hint says which), when it runs, and the fix when it
    /// isn't executable.
    @ViewBuilder
    private func scriptFields(_ block: StripBlockConfig?) -> some View {
        let parts = ScriptBlocks.split(block?.script ?? "")
        let file = model.scripts().first { $0.name == parts.name }
        let hint = file.flatMap { ScriptBlocks.hint(path: $0.path) }
        if let form = ScriptForm(hint: hint) {
            let values = form.values(from: parts.settings)
            ForEach(Array(form.fields.enumerated()), id: \.offset) { index, field in
                // Read the settings as they are now, not as they were when the form was drawn: a field just committed
                // by losing focus must not be written back old.
                let save = { (value: String) in
                    let now = ScriptBlocks.split(model.stripBlock(control.id)?.script ?? "").settings
                    model.setStripScriptSettings(form.updating(settings: now, index: index, value: value), block: control.id)
                }
                switch field {
                case .text(let label):
                    FieldRow(label) { CommitTextField(value: values[index], placeholder: "", commit: save) }
                case .choice(let options):
                    FieldRow("") {
                        Picker("", selection: Binding(get: { values[index] }, set: save)) {
                            ForEach(options, id: \.self) { Text($0.capitalized).tag($0) }
                        }
                        .pickerStyle(.radioGroup)
                        .horizontalRadioGroupLayout()
                        .labelsHidden()
                    }
                }
            }
        } else {
            FieldRow("Settings") {
                CommitTextField(value: parts.settings, placeholder: hint ?? "") { model.setStripScriptSettings($0, block: control.id) }
            }
            if let hint { FieldNote(text: hint) }
        }
        if let file {
            FieldNote(text: "From blocks/\((file.path as NSString).lastPathComponent), every \(Self.every(file.interval)).")
            if let problem = model.scriptProblem(control.id) {
                HStack(spacing: 8) {
                    FieldNote(text: problem, warning: true)
                    if MissingFiles.canMakeExecutable(file.path) {
                        Button("Make Executable") { model.makeExecutable(file.path) }.controlSize(.small)
                    }
                }
                if let why = model.executableProblem { FieldNote(text: why, warning: true) }
            }
        } else if let problem = model.scriptProblem(control.id) {
            FieldNote(text: problem, warning: true)
        }
    }

    /// How often a script runs, in words: "minute", "10 minutes", "hour", "2 hours".
    static func every(_ interval: TimeInterval) -> String {
        let seconds = Int(interval)
        if seconds % 60 != 0 { return "\(seconds) seconds" }
        if seconds % 3600 == 0 { let h = seconds / 3600; return h == 1 ? "hour" : "\(h) hours" }
        let m = max(1, seconds / 60)
        return m == 1 ? "minute" : "\(m) minutes"
    }

    @ViewBuilder
    private func internetFields(_ block: StripBlockConfig) -> some View {
        FieldRow("Host") {
            CommitTextField(value: block.host, placeholder: StripBlockConfig.defaultHost) { host in
                model.setStripHost(host, block: control.id)
            }
        }
        FieldRow("Arrow at") {
            Stepper(value: Binding(get: { Int(block.arrowMs) },
                                   set: { ms in model.editStripBlock(control.id) { $0.arrowMs = Double(ms) } }),
                    in: 0...50) {
                Text("\(Int(block.arrowMs)) ms change").monospacedDigit()
            }
            .fixedSize()
        }
        FieldRow("Red after") {
            Stepper(value: Binding(get: { Int(block.timeoutS.rounded()) },
                                   set: { s in model.editStripBlock(control.id) { $0.timeoutS = Double(s) } }),
                    in: 1...10) {
                Text("\(Int(block.timeoutS.rounded())) s without an answer").monospacedDigit()
            }
            .fixedSize()
        }
    }
}

/// What a strip block's Shows menu can pick: a kind of block, or one of the scripts.
private enum ShowsChoice: Hashable {
    case type(StripBlockType)
    case script(String)
}

/// What's wrong with a control's files, and the fix when there is one (make a script executable).
struct ProblemNote: View {
    @ObservedObject var model: AppModel
    let id: String
    let choice: ActionChoice

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let problem = model.problems[id] {
                HStack(spacing: 8) {
                    FieldNote(text: problem, warning: true)
                    if case .runScript(let path) = choice, MissingFiles.scriptProblem(path) == .notExecutable {
                        Button("Make Executable") { model.makeExecutable(path) }.controlSize(.small)
                    }
                }
                if let why = model.executableProblem { FieldNote(text: why, warning: true) }
            }
            if let path = filePath,
               let note = MissingFiles.guardedFolderNote(path, home: FileManager.default.homeDirectoryForCurrentUser.path) {
                FieldNote(text: note)
            }
        }
    }

    private var filePath: String? {
        switch choice {
        case .runScript(let path), .openFile(let path): return path.isEmpty ? nil : path
        default: return nil
        }
    }
}
