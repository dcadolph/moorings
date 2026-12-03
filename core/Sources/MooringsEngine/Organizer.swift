import MooringsCore

// Organizer lays out several free windows at once: it tiles and cascades them, cycles the windows
// of a stack or a slot, mirrors them, fits, fills and tidies the channel and undoes what it moved.
public final class Organizer {
    // tidyCounts lists how many front windows the Tidy entries line up.
    public static let tidyCounts = [2, 3]

    // engine is the orchestration this object calls: wake, moor, save, landed.
    unowned let engine: Engine
    // platform reads and moves the windows.
    private let platform: Platform
    // anchors is the layout the organizer reads and changes.
    private let anchors: Anchors

    // init builds an organizer on engine's platform and anchors.
    public init(engine: Engine, platform: Platform, anchors: Anchors) {
        self.engine = engine
        self.platform = platform
        self.anchors = anchors
    }

    // area returns the frame organize actions work in on screen i: the channel on the ultrawide and
    // the usable frame elsewhere.
    public func area(_ screens: Screens, _ i: Int) -> Frame {
        i == anchors.stage(screens) ? anchors.channel(screens.usable[i]) : screens.usable[i]
    }

    // place moves each window to the frame at the same index, saving where each was first so Undo
    // and Restore can put it back.
    private func place(_ list: [WindowInfo], _ frames: [Frame]) -> Bool {
        for (w, f) in zip(list, frames) {
            anchors.save(w)
            platform.windows.move(w.id, to: f, from: nil, behavior: anchors.choices.behavior)
        }
        engine.wake()
        return !list.isEmpty
    }

    // organizable returns the windows on screen i that organize actions may move, front-most first:
    // not pinned, fullscreen, stashed, cast off or a file panel.
    private func organizable(_ windows: [WindowInfo], _ screens: Screens, _ i: Int) -> [WindowInfo] {
        windows.filter {
            !anchors.pinned($0) && !$0.isFullScreen && !anchors.stashed.contains($0.id) && !anchors.isCastOff($0.id)
                && !$0.isFilePanel && screens.index($0.frame) == i
        }
    }

    // walk returns the windows Cycle channel windows walks on screens in the order it walks them, every
    // organizable window on the anchoring display by id, and nil when no display anchors.
    public func walk(_ windows: [WindowInfo], _ screens: Screens) -> [WindowInfo]? {
        guard let u = anchors.stage(screens) else { return nil }
        return organizable(windows, screens, u).sorted { $0.id < $1.id }
    }

    // stage returns the screen the channel actions work on, the ultrawide while it is attached and
    // the focused window's screen otherwise, with its organizable windows.
    private func stage(_ scan: Scan, _ screens: Screens) -> (i: Int, list: [WindowInfo])? {
        guard let i = anchors.stage(screens) ?? scan.focused.flatMap({ screens.index($0.frame) }) else { return nil }
        return (i, organizable(scan.windows, screens, i))
    }

    // sorted returns list ordered by order on the tile inputs.
    private func sorted(_ list: [WindowInfo], _ order: (TileWindow, TileWindow) -> Bool) -> [WindowInfo] {
        list.sorted { order(TileWindow(id: $0.id, frame: $0.frame), TileWindow(id: $1.id, frame: $1.frame)) }
    }

    // run applies organize action name on the focused window's screen and reports whether anything
    // changed.
    @discardableResult
    public func run(_ name: String) -> Bool {
        guard !anchors.choices.paused else { return false }
        let screens = platform.screens.current()
        let scan = platform.windows.scan(screens, full: true)
        if name == Tile.fitName {
            return fit(scan, screens)
        }
        if name == Tile.fillAllName {
            return fillAll(scan, screens)
        }
        guard let win = scan.focused, let i = screens.index(win.frame) else { return false }
        let a = area(screens, i)
        let gap = anchors.choices.gapPx
        let list = organizable(scan.windows, screens, i)
        switch name {
        case "tile-columns":
            let l = sorted(list, Tile.byX)
            return place(l, Tile.columns(a, l.count, gap: gap))
        case "tile-rows":
            let l = sorted(list, Tile.byY)
            return place(l, Tile.rows(a, l.count, gap: gap))
        case "tile-all":
            let l = sorted(list, Tile.byY)
            return place(l, Tile.grid(a, l.count, gap: gap))
        case "tile-active-app":
            let l = sorted(list.filter { $0.bundle == win.bundle }, Tile.byY)
            return place(l, Tile.grid(a, l.count, gap: gap))
        case "cascade-all":
            return cascade(list, a)
        case "cascade-active-app":
            return cascade(list.filter { $0.bundle == win.bundle }, a)
        case "cycle-stacked-windows", "cycle-stacked-windows-backward":
            guard let me = list.firstIndex(where: { $0.id == win.id }) else { return false }
            let stack = Tile.stack(anchorOf: me, among: list.map(\.frame), choices: anchors.choices.stacking)
                .map { list[$0] }.sorted { $0.id < $1.id }
            guard stack.count > 1, let at = stack.firstIndex(where: { $0.id == win.id }) else { return false }
            let dir = name == "cycle-stacked-windows" ? 1 : -1
            platform.windows.raise(stack[((at + dir) % stack.count + stack.count) % stack.count].id)
            return true
        case "cycle-slot-windows", "cycle-slot-windows-backward":
            let docked = Set(platform.windows.minimized(anchors.dockedCovers(near: win.id)))
            guard
                let next = anchors.nextSlotWindow(
                    after: win.id, backward: name == "cycle-slot-windows-backward", docked: docked)
            else { return false }
            if let cover = anchors.downCover(next) {
                anchors.raiseCover(cover, minimized: [next])
                engine.activated(cover)
            }
            platform.windows.raise(next)
            return true
        case Tile.fillSlotName:
            guard anchors.slot(of: win.bundle) != nil else { return false }
            anchors.toggleCover(win.bundle)
            engine.save()
            return true
        case "cycle-channel-windows", "cycle-channel-windows-backward":
            return cycleChannel(scan, win, screens, backward: name == "cycle-channel-windows-backward")
        case "reverse-all":
            return place(list, list.map { Tile.reverse(a, $0.frame) })
        default:
            return false
        }
    }

