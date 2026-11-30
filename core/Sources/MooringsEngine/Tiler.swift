import MooringsCore

// Tiler keeps the free windows of each display in the tiling mode's layout as windows come and go,
// and runs the tiling actions. A window the owner drags, resizes, or moves with an action floats
// until a mode is chosen again. On the ultrawide it tiles the channel, so push back never has a
// tiled window to move.
public final class Tiler {
    // engine is the orchestration this object calls: wake, moor, save, landed.
    unowned let engine: Engine
    // platform reads and moves the windows and shows messages.
    private let platform: Platform
    // anchors is the layout the tiler reads.
    private let anchors: Anchors
    // organizer gives the area a screen's free windows may use.
    private let organizer: Organizer
    // order is the tiling order of the tiled windows, main window first.
    public private(set) var order: [WindowID] = []
    // assigned maps each tiled window to the frame it was last given, when, and the frame a pass last
    // read it at, so a window that keeps its own size is not taken for one moved by hand.
    private var assigned: [WindowID: (frame: Frame, at: Double, seen: Frame)] = [:]
    // floated holds the windows the owner moved out of the layout.
    public private(set) var floated: Set<WindowID> = []
    // released is when the primary mouse button last came up.
    private var released = 0.0
    // held holds the windows the last press took hold of, judged by the first pass after the
    // button comes up.
    private var held: Set<WindowID> = []
    // heldAt is when the last press took hold of held.
    private var heldAt = 0.0
    // acted maps each tiled window an action moved to when it did.
    private var acted: [WindowID: Double] = [:]

    // init builds a tiler on engine's platform and anchors that lays out in organizer's areas.
    public init(engine: Engine, platform: Platform, anchors: Anchors, organizer: Organizer) {
        self.engine = engine
        self.platform = platform
        self.anchors = anchors
        self.organizer = organizer
    }

    // log writes what tiling did and why an action did nothing.
    private func log(_ line: String) {
        platform.log.note(.tiling, line)
    }

    // mouseUp records a mouse up, so a held window found off its frame after it was moved by hand.
    public func mouseUp() {
        released = platform.clock.now
    }

    // pressed records the window a press took hold of: window when the platform named it, else the
    // window under at. It reads nothing while tiling is off or paused.
    public func pressed(_ window: WindowID?, at: Point?) {
        let choices = anchors.choices
        guard choices.tiling.mode != .off, !choices.paused else { return }
        if let window {
            grab(window)
        } else if let id = at.flatMap({ platform.windows.hit($0) }) {
            grab(id)
        } else {
            grab()
        }
    }

    // grab records ids as the windows the press under way holds, as a drag of a shared edge holds two.
    public func grab(_ ids: WindowID...) {
        grab(all: ids)
    }

    // grab marks every window in ids as held by the press, as the variadic grab does.
    public func grab(all ids: [WindowID]) {
        held = Set(ids)
        heldAt = platform.clock.now
    }

    // landed records that an action moved the window with id, so a tiled one floats where it landed.
    public func landed(_ id: WindowID) {
        acted[id] = platform.clock.now
    }

    // tileable reports whether w joins the layout: not anchored, fullscreen, a file panel, stashed or
    // cast off.
    private func tileable(_ w: WindowInfo) -> Bool {
        !w.isFilePanel && !w.isFullScreen && !anchors.pinned(w) && !anchors.stashed.contains(w.id)
            && !anchors.isCastOff(w.id)
    }

