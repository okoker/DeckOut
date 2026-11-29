import Foundation

/// What one image slot shows.
enum SlotContent: Hashable {
    case icon(String)               // a key's icon file
    case picture(String)            // a `picture` strip block
    case strip(StripBlockType)      // a live strip block (internet, load, volume), drawn from its latest reading
    case script(String)             // a `script` strip block: the script's name and settings, drawn by the Daemon
    case blank
}

/// Every image slot of a deck and what it shows. Every redraw (start-up, reload, unlock) makes an image for each
/// slot of this plan — icons through `SlotImageCache`, which reads each file's bytes again and renders only when
/// they changed; live blocks from their latest reading — and sends only the slots whose image differs from what the
/// deck shows (`ShownSlots`); unlock sends every slot.
enum LayoutPlan {

    /// A strip block whose knob below holds a list shows the list's pick (`picks`), whatever the block's own
    /// setting: an icon, else black.
    static func slots(model: DeckModel, config: AppConfig, picks: KnobPicks = KnobPicks()) -> [UInt8: SlotContent] {
        var plan: [UInt8: SlotContent] = [:]
        let keys: [String: ButtonConfig]
        switch model.kind {
        case .n3: keys = config.n3?.buttons ?? [:]
        case .n4: keys = config.n4?.keys ?? [:]
        }
        for (key, slot) in model.keySlots {
            plan[slot] = keys[key]?.icon.map { .icon($0) } ?? .blank
        }
        for (block, slot) in model.stripSlots {
            let knob = KnobPicks.knob(under: block)
            if let n4 = config.n4, let list = n4.knobs[knob]?.list {
                let at = picks.pick(.n4, preset: n4.active.name, knob: knob, count: list.count)
                plan[slot] = at.flatMap { list[$0].icon }.map { .picture($0) } ?? .blank
                continue
            }
            plan[slot] = config.n4?.strip[block].map(content(of:)) ?? .blank
        }
        return plan
    }

    /// What a strip block shows by its own setting.
    static func content(of block: StripBlockConfig) -> SlotContent {
        switch block.type {
        case .internet, .load, .volume:
            return .strip(block.type)
        case .picture:
            return block.icon.map { .picture($0) } ?? .blank
        case .script:
            guard let script = block.script, !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .blank }
            return .script(script)
        case .empty:
            return .blank
        }
    }

    /// The image for a static slot. Always an image: a missing or unreadable file, and live blocks
    /// (drawn by the Daemon from their readings), fall back to black at the slot's size.
    static func render(_ content: SlotContent, slot: UInt8, model: DeckModel) -> Data {
        let image: Data?
        switch content {
        case .icon(let path):
            image = model.kind == .n3 ? ImageLoader.loadAsJPEG(path: path) : IconImage.renderN4(path: path)
        case .picture(let path):
            image = StripRenderer.picture(path: path)
        case .strip, .script, .blank:
            image = nil
        }
        return image ?? blank(slot: slot, model: model)
    }

    /// The same from the file's bytes, already read (`SlotImageCache` renders this way, so the image it keeps is
    /// always the one for the bytes it read).
    static func render(_ content: SlotContent, bytes: Data, slot: UInt8, model: DeckModel) -> Data {
        let image: Data?
        switch content {
        case .icon(let path):
            image = model.kind == .n3 ? ImageLoader.loadAsJPEG(data: bytes, path: path)
                                      : IconImage.renderN4(data: bytes, path: path)
        case .picture(let path):
            image = StripRenderer.picture(data: bytes, path: path)
        case .strip, .script, .blank:
            image = nil
        }
        return image ?? blank(slot: slot, model: model)
    }

    /// A black image at the slot's size.
    static func blank(slot: UInt8, model: DeckModel) -> Data {
        let size = model.imageSize(slot: slot)
        return StripRenderer.blank(w: size.width, h: size.height)
    }
}