    // cycleChannel brings forward the channel window after win, or before it when backward, in window
    // id order with wrap, filling the channel with it when it does not fill it already. The stage is
    // the free windows on the ultrawide less the stashed and cast-off ones. A focused window off the
    // stage, or a stage of one, moves nothing.
    private func cycleChannel(_ scan: Scan, _ win: WindowInfo, _ screens: Screens, backward: Bool) -> Bool {
        let name = backward ? "cycle-channel-windows-backward" : "cycle-channel-windows"
        guard let stage = walk(scan.windows, screens) else {
            platform.log.note(.actions, "\(name): no anchoring display")
            return false
        }
        guard stage.count > 1, let at = stage.firstIndex(where: { $0.id == win.id }) else {
            platform.log.note(.actions, "\(name): the front window is not one of two or more in the channel")
            return false
        }
        let dir = backward ? -1 : 1
        let next = stage[((at + dir) % stage.count + stage.count) % stage.count]
        if !engine.actions.fills(next, screens: screens) {
            engine.actions.fill(next, screens: screens)
        }
        platform.windows.raise(next.id)
        engine.wake()
        return true
    }

    // fit lays every window on the channel's stage out with Tile.fit: the focused window, or the
    // front-most when the focused one is off the stage, takes the main frame and the front-most of
    // the rest fill the other cells in reading order. Windows past the channel's capacity, the
    // back-most, wait behind the main window. A pass runs after, as after a tidy.
    private func fit(_ scan: Scan, _ screens: Screens) -> Bool {
        guard let (i, list) = stage(scan, screens), let first = list.first else {
            platform.log.note(.actions, "\(Tile.fitName): no windows to fit")
            return false
        }
        let a = area(screens, i)
        let main = list.first { $0.id == scan.focused?.id } ?? first
        let others = list.filter { $0.id != main.id }
        let cells = min(others.count, Tile.fitCapacity(a) - 1)
        let rest = sorted(Array(others.prefix(cells)), Tile.byY) + others.dropFirst(cells)
        let moved = place([main] + rest, Tile.fit(a, list.count, gap: anchors.choices.gapPx))
        engine.moor()
        return moved
    }

    // fillAll fills the channel with every window on the ultrawide's stage, back-most first, and
    // raises the focused window, or the front-most when the focused one is off the stage, so the
    // channel keys walk them from there. A window that fills the channel already is not moved.
    private func fillAll(_ scan: Scan, _ screens: Screens) -> Bool {
        guard anchors.stage(screens) != nil, let (_, list) = stage(scan, screens), let first = list.first else {
            platform.log.note(.actions, "\(Tile.fillAllName): no channel windows to fill")
            return false
        }
        let front = list.first { $0.id == scan.focused?.id } ?? first
        for w in list.reversed().filter({ $0.id != front.id }) + [front]
        where !engine.actions.fills(w, screens: screens) {
            _ = engine.actions.fill(w, screens: screens)
        }
        platform.windows.raise(front.id)
        engine.wake()
        return true
    }

    // cascade cascades list in area, back-most window first so the front-most stays on top.
    private func cascade(_ list: [WindowInfo], _ area: Frame) -> Bool {
        let back = Array(list.reversed())
        return place(back, Tile.cascade(area, back.map(\.frame), step: Tile.cascadeStep))
    }

    // tidy lines up the n front-most free windows in equal columns, left to right in their current
    // order, in the channel while the ultrawide is attached and on the focused window's screen
    // otherwise.
    public func tidy(_ n: Int) {
        guard !anchors.choices.paused else { return }
        let screens = platform.screens.current()
        let scan = platform.windows.scan(screens, full: true)
        guard let i = anchors.stage(screens) ?? scan.focused.flatMap({ screens.index($0.frame) }) else { return }
        let list = organizable(scan.windows, screens, i)
        let pairs = Tile.tidy(
            area(screens, i), list.map { TileWindow(id: $0.id, frame: $0.frame) }, n,
            gap: anchors.choices.gapPx)
        let byID = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        _ = place(pairs.compactMap { byID[$0.0.id] }, pairs.map(\.1))
        engine.moor()
    }

    // undo puts every window a fill, tidy or window action moved back where it was before the first
    // move.
    public func undo() {
        guard !anchors.choices.paused else { return }
        _ = platform.windows.scan(platform.screens.current(), full: true)
        for (id, f) in anchors.undo() {
            platform.windows.move(id, to: f, from: nil, behavior: anchors.choices.behavior)
        }
        platform.notifier.notify("Tidy undone", "Every window is back where it was before it was tidied or moved.")
        engine.wake()
    }
}