    // pass lays out list, the windows on screen front-most first, after a moor pass. Each window gets
    // a frame only when its frame in the layout changed, so an app that keeps its own size is left
    // alone. A window found off both its frame and where a pass last read it floats when a press held
    // it and the button came up after its frame was given, or when an action moved it since, and the
    // rest of its screen closes up in the same pass. It does nothing while tiling is off, while
    // paused, or while the mouse button is down.
    public func pass(_ list: [WindowInfo], screens: Screens, mouseHeld: Bool) {
        let tiling = anchors.choices.tiling
        guard tiling.mode != .off, !anchors.choices.paused, !mouseHeld else { return }
        let now = platform.clock.now
        let free = list.filter(tileable)
        floated.formIntersection(free.map(\.id))
        order = Tiling.order(order, free.map(\.id).filter { !floated.contains($0) })
        assigned = assigned.filter { id, _ in order.contains(id) }
        acted = acted.filter { id, _ in order.contains(id) }
        defer {
            if released >= heldAt {
                held = []
            }
        }
        let byID = Dictionary(free.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for i in screens.full.indices {
            let area = organizer.area(screens, i)
            let onScreen = { self.order.filter { byID[$0].flatMap { screens.index($0.frame) } == i } }
            var ids = onScreen()
            var frames = Tiling.layout(tiling.mode, area, ids.count, ratio: tiling.ratio, gap: anchors.choices.gapPx)
            if float(zip(ids, frames), byID) {
                ids = onScreen()
                frames = Tiling.layout(tiling.mode, area, ids.count, ratio: tiling.ratio, gap: anchors.choices.gapPx)
            }
            for (id, target) in zip(ids, frames) {
                guard let w = byID[id] else { continue }
                if let a = assigned[id], Actions.near(a.frame, target, tolerance: Actions.tolerance) {
                    assigned[id]?.seen = w.frame
                    continue
                }
                if !Actions.near(w.frame, target, tolerance: Actions.tolerance) {
                    anchors.save(w)
                    platform.windows.move(id, to: target, from: nil, behavior: anchors.choices.behavior)
                }
                assigned[id] = (target, now, target)
            }
        }
    }

    // float judges each window against the frame the layout gives it: one still on its given frame
    // that is found off both that frame and where a pass last read it floats when a press held it
    // and the button came up after its frame was given, or when an action moved it since. It reports
    // whether any window floated, so the pass lays the rest out again without it.
    private func float(_ targets: Zip2Sequence<[WindowID], [Frame]>, _ byID: [WindowID: WindowInfo]) -> Bool {
        var any = false
        for (id, target) in targets {
            guard let w = byID[id], let a = assigned[id], Actions.near(a.frame, target, tolerance: Actions.tolerance)
            else { continue }
            let off =
                !Actions.near(w.frame, a.frame, tolerance: Actions.tolerance)
                && !Actions.near(w.frame, a.seen, tolerance: Actions.tolerance)
            let hand = held.contains(id) && released > a.at
            let action = acted[id].map { $0 > a.at } ?? false
            guard off, hand || action else { continue }
            floated.insert(id)
            order.removeAll { $0 == id }
            assigned[id] = nil
            acted[id] = nil
            any = true
            log("window \(id) moved \(hand ? "by hand" : "by an action"): floating until a mode is chosen again")
        }
        return any
    }

    // run applies tiling action name and reports whether it did anything. Choosing a mode, even the
    // one in use, brings floated windows back into the layout.
    public func run(_ name: String) -> Bool {
        if let mode = Tiling.mode(name) {
            choose(mode)
            return true
        }
        switch name {
        case Tiling.cycleName:
            choose(Tiling.next(anchors.choices.tiling.mode))
            return true
        case "grow-main", "shrink-main":
            let was = anchors.choices.tiling.ratio
            anchors.choices.tiling.ratio = Tiling.resized(was, grow: name == "grow-main")
            guard anchors.choices.tiling.ratio != was else { return false }
            engine.save()
            return true
        default:
            guard let dir = Tiling.direction(name) else { return false }
            return Tiling.focusNames.contains(name) ? focus(dir) : swap(dir)
        }
    }

    // choose sets mode, forgets the floated windows and every frame given, and lays out again.
    private func choose(_ mode: TileMode) {
        anchors.choices.tiling.mode = mode
        floated = []
        assigned = [:]
        engine.save()
        platform.notifier.notify(
            "Tiling",
            mode == .off ? "Off. Windows stay where they are." : "\(Keymaps.label(Tiling.modePrefix + mode.rawValue))."
        )
    }

    // neighbor returns the focused window and its nearest neighbor in dir among the windows on
    // screen, leaving out anchored windows when anchored is false.
    private func neighbor(_ dir: TileDirection, anchored: Bool) -> (WindowInfo, WindowInfo)? {
        let scan = platform.windows.scan(platform.screens.current(), full: true)
        guard let me = scan.focused else {
            log("no focused window")
            return nil
        }
        let pool = scan.windows.filter { !$0.isFilePanel && !$0.isFullScreen && (anchored || !anchors.pinned($0)) }
        guard let i = pool.firstIndex(where: { $0.id == me.id }),
            let k = Tiling.toward(dir, from: i, frames: pool.map(\.frame))
        else {
            log("no window \(dir.rawValue) of the focused one")
            return nil
        }
        return (me, pool[k])
    }

    // focus brings the nearest window in dir to the front.
    private func focus(_ dir: TileDirection) -> Bool {
        guard let (_, other) = neighbor(dir, anchored: true) else { return false }
        platform.windows.raise(other.id)
        return true
    }

    // swap trades the focused window's place with its nearest neighbor in dir: their places in the
    // layout while both are tiled, their frames otherwise. Anchored windows never swap.
    private func swap(_ dir: TileDirection) -> Bool {
        guard let (me, other) = neighbor(dir, anchored: false) else { return false }
        if anchors.choices.tiling.mode != .off, order.contains(me.id), order.contains(other.id) {
            order = Tiling.swapped(order, me.id, other.id)
            assigned[me.id] = nil
            assigned[other.id] = nil
            engine.moor()
            return true
        }
        anchors.save(me)
        anchors.save(other)
        platform.windows.move(me.id, to: other.frame, from: nil, behavior: anchors.choices.behavior)
        platform.windows.move(other.id, to: me.frame, from: nil, behavior: anchors.choices.behavior)
        engine.wake()
        return true
    }
}
